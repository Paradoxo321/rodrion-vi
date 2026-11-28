//! Work for a list that a thread of ours does while the title records on:
//! the pass over the heap's buffer views (`crate::draw`), which took ~77 ms
//! on the recording thread at the frame's first list that needs it, with the
//! submission of that list and those behind it waiting.
//! `VICTORY_HEAP_PASS_ASIDE=0`: done synchronously where needed, as before.
//!
//! What it finds are refreshes of host copies, which are steps of the list
//! for its submission, and what it makes are descriptors, which the card
//! reads when the list runs: both are there when the list is closed
//! (`HostList::close` waits), and the refreshes stand at the place in the
//! list's steps where the pass was begun.

use std::sync::atomic::{AtomicU64, Ordering};
use std::sync::{Arc, Condvar, Mutex, OnceLock};

/// A host copy, and the title memory of it `(from, to)`.
pub(crate) type Refresh = (Arc<crate::shadow::Shadow>, u64, u64);

/// What is being found, until it is.
pub(crate) struct Coming(Mutex<Option<Vec<Refresh>>>, Condvar);

/// Since the last frame line: microseconds lists waited at their close.
pub(crate) static WAITED: AtomicU64 = AtomicU64::new(0);

impl Coming {
    /// Returns the refreshes immediately if the background pass has finished.
    pub(crate) fn try_take(&self) -> Option<Vec<Refresh>> {
        self.0.lock().unwrap_or_else(|e| e.into_inner()).take()
    }

    /// What was found.
    pub(crate) fn wait(&self) -> Vec<Refresh> {
        let began = std::time::Instant::now();
        let mut found = self.0.lock().unwrap_or_else(|e| e.into_inner());
        loop {
            if let Some(found) = found.take() {
                WAITED.fetch_add(began.elapsed().as_micros() as u64, Ordering::Relaxed);
                return found;
            }
            found = self.1.wait(found).unwrap_or_else(|e| e.into_inner());
        }
    }

    fn found(&self, what: Vec<Refresh>) {
        *self.0.lock().unwrap_or_else(|e| e.into_inner()) = Some(what);
        self.1.notify_all();
    }
}

pub(crate) fn on() -> bool {
    static ON: OnceLock<bool> = OnceLock::new();
    *ON.get_or_init(|| std::env::var_os("VICTORY_HEAP_PASS_ASIDE").is_none_or(|v| v != "0"))
}

/// (Fase 2, v2.6.0) `VICTORY_HEAP_PASS_ASYNC=1` (off by default): double-buffers
/// `heap_buffer_pass` across frames on `victory-aside` so `HostList::close()`
/// never stalls waiting for the current frame's pass (~45-83 ms saved on the
/// submitting thread while the GPU is idle). Bounded to 1 pass in flight.
pub(crate) fn async_on() -> bool {
    static ON: OnceLock<bool> = OnceLock::new();
    *ON.get_or_init(|| std::env::var_os("VICTORY_HEAP_PASS_ASYNC").is_some_and(|v| v == "1"))
}

/// Harvests the previous frame's completed `heap_buffer_pass` refreshes (if any)
/// and launches `work` for the current frame on `victory-aside` without blocking
/// the current `HostList::close()`.
pub(crate) fn swap_async(work: impl FnOnce() -> Vec<Refresh> + Send + 'static) -> Vec<Refresh> {
    static IN_FLIGHT: OnceLock<Mutex<Option<Arc<Coming>>>> = OnceLock::new();
    let slot = IN_FLIGHT.get_or_init(|| Mutex::new(None));
    let prev = slot.lock().unwrap_or_else(|e| e.into_inner()).take();
    let ready = match prev {
        Some(coming) => coming.try_take().unwrap_or_else(|| coming.wait()),
        None => Vec::new(),
    };
    let next = begin(work);
    *slot.lock().unwrap_or_else(|e| e.into_inner()) = Some(next);
    ready
}

type Job = Box<dyn FnOnce() + Send>;

/// `work` begins on the dedicated aside thread, one after another; runs
/// inline if the thread could not be spawned.
pub(crate) fn begin(work: impl FnOnce() -> Vec<Refresh> + Send + 'static) -> Arc<Coming> {
    static THREAD: OnceLock<Option<Mutex<std::sync::mpsc::Sender<Job>>>> = OnceLock::new();
    let coming = Arc::new(Coming(Mutex::new(None), Condvar::new()));
    let told = coming.clone();
    let job: Job = Box::new(move || {
        // However it ends, the list that waits goes on.
        let found = std::panic::catch_unwind(std::panic::AssertUnwindSafe(work)).unwrap_or_default();
        told.found(found);
    });
    let thread = THREAD.get_or_init(|| {
        let (send, jobs) = std::sync::mpsc::channel::<Job>();
        std::thread::Builder::new()
            .name("victory-aside".into())
            .spawn(move || {
                if std::env::var_os("VICTORY_HELPER_PRIORITY").is_some_and(|v| v == "1") {
                    unsafe {
                        let _ = windows::Win32::System::Threading::SetThreadPriority(
                            windows::Win32::System::Threading::GetCurrentThread(),
                            windows::Win32::System::Threading::THREAD_PRIORITY_ABOVE_NORMAL,
                        );
                    }
                }
                jobs.into_iter().for_each(|job| job())
            })
            .ok()
            .map(|_| Mutex::new(send))
    });
    match thread {
        Some(send) => {
            if let Err(job) = send.lock().unwrap_or_else(|e| e.into_inner()).send(job) {
                (job.0)();
            }
        }
        None => job(),
    }
    coming
}

#[cfg(test)]
mod tests {
    use super::*;

    #[test]
    fn what_is_found_is_waited_for_and_a_panic_lets_the_list_go_on() {
        let (go, wait) = std::sync::mpsc::channel::<()>();
        let coming = begin(move || {
            let _ = wait.recv();
            Vec::new()
        });
        assert!(coming.0.lock().unwrap().is_none());
        go.send(()).unwrap();
        assert!(coming.wait().is_empty());
        assert!(begin(|| panic!("a panic of the work")).wait().is_empty());
        assert!(begin(Vec::new).wait().is_empty());
    }
}
