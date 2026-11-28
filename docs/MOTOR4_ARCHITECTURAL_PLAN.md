# Plano Arquitetural — Rodrion-VI / Motor 4 (Opção A: Novo Backend de Comunicação CPU↔GPU do Zero)

> **Data do handoff:** 28/11/2026  
> **Repositório:** `C:\Users\gabri\Downloads\victory-motor3` (branch `motor3-v1`)  
> **Última build funcional / Tag de baseline:** `v2.7.0` (commit `959327c`)  
> **Backup correspondente:** `C:\Users\gabri\Downloads\victory-backups\motor3-v2.7.0`  
> **Hardware do usuário:** AMD Ryzen 5 4500 (6C/12T, Zen 2, 8 MB L3, AVX2) | AMD Radeon RX 6600 (8 GB VRAM, RDNA 2 `gfx1032`, **ReBAR + `GPU_UPLOAD` ativos**) | 16 GB RAM (`17.068.969.984` bytes) | Windows 11 x64.

---

## 1. Resumo Executivo & Situação Atual do Projeto

### 1.1 Onde estamos agora (`v2.7.0`)
O projeto conseguiu fazer o **GTA VI (`game_scarlett_master.exe` v1.0.2.1)** dar boot, carregar saves ingame em `pt-BR`, utilizar um cache pré-compilado de **27.131 PSOs**, rodar com o upscaler temporal nativo **Renderer 6 (`CS_TAA2_Resolve`, `VICTORY_UPSCALER=6`)** e sobreviver a sessões de 10+ minutos sem crashes imediatos.

**No entanto, atingimos o teto arquitetural do runtime `victory-gpu` legado.**  
Os logs da `v2.7.0` (`C:\Users\gabri\Downloads\victory-data\run-motor3-ss-fsr-720p.log`, 1280×720 Series S) provam que o gargalo **não é a GPU** e **não é apenas sintonia de flags**:

| Métrica Observada (`v2.7.0`, linhas `45789`, `46502`, `47354`, `47591`) | Valor Real Medido | Significado |
| :--- | :--- | :--- |
| **FPS / Frametime típico em gameplay** | **5,6 – 8,0 FPS** (`125 – 178 ms/frame`) | CPU gasta ~100+ ms no runtime por frame |
| **Ocupação da RX 6600** | **17% – 40%** (`0,0 ms` esperando a GPU) | **GPU ociosa >60% do tempo** |
| **`copying back` (GPU → RAM)** | **30,4 – 31,9 ms/frame** (`14,1 – 14,8 MB/frame`) | Leitura contínua de GPU para RAM por falta de ownership |
| **`heap buffers` (scan/sync)** | **21,0 – 24,4 ms/frame** | Varredura de buffers/descritores sombra todo frame |
| **`copies` (RAM → GPU via Shadow)** | **14,7 – 19,0 ms/frame** (`64,7 – 70,1 MB/frame`) | Reupload redundante do modelo `Shadow` |
| **`textures` + thrashing** | **8,9 – 12,1 ms/frame** (`19,1 GB` em 3 min) | Thrashing de VRAM + `16.198 – 17.182` slots na fila |
| **Falta de espaço em VRAM** | **`17.000+` avisos em 3 min** (`no room for new ones`) | Runtime recusa subir texturas novas em 8 GB VRAM |
| **Cobertura do `VICTORY_MOTOR3=1` atual** | **`14` alocações (`11 MB`), `380 refreshes skipped`** | Por viver dentro do `victory-gpu`, cobriu <1% do jogo |
| **Bugs visuais ativos na `v2.7.0`** | Cabelo do Jason ausente, texturas de perto quebradas | Causados pelo estouro de VRAM (`no room`) + coerência `Shadow` quebrada |

### 1.2 Por que otimizar o `victory-gpu` atual acabou
1. Todo recurso no `victory-gpu` nasce como memória de CPU genérica monitorada por `GetWriteWatch`, guarda de páginas, hashes (`Shadow`) e varredura de descritores (`sync_heaps`).
2. Cada otimização sobre esse modelo (`VICTORY_SKIP_WC_BACK`, `VICTORY_THIN`, `card_before` skip, `PAGE_GRAPHICS_READONLY`, `BIND_FILTER`) resolve um sintoma e quebra outra invariante de coerência ou sincronização (cabelo, iluminação, água, pause, flickering).
3. Portanto, a decisão arquitetural definida com o usuário é a **Opção A**:
   - **Manter intactos:** `victory-pe`, `victory-loader` (inclusive o patch de **Renderer 6**), `victory-hle`, `victory-shader`, `victory-formats`, `victory-pipeline`, `victory-game` e o **cache de 27.131 PSOs**.
   - **Reescrever 100% do zero:** toda a camada de **Memória CPU↔GPU, Descritores, Command Lists e Gerenciamento de VRAM**, em novos crates, **sem reutilizar a arquitetura de comunicação do `victory-gpu` legado**.

---

## 2. Histórico & Armadilhas Conhecidas (NÃO Repetir!)

Registro objetivo do que já foi tentado de `v2.0.0` até `v2.7.0`, para que a próxima IA não perca tempo repetindo erros comprovados:

| Tag / Commit | O que foi feito | Resultado / Lição Aprendida |
| :--- | :--- | :--- |
| `v2.3.0` (`a446057`) / `v2.4.0` (`00e57d2`) | Barreiras GDKX (`host.rs::pc_state` remove `PRESENT` e `RT_AS`; `list.rs::host_barrier` limpa `BEGIN_ONLY` de UAV), Whiplash Floor Shimmer Fix (`ambient.rs`), `PROCESS_PRIO=0`, `HELPER_PRIORITY=0`, budgets de 16 GB | **Manter a lição:** em CPU 6-core (Ryzen 5 4500), elevar prioridade de helper threads mata threads do GTA VI e derruba o FPS para `0,3 fps`. Barreiras Xbox precisam higienização explícita antes do D3D12 desktop. `POOL_COMMIT=1` quebra Port 1 e causa `0x887A0006` em 8 GB VRAM. |
| `v2.5.0` (`4379eba`) | `GENERIC_READ` read-subset barrier elision, coalescência `Rec`, heaps `32 MiB`, Fat-LTO (`lto="fat"`, `codegen-units=1`), reversão de `PAGE_GRAPHICS_READONLY` (`0x1000`) | **Manter a lição:** marcar páginas XMem com `PAGE_GRAPHICS_READONLY`/`NOACCESS` quebrou texturas e cabelo. `32 MiB` placement heaps e Fat-LTO ajudaram a estabilidade (`8–12 FPS` pico). |
| `v2.6.0` (`99458da`) | Ativação de `VICTORY_THIN=1` + `VICTORY_ASYNC_SUBMIT=1` + `VICTORY_ASYNC_PRESENT=1` + skip de shader `838fb79614179d81` | **NUNCA REPETIR no legado:** `VICTORY_THIN=1` empilhou `1.157` listas/frame, perdeu `16` memory-waits (`queue runs without waiting`), explodiu texturas para `53.045` slots, causou flickering extremo e derrubou para `5,8 FPS`. **`838fb79614179d81`** (`CS_TAA2_UnpackEntityMask` em `docs/klbf/skip-amd.txt`) evitou page fault AMD no menu de pausa — manter lista de skips válidos. |
| `v2.7.0` (`959327c`) | Patch verificado **Renderer 6 (`VICTORY_UPSCALER=6`)** em `crates/victory-loader/src/upscaler.rs`; proteção `texback.rs` (`before` + `LANDED`, evitando crash `0xc0000005 at title+0x4e9b54a`); `VICTORY_THIN=0`; `VICTORY_SKIP_WC_BACK=0` | **Confirmado no log:** `VICTORY_UPSCALER=6` funciona 100% em release (`title+0x7e93f0 -> 6`). `texback.rs` protegido é essencial para readback de oceano não corromper heap realocado. Porém, o `victory-gpu` legado continuou saturando 8 GB VRAM (`17.000+` `no room for new ones`) e travando em `~148 ms/frame`. |

### Arquivos e diretórios que NÃO devem ser quebrados
- **`C:\Users\gabri\Downloads\victory-klbf-lab39`**: Motor 1 — **NUNCA MODIFICAR**.
- **`C:\Users\gabri\Downloads\victory-motor3\crates\victory-shader`**: Tradutor RDNA2/DXIL — **NÃO ALTERAR**, pois invalida o cache de 27.131 PSOs.
- **`C:\Users\gabri\Downloads\victory-data\cache-klbf-lab39`**: Cache quente (`shaders/`, `pipelines/`, `images/`, `precompiled.ok`) e saves em `data/7952987A/saves` — preservar sempre.
- **`C:\Users\gabri\Downloads\victory-motor3\docs\klbf\skip-amd.txt`**: Contém `39f0e9aeb156a61c,838fb79614179d81` (shaders com bug conhecido no compilador AMD).
- **`C:\Users\gabri\Downloads\GTA6-Launcher.exe`** (fonte em `launcher/Program.cs`): launcher unificado do usuário; qualquer novo motor/flag deve se integrar via script dedicado (ex.: `run-motor4.ps1`) sem apagar os backups antigos.

---

## 3. Mapa Exato de Acoplamento Atual (Fronteira a Isolar na Fase 0)

Inspeção direta no código em `28/11/2026` mostra que **apenas 11 arquivos** fora de `victory-gpu` importam `victory_gpu::`:

### 3.1 Em `crates/victory-hle` (`Cargo.toml` depende de `victory-gpu`)
1. `crates/victory-hle/src/modules/d3d12x.rs`:
   - `D3D12ConfigureVirtualMemoryX` → `victory_gpu::device::configure_virtual_memory`
   - `D3D12XboxCreateDevice` → `victory_gpu::device::create` (+ `resource::use_allocator`, `resource::use_page_mapper`, `on_failure`)
   - `D3D12SerializeRootSignature`, `D3D12SerializeVersionedRootSignature`, `D3D12CreateRootSignatureDeserializer` → `victory_gpu::root::*`
   - `IID_ID3D12Device` → `victory_gpu::device::IID`
   - `warm_shader` / `use_shader_cache` → `victory_gpu::shader_cache::*`, `victory_gpu::pipeline::use_pipeline_cache`
2. `crates/victory-hle/src/modules/xmem.rs`:
   - Callbacks de ciclo de vida de memória virtual/física: `title_memory_reserved`, `title_memory_freeing`, `title_memory_freeing_sync`, `title_memory_freed`, `title_memory_section`, `title_memory_section_gone`, `title_memory_view`, `title_memory_written`, `title_memory_remapping`, `title_memory_remapped`, `title_memory_reading`, `fabric::alloc/free`.
   - Consulta de orçamento do console: `console::current().title_memory()`.
3. `crates/victory-hle/src/modules/dstorage.rs` (`L1163`, `L1173`):
   - `kernel_will_write(dst, len)` e `title_memory_written(dst, len, false)`.
4. `crates/victory-hle/src/modules/files.rs` (`L534`, `L561`):
   - `kernel_will_write(buf, len)`.
5. `crates/victory-hle/src/modules/ffx.rs` & `mod.rs` (`L76`):
   - `victory_gpu::ffx::*` (`ffx::enabled()`, exports `ffx*`).
6. `crates/victory-hle/src/modules/xg.rs` (`L161`):
   - `victory_gpu::console::current().pipes()`.
7. `crates/victory-hle/src/modules/xsystem.rs` (`L110`, `L142`):
   - `victory_gpu::console::{self, Console}`.
8. `crates/victory-hle/src/modules/lifecycle.rs` (`L320`):
   - `victory_gpu::pipeline::save_pipeline_cache()`.

### 3.2 Em `apps/victory` (`Cargo.toml` depende de `victory-gpu`)
9. `apps/victory/src/run.rs` (`L98`, `L135-153`, `L175`):
   - `port_descriptors::*` (hooks específicos do modelo antigo — no novo motor podem ser no-op/removidos na feature nova!) e `apply_process_priority()`.
10. `apps/victory/src/discord.rs` (`L109`):
    - `victory_gpu::frame_rate() -> (fps, draws)`.
11. `apps/victory/src/prebuild.rs` (`L41`):
    - `victory_gpu::pipeline::{self, Prebuild}` (pré-aquecimento de PSOs no `cache-klbf-lab39`).

**Conclusão chave:** `victory-shader` **não depende** de `victory-gpu`. Extrair essa fronteira para um crate de contrato (`victory-gfx-abi`) desacopla o runtime inteiro em poucos dias sem quebrar `v2.7.0`.

---

## 4. Arquitetura Alvo do Zero (Motor 4 / `motor4-*`)

### 4.1 Estrutura de Crates Proposta

```text
victory-motor3/
├── crates/
│   ├── victory-core / victory-pe / victory-loader / victory-hle   [MANTIDOS]
│   ├── victory-shader / victory-formats / victory-pipeline / victory-game  [MANTIDOS]
│   │
│   ├── victory-gfx-abi/     # Novo contrato: traits MemoryHooks, GfxBackend, ConsoleConfig, Stats
│   ├── motor4-memory/       # Novo: PageTable O(1) 64 KiB, 3 Domínios, Subalocador VRAM 8GB + LRU, Staging Rings
│   ├── motor4-descriptors/  # Novo: Descritores 1:1 Direct-to-Host + Tabela de Handles O(1)
│   ├── motor4-commands/     # Novo: CommandList 1:1 Pass-Through por thread, Barriers GDKX, Root Signature/Constants
│   ├── motor4-pipelines/    # Novo: Ponte limpa para victory-shader + cache-klbf-lab39 + skip-amd.txt
│   ├── motor4-runtime/      # Novo: D3D12 Device, Queues, Fences, DXGI Swapchain, TexBack Whitelist, Telemetria
│   │
│   └── victory-gpu/         # Legado (v2.7.0), mantido isolado para comparação A/B até remoção definitiva
├── docs/
│   └── MOTOR4_ARCHITECTURAL_PLAN.md
└── tests/                   # Benchmarks de memória, testes diferenciais de layout/barriers, stress VRAM
```

### 4.2 Os 5 Pilares Técnicos da Reescrita

#### Pilar 1 — Memória em 3 Domínios Reais (`motor4-memory`) — Fim do `Shadow` & `GetWriteWatch`
No console Xbox Series S|X, CPU e GPU enxergam os mesmos endereços virtuais de 64 bits. No PC (RX 6600 8 GB + 16 GB RAM com ReBAR ativo), o `victory-gpu` antigo tentava manter tudo em RAM + cópia sombra, gerando ~67 ms/frame só em `Shadow` + `copying back` + `heap_buffers`.

O novo motor elimina a simulação global por `GetWriteWatch` e adota **classificação explícita por domínio no momento da criação/alocação do recurso** (`CreatePlacedResourceX`, `CreateCommittedResource`, `XMemAlloc`):

1. **Domínio `HostDynamic` (`D3D12_HEAP_TYPE_GPU_UPLOAD` via ReBAR, ou `UPLOAD` persistente mapeado):**
   - **Quem entra:** Upload heaps, buffers `ALLOW_NONE` com acessos frequentes de CPU→GPU (CBVs, constant rings, dynamic vertices/indices, instance tables, buffers de parâmetros).
   - **Como funciona:** A memória retornada/mapeada ao jogo **é diretamente o ponteiro mapeado do recurso D3D12** (ou alias direto no espaço virtual via `VirtualAlloc` + mapping coerente). A CPU escreve direto onde a GPU lê via barramento PCIe ReBAR.
   - **Custo eliminado:** **0 `GetWriteWatch`, 0 hashes `blake3`, 0 `Shadow::refresh`, 0 `heap_buffer_pass`.**
2. **Domínio `GpuPrivate` (`D3D12_HEAP_TYPE_DEFAULT` exclusivo em VRAM):**
   - **Quem entra:** Todos os `ALLOW_RENDER_TARGET`, `ALLOW_DEPTH_STENCIL`, `ALLOW_UNORDERED_ACCESS`, e texturas decodificadas/detiled.
   - **Regra crítica (corrige cabelo do Jason e ~32 ms/frame):** Um recurso escrito por shader (`UAV`/`RTV`/`DSV`) **NUNCA volta para a RAM** por padrão e **NUNCA é sobrescrito por lixo da RAM** se houver atualização de CPU fora da lista explícita. Recursos `ALLOW_UNORDERED_ACCESS` (cabelo, iluminação, SSR, TAA, skinning) têm autoridade exclusiva da GPU.
3. **Domínio `CpuReadback` (`D3D12_HEAP_TYPE_READBACK`, Whitelist Estrita):**
   - **Quem entra:** Apenas `HEAP_TYPE_READBACK` explícito do jogo **e** os alvos comprovados de leitura na CPU em tempo real (ex.: heightmap/displacement do oceano `256x256` R32/R32G32 e `64x64`/`128x128` via `texback`), com leitura assíncrona baseada em fence e **proteção obrigatória `untouched` contra escrita em endereço realocado** (já validada na `v2.7.0`).

> **E se o jogo gravar em memória de recurso estático após o upload (ex.: streaming / DirectStorage / memcpy)?**  
> Em vez de `GetWriteWatch` global contínuo frame-a-frame:
> - `victory-hle` (`dstorage.rs`, `files.rs`, `xmem.rs::Map/Unmap`) já intercepta I/O e mapeamentos (`kernel_will_write` / `title_memory_written`) — esses eventos disparam **dirty ranges pontuais e assíncronos** em `motor4-memory`, com custo O(operacões de I/O) e não O(GBs de memória por frame)!
> - Buffers mistos raros (se detectados na Fase 1 via telemetria real) entram em faixa controlada separada com proteção por range, **nunca** contaminando o caminho rápido de 99% dos recursos.

#### Pilar 2 — Gerenciador Estrito de 8 GB VRAM + 16 GB RAM (`motor4-memory`)
O log da `v2.7.0` mostrou **17.000+ falhas** de `card has no room for new ones` na RX 6600. O motivo é que o `victory-gpu` aloca sem eviction previsível até colidir no teto DXGI.

No `motor4-memory`:
- **Orçamento explícito RX 6600 (8 GB = 8.192 MiB físicos):**
  - Consulta dinâmica contínua a `IDXGIAdapter3::QueryVideoMemoryInfo` (`Local` budget ~7,1–7,3 GB no Windows 11 com WDDM).
  - Reserva fixa obrigatória (~1,5–1,8 GB para Render Targets/DSVs/UAVs/Pipelines) + teto rígido para Pool de Texturas/Buffers (~4,6–5,0 GB úteis) — deixando sempre **≥ 500 MB de margem real contra `0x887A0006` e stutters de swap WDDM**.
- **Alocador TLSF / Blocos de 32 MiB:**
  - Subalocação em heaps colocados (`ID3D12Heap` de 32 MiB) para reduzir chamadas ao driver e fragmentação.
- **Eviction LRU real por último frame de uso:**
  - Todo recurso em VRAM guarda `last_used_frame: AtomicU64`.
  - Quando o uso atinge a marca d'água (85% do orçamento de texturas), um pass rápido no início/fim do frame despeja recursos mais antigos (`last_used_frame < current - N`) que ainda possuem cópia de origem/streaming ou gera novo slot antes que qualquer textura visível de perto seja recusada.
  - Meta verificável: **`0` recusas de upload de textura nova (`no room for new ones == 0`)**.
- **Orçamento rígido de RAM (16 GB):**
  - Ring buffers de upload/detile com teto fixo (ex.: 128 MB VRAM detile out + 128 MB staging raw, sem alocação descontrolada de command allocators/staging pools).

#### Pilar 3 — Descritores 1:1 Inline (`motor4-descriptors`) — Fim do `sync_heaps`
No `victory-gpu`, cada frame chama `sync_heaps` escaneando milhares de entradas para descobrir se o ponteiro de CPU daquele descritor mudou para outra sombra ou se uma textura foi subida.
- **No `motor4-descriptors`:**
  - `CreateConstantBufferView`, `CreateShaderResourceView`, `CreateUnorderedAccessView`, `CreateRenderTargetView`, `CreateDepthStencilView`, `CreateSampler`, `CopyDescriptors*` gravam **diretamente** no `ID3D12DescriptorHeap` do host no momento da chamada, usando uma tabela radix O(1) de dois níveis (`64 KiB` por página, sem locks globais) para resolver `gpu_va -> HostResource + offset`.
  - Para texturas cujo upload/eviction muda de residência, apenas a tabela de **texturas residentes ativas** atualiza o handle em O(texturas alteradas), com custo `< 0,5 ms/frame`.
  - Para **Descritores Diretos / Bindless** (`SetGraphicsRootDescriptorTable`, índices no heap shader-visible), o próprio heap shader-visible do host espelha 1:1 os índices esperados pelo shader traduzido.

#### Pilar 4 — Command Lists 1:1 Pass-Through (`motor4-commands`) — Fim do `Rec/Replay` e do `VICTORY_THIN`
- O GTA VI cria múltiplas threads de gravação (`ID3D12GraphicsCommandList`). O `victory-gpu` gravava em um enum intermediário `Rec` e depois fazia replay serializado em outra thread — e quando tentamos paralelizar via `VICTORY_THIN=1`, perdeu fences de memória.
- **No `motor4-commands`:**
  - Cada command list do jogo envolve diretamente um `ID3D12GraphicsCommandList` real + `ID3D12CommandAllocator` reciclado via fence da GPU (thread-safe no modelo nativo D3D12: 1 allocator/list por contexto de gravação do jogo).
  - **Zero fila intermediária `Rec`, zero replay.** Quando o GTA VI chama `DrawIndexedInstanced` ou `Dispatch`, a chamada traduz apenas o mínimo (pipeline, barriers sanitizadas, root constants na stack `[u32; 64]`) e chama direto o driver AMD DX12.
  - **`ExecuteCommandLists`:** apenas resolve submissões em lote direto na `ID3D12CommandQueue`, registrando fences reais de hardware sem `late_wait` artificial.

#### Pilar 5 — Pipelines & Depth/UAV Compatibility (`motor4-pipelines` & `motor4-runtime`)
- Reaproveita **100%** do `victory-shader` + formato de cache em `C:\Users\gabri\Downloads\victory-data\cache-klbf-lab39\pipelines` e `shaders`, além da lista `docs/klbf/skip-amd.txt`.
- Mantém as regras já comprovadas para Xbox Series → PC AMD RDNA 2:
  - Sanitização de `D3D12_RESOURCE_BARRIER` GDKX (strip bits Xbox como `PRESENT` `0x100000` e `RAYTRACING_AS` `0x400000` fora de uso; limpeza de `BEGIN_ONLY` em UAV barriers).
  - Tratamento limpo de **Depth+UAV** (em console depth textures aceitam UAV diretamente; no PC usa-se recurso auxiliar/twin quando necessário, mantendo sincronia exata sem apagar depth/cabelo).
  - **Renderer 6 (`VICTORY_UPSCALER=6`)** habilitado por padrão no Series S via `victory-loader::upscaler` (elimina os 11 passes FSR4 em favor do `CS_TAA2_Resolve` nativo do jogo).

---

## 5. Roadmap Completo de Execução (Fases 0 a 7)

Cada fase abaixo segue rigorosamente o ciclo:  
`Pesquisar → Desenhar → Implementar → Compilar → Testar → Validar no jogo → Medir no log → Corrigir`.  
Nenhuma fase deve ser marcada como concluída apenas porque compila.

### Fase 0 — Desacoplamento & Infraestrutura de Fronteira (`victory-gfx-abi`)
- **Objetivo:** Separar `victory-hle` e `apps/victory` de detalhes internos de `victory-gpu`, mantendo `v2.7.0` 100% funcional via flag/feature.
- **Entregáveis:**
  - Criar `crates/victory-gfx-abi` com traits/structs públicas: `GfxBackend`, `MemoryObserver` (chamado por `xmem.rs`, `dstorage.rs`, `files.rs`), `ConsoleProfile`, `TelemetrySnapshot`.
  - Criar esqueletos dos crates `motor4-memory`, `motor4-descriptors`, `motor4-commands`, `motor4-pipelines`, `motor4-runtime` no `Cargo.toml` raiz.
  - Adicionar seleção limpa de backend (ex.: feature/env `VICTORY_BACKEND=motor4` vs `legacy`).
- **Critério de Aceitação:**
  - `cargo test --workspace` e `cargo build --release --bin victory` passam com **zero regressão** na build legada `v2.7.0`.

### Fase 1 — Motor de Memória em 3 Domínios & Diretório O(1) (`motor4-memory`)
- **Objetivo:** Construir o coração da comunicação sem `Shadow` global nem `GetWriteWatch`.
- **Entregáveis:**
  - Tabela virtual de 2 níveis (blocos de 64 KiB cobrindo o espaço de 64 bits do jogo) com lookup O(1) lock-free no caminho rápido (`atomic`/RCU-style epoch) rastreando: endereço base, tamanho, domínio (`HostDynamic` / `GpuPrivate` / `CpuReadback`), estado D3D12 atual e handle de recurso.
  - Pool de heaps `D3D12_HEAP_TYPE_GPU_UPLOAD` (com fallback automático para `UPLOAD` caso `rebar_hw=false`) usando subalocação TLSF para `HostDynamic`.
  - Fila lock-free de notificações de escrita explícitas vindas de `dstorage.rs`, `files.rs` e `xmem.rs`.
- **Critério de Aceitação:**
  - Testes unitários de concorrência multithread (simulação 12 threads lendo/escrevendo/desalocando faixas de 64 KiB sem data race nem leak).
  - Telemetria inicial de alocação no boot do GTA VI classificando >70% dos buffers dinâmicos fora de `Shadow`/`GetWriteWatch`.

### Fase 2 — Alocador de VRAM 8 GB com Eviction LRU & GPU Detiling (`motor4-memory`)
- **Objetivo:** Acabar definitivamente com `no room for new ones` (17.000+/run) e com texturas faltantes/corrompidas em 8 GB VRAM.
- **Entregáveis:**
  - Orçamentador integrado ao `IDXGIAdapter3::QueryVideoMemoryInfo` (target RX 6600: margem fixa para targets/compute + teto dinâmico de pool de texturas em heaps colocados de `32 MiB`).
  - Rastreamento de `last_used_frame` por textura residente e algoritmo de **Eviction LRU real** + reciclagem de placement tiles antes de tentar alocar nova textura.
  - Pipeline dedicado de **GPU Compute Detile** (reaproveitando as fórmulas e tabelas addrlib RDNA/Scarlett já validadas de `victory-formats`, rodando em command queue/compute dedicada com ring fixo de `128 MiB` e barreiras limpas).
- **Critério de Aceitação:**
  - Teste sintético de stress alocando `12 GB` de texturas em loop dentro de um orçamento simulado de `5 GB` sem OOM e com eviction determinístico.
  - No jogo real (quando integrado na Fase 5): **0 mensagens** de falta de sala para texturas novas e controle de RAM total abaixo de `14,5 GB` no processo/sistema.

### Fase 3 — Descritores 1:1 Direct-to-Host (`motor4-descriptors`)
- **Objetivo:** Derrubar o custo de descritores de `~21–25 ms/frame` para **`< 1 ms/frame`**.
- **Entregáveis:**
  - Implementação completa de `ID3D12DescriptorHeap` (CBV/SRV/UAV shader-visible + non-shader-visible, RTV, DSV, Sampler) gravando handles traduzidos diretamente na criação (`Create*View`) e na cópia (`CopyDescriptors*`).
  - Mapeamento O(1) GPU-VA → Host Resource para Root CBVs/SRVs/UAVs e resolução incremental apenas para texturas cuja residência mudou após eviction LRU.
- **Critério de Aceitação:**
  - Testes unitários de aliasing de descritores, `CopyDescriptorsSimple`, `CopyDescriptors` disperso e bindless table lookup em tempo constante O(1).
  - Nenhum scan global de heaps por draw ou por submit.

### Fase 4 — Command Lists 1:1 Pass-Through & Ponte de Pipelines (`motor4-commands`, `motor4-pipelines`)
- **Objetivo:** Eliminar o replay serializado (`Rec`) e liberar paralelismo multi-core de gravação nas threads nativas do GTA VI.
- **Entregáveis:**
  - `CommandList` e `CommandAllocator` 1:1 com o D3D12 host por thread de gravação, reciclados por fence hardware sem locks globais no `Draw*`/`Dispatch`/`IASet*`/`OMSet*`.
  - Tradutor inline de barriers Xbox → PC (`ResourceBarrier`) e root constants sem heap allocation (stack `[u32; 64]`).
  - `motor4-pipelines`: consumo direto do `victory-shader` + `cache-klbf-lab39/pipelines` (27.131 PSOs) + skip list (`skip-amd.txt`), garantindo PSO lookup lock-free (`RwLock`/sharded map) sem travar render threads.
- **Critério de Aceitação:**
  - Teste de stress multi-thread gravando 6 command lists simultâneas por 1.000 frames virtuais e submetendo via `ExecuteCommandLists` com fences D3D12 válidas.
  - Zero `unimplemented`/stub silencioso em comandos D3D12 usados pelo GTA VI; qualquer comando faltante loga erro explícito.

### Fase 5 — Runtime Completo, Depth/UAV Twins, TexBack Seguro & Boot do GTA VI (`motor4-runtime`)
- **Objetivo:** Subir o GTA VI completo usando **exclusivamente** o novo backend `motor4-*`, sem código de comunicação do `victory-gpu` legado.
- **Entregáveis:**
  - `Device`, `CommandQueue` (Direct/Compute/Copy), `Fence`, `QueryHeap`, `CommandSignature`, `SwapChain` DXGI (1280×720 Series S com **Renderer 6 `VICTORY_UPSCALER=6`** ativo).
  - Suporte completo a **Depth textures com UAV** (twins sincronizados apenas nos passes necessários, sem cópia redundante) e **Readback Whitelist (`texback`)** assíncrono com validação `untouched` contra reuso de memória.
  - Desabilitação de `victory-gpu` no build padrão do novo motor.
- **Critério de Aceitação:**
  - Boot completo do GTA VI até o menu principal e carregamento do save ingame (`Mandy_Save`), sem crashes, sem stubs silenciosos e com telemetria completa impressa a cada 5 s no log.

### Fase 6 — Validação & Correção Visual Completa Ingame
- **Objetivo:** Garantir **100% de fidelidade visual** antes de qualquer ajuste agressivo de performance.
- **Checklist obrigatório de validação visual com o usuário:**
  1. **Cabelo do Jason e personagens:** visíveis antes, durante e **depois de pausar/despausar** o jogo.
  2. **Texturas de perto e de longe:** zero troca por low-mip travado, zero blocos pretos/roxo/corrompidos, `0` recusas de VRAM.
  3. **Iluminação, sombras e reflexos:** sem `Floor Shimmer` e sem flashes/flickering de barra ou sincronização.
  4. **Água e física de barcos:** ocean heightmap `texback` funcionando sem crash (`0xc0000005`) e sem dessincronização.
  5. **Menu de pausa e HUD:** abertura/fechamento estável sem GPU Hang (`0x887A0005` / `0x887A0006`).
- **Critério de Aceitação:**
  - Sessão contínua ≥ 10 minutos ingame (incluindo múltiplos pauses, movimentação de câmera e deslocamento pelo mapa) sem regressão visual reportada nem `DXGI_ERROR_DEVICE_*`.

### Fase 7 — Profiling Profundo, Otimização Ryzen 5 4500 / RX 6600 & Validação Final
- **Objetivo:** Medir gargalos restantes no novo motor limpo e extrair o máximo FPS nativo sustentável.
- **Métricas obrigatórias (antes `v2.7.0` vs depois `Motor 4`):**
  - FPS médio, 1% low, 0,1% low, frametime (CPU thread vs Submit vs GPU busy %).
  - Tempo gasto em memória/uploads, descritores, barriers, gravação de comandos e readback.
  - Consumo de RAM de trabalho/commit (limite seguro <14,5 GB) e VRAM alocada/reservada (RX 6600 8 GB).
- **Otimizações permitidas nesta fase (somente se comprovadas por perfilamento):**
  - Ajuste de topologia de threads/workers para 6C/12T Zen 2 (evitar contenção nos 8 MB L3 do CCX e respeitar prioridade Normal do processo).
  - Batched GPU copies e barrier deduplication local por command list.
  - Melhorias específicas RDNA 2 (`gfx1032`) sem reduzir qualidade visual nem ligar FrameGen.

---

## 6. Estado dos Subsistemas Hoje (Tabela de Referência para Handoff)

| Subsistema | Crate / Local Atual | Estado Atual (`v2.7.0`) | Destino no Motor 4 (Opção A) |
| :--- | :--- | :--- | :--- |
| Loader PE32+, TLS, Crashes, Upscaler 6 | `crates/victory-loader` | **Estável / Pronto** | **Manter intacto** |
| HLE Xbox/GDK, DirectStorage, XMem, Audio, Input | `crates/victory-hle` | **Funcional** | **Manter + conectar a `victory-gfx-abi`** |
| Tradutor RDNA2/DXIL & Cache 27.131 PSOs | `crates/victory-shader` | **Estável / Intocável** | **Manter 100% intacto** |
| Detile/Swizzle/Formatos Xbox | `crates/victory-formats` | **Estável / Funcional** | **Manter e reutilizar addrlib** |
| Memória CPU↔GPU (`Shadow`/`Watch`/`Fabric`) | `victory-gpu/src/{shadow,watch,fabric,inplace}.rs` | **Gargalo Crítico (`~67 ms/frame` + bugs)** | **Substituir do zero por `motor4-memory`** |
| Gerenciador de VRAM & Texturas | `victory-gpu/src/{texture,residency,placement}.rs` | **Saturado (`17k` recusas em 8GB)** | **Substituir do zero por `motor4-memory` (LRU + orçamento)** |
| Descritores (`sync_heaps`) | `victory-gpu/src/descriptor*` | **Gargalo (`~21 ms/frame`)** | **Substituir do zero por `motor4-descriptors`** |
| Command Lists (`Rec`/Replay/`Thin`) | `victory-gpu/src/list*` + `host.rs` | **Serializado / Quebrado com `Thin`** | **Substituir do zero por `motor4-commands`** |
| Runtime D3D12, Barriers, Depth Twins, TexBack | `victory-gpu/src/{device,queue,texback}.rs` | **Acoplado ao legado** | **Reescrever limpo em `motor4-runtime`** |
| Launcher GUI + Scripts | `launcher/Program.cs`, `run-motor3.ps1` | **Atualizado para `v2.7.0`** | **Adicionar opção Motor 4 lado a lado (`run-motor4.ps1`)** |

---

## 7. Como a Próxima IA Deve Retomar Imediatamente

1. **Ler primeiro:**
   - `C:\Users\gabri\Downloads\message.txt` (diretrizes atualizadas do projeto)
   - `C:\Users\gabri\Downloads\victory-motor3\docs\MOTOR4_ARCHITECTURAL_PLAN.md` (este documento)
   - `C:\Users\gabri\Downloads\victory-motor3\crates\victory-hle\src\modules\d3d12x.rs` e `xmem.rs`
2. **Não mexer em:** `victory-klbf-lab39` (Motor 1), `crates/victory-shader`, `cache-klbf-lab39`, nem executar o jogo ou `git push`.
3. **Primeiro passo de código:** iniciar pela **Fase 0 (`crates/victory-gfx-abi`)**, isolando os 11 arquivos listados na Seção 3 para que a criação de `motor4-*` ocorra em paralelo limpo, sem quebrar a build `v2.7.0` de referência.
4. **Atualizar este arquivo** ao final de cada fase concluída com: estado, testes executados, resultados reais de log/benchmark e pendências abertas.
