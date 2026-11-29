using System;
using System.Collections.Generic;
using System.Diagnostics;
using System.Drawing;
using System.Drawing.Drawing2D;
using System.Drawing.Text;
using System.Globalization;
using System.IO;
using System.Runtime.InteropServices;
using System.Windows.Forms;

namespace VictoryLauncher
{
    sealed class BuildEntry
    {
        public string Name;
        public string Meta;
        public string Badge;
        public string ScriptPath;
        public string ExePath;
        public bool IsLegacyGLeaf;
        public bool Available;
    }

    sealed class PresetEntry
    {
        public string TitlePt;
        public string TitleEn;
        public string SubPt;
        public string SubEn;
        public string TagPt;
        public string TagEn;
        public Color TagColor;
        public string Args;
    }

    sealed class KeyBindingItem
    {
        public string Id;
        public string LabelPt;
        public string LabelEn;
        public string DefaultKey;
        public string Key;
        public Color Accent;
    }

    static class L10n
    {
        public static bool IsEn = false;
        public static string T(string pt, string en) { return IsEn ? en : pt; }
    }

    static class UiTheme
    {
        public static readonly Color Bg = Color.FromArgb(12, 14, 19);
        public static readonly Color Surface = Color.FromArgb(19, 22, 30);
        public static readonly Color SurfaceHover = Color.FromArgb(26, 31, 42);
        public static readonly Color SurfaceActive = Color.FromArgb(26, 35, 50);
        public static readonly Color SurfaceDisabled = Color.FromArgb(16, 18, 24);
        public static readonly Color Border = Color.FromArgb(34, 41, 56);
        public static readonly Color BorderHover = Color.FromArgb(58, 70, 95);
        public static readonly Color Cyan = Color.FromArgb(34, 211, 238);
        public static readonly Color Pink = Color.FromArgb(244, 63, 148);
        public static readonly Color Green = Color.FromArgb(52, 211, 153);
        public static readonly Color Amber = Color.FromArgb(251, 191, 36);
        public static readonly Color Blurple = Color.FromArgb(114, 137, 218);
        public static readonly Color Red = Color.FromArgb(248, 113, 113);
        public static readonly Color Blue = Color.FromArgb(96, 165, 250);
        public static readonly Color Slate = Color.FromArgb(148, 163, 184);
        public static readonly Color Text = Color.FromArgb(241, 245, 249);
        public static readonly Color Muted = Color.FromArgb(132, 146, 168);
        public static readonly Color Dim = Color.FromArgb(72, 82, 100);

        [DllImport("dwmapi.dll")]
        private static extern int DwmSetWindowAttribute(IntPtr hwnd, int attr, ref int attrValue, int attrSize);

        public static void ApplyDarkFrame(IntPtr hwnd)
        {
            try
            {
                int dark = 1;
                DwmSetWindowAttribute(hwnd, 20, ref dark, sizeof(int));
                int corner = 2;
                DwmSetWindowAttribute(hwnd, 33, ref corner, sizeof(int));
            }
            catch { }
        }

        public static GraphicsPath RoundedRect(Rectangle r, int radius)
        {
            int d = Math.Max(2, radius * 2);
            GraphicsPath path = new GraphicsPath();
            path.AddArc(r.X, r.Y, d, d, 180, 90);
            path.AddArc(r.Right - d, r.Y, d, d, 270, 90);
            path.AddArc(r.Right - d, r.Bottom - d, d, d, 0, 90);
            path.AddArc(r.X, r.Bottom - d, d, d, 90, 90);
            path.CloseFigure();
            return path;
        }

        /// Draws crisp vector Brazil flag inside `r`.
        public static void DrawBrazilFlag(Graphics g, Rectangle r)
        {
            var oldClip = g.Clip;
            using (var clipPath = RoundedRect(r, 2))
            {
                g.SetClip(clipPath, CombineMode.Intersect);
                using (var bGreen = new SolidBrush(Color.FromArgb(0, 156, 59)))
                    g.FillRectangle(bGreen, r);

                PointF[] diamond = new PointF[]
                {
                    new PointF(r.X + r.Width * 0.50f, r.Y + r.Height * 0.14f),
                    new PointF(r.X + r.Width * 0.88f, r.Y + r.Height * 0.50f),
                    new PointF(r.X + r.Width * 0.50f, r.Y + r.Height * 0.86f),
                    new PointF(r.X + r.Width * 0.12f, r.Y + r.Height * 0.50f)
                };
                using (var bYellow = new SolidBrush(Color.FromArgb(255, 223, 0)))
                    g.FillPolygon(bYellow, diamond);

                float d = r.Height * 0.44f;
                float cx = r.X + (r.Width - d) * 0.5f;
                float cy = r.Y + (r.Height - d) * 0.5f;
                using (var bBlue = new SolidBrush(Color.FromArgb(0, 39, 118)))
                    g.FillEllipse(bBlue, cx, cy, d, d);

                using (var pWhite = new Pen(Color.White, Math.Max(1f, r.Height * 0.08f)))
                    g.DrawLine(pWhite, cx + d * 0.08f, cy + d * 0.44f, cx + d * 0.92f, cy + d * 0.60f);
            }
            g.Clip = oldClip;
        }

        /// Draws crisp vector US flag inside `r`.
        public static void DrawUsFlag(Graphics g, Rectangle r)
        {
            var oldClip = g.Clip;
            using (var clipPath = RoundedRect(r, 2))
            {
                g.SetClip(clipPath, CombineMode.Intersect);
                using (var bWhite = new SolidBrush(Color.White))
                    g.FillRectangle(bWhite, r);

                float stripeH = r.Height / 7f;
                using (var bRed = new SolidBrush(Color.FromArgb(191, 10, 48)))
                {
                    for (int i = 0; i < 7; i += 2)
                        g.FillRectangle(bRed, r.X, r.Y + i * stripeH, r.Width, stripeH + 0.5f);
                }

                RectangleF canton = new RectangleF(r.X, r.Y, r.Width * 0.46f, r.Height * 0.56f);
                using (var bBlue = new SolidBrush(Color.FromArgb(0, 40, 104)))
                    g.FillRectangle(bBlue, canton);

                using (var bStar = new SolidBrush(Color.White))
                {
                    float dot = Math.Max(1.1f, r.Height * 0.09f);
                    for (int row = 0; row < 3; row++)
                    {
                        for (int col = 0; col < 3; col++)
                        {
                            float sx = canton.X + canton.Width * (0.20f + col * 0.30f) - dot * 0.5f;
                            float sy = canton.Y + canton.Height * (0.22f + row * 0.28f) - dot * 0.5f;
                            g.FillEllipse(bStar, sx, sy, dot, dot);
                        }
                    }
                }
            }
            g.Clip = oldClip;
        }
    }

    sealed class DiscordConfigForm : Form
    {
        public string AppIdValue { get; private set; }
        public bool HideTitleValue { get; private set; }

        private readonly TextBox _tbId;
        private readonly CheckBox _cbHide;

        public DiscordConfigForm(string currentId, bool hideTitle)
        {
            AppIdValue = currentId ?? "";
            HideTitleValue = hideTitle;

            Text = "Discord Rich Presence";
            StartPosition = FormStartPosition.CenterParent;
            FormBorderStyle = FormBorderStyle.FixedDialog;
            MaximizeBox = false;
            MinimizeBox = false;
            BackColor = UiTheme.Bg;
            ForeColor = UiTheme.Text;
            ClientSize = new Size(420, 215);
            Font = new Font("Segoe UI", 9f);

            var lblTitle = new Label
            {
                Text = "DISCORD RICH PRESENCE (FLAMINGO)",
                Font = new Font("Segoe UI Semibold", 9.5f, FontStyle.Bold),
                ForeColor = UiTheme.Blurple,
                Location = new Point(20, 16),
                AutoSize = true
            };

            var lblHint = new Label
            {
                Text = L10n.T("Cole o Application ID do Discord Developer Portal (somente dígitos):", "Paste your Discord Developer Portal Application ID (digits only):"),
                ForeColor = UiTheme.Muted,
                Location = new Point(20, 42),
                Size = new Size(380, 20)
            };

            _tbId = new TextBox
            {
                Text = AppIdValue,
                BackColor = UiTheme.Surface,
                ForeColor = UiTheme.Text,
                BorderStyle = BorderStyle.FixedSingle,
                Font = new Font("Consolas", 10.5f),
                Location = new Point(20, 68),
                Size = new Size(380, 26)
            };

            _cbHide = new CheckBox
            {
                Text = L10n.T("Ocultar nome do jogo no status (mostrar apenas FPS e tempo)", "Hide game title in status (show FPS and elapsed time only)"),
                Checked = hideTitle,
                ForeColor = UiTheme.Text,
                BackColor = UiTheme.Bg,
                Location = new Point(20, 106),
                Size = new Size(380, 24)
            };

            var lblPortal = new LinkLabel
            {
                Text = L10n.T("Abrir Discord Developer Portal", "Open Discord Developer Portal"),
                LinkColor = UiTheme.Cyan,
                ActiveLinkColor = UiTheme.Pink,
                Location = new Point(20, 134),
                AutoSize = true
            };
            lblPortal.LinkClicked += (s, e) =>
            {
                try { Process.Start("https://discord.com/developers/applications"); } catch { }
            };

            var btnCancel = new Button
            {
                Text = L10n.T("Cancelar", "Cancel"),
                FlatStyle = FlatStyle.Flat,
                BackColor = UiTheme.Surface,
                ForeColor = UiTheme.Text,
                Location = new Point(214, 166),
                Size = new Size(88, 32),
                DialogResult = DialogResult.Cancel
            };
            btnCancel.FlatAppearance.BorderColor = UiTheme.Border;

            var btnSave = new Button
            {
                Text = L10n.T("Salvar", "Save"),
                FlatStyle = FlatStyle.Flat,
                BackColor = UiTheme.Blurple,
                ForeColor = Color.White,
                Font = new Font("Segoe UI Semibold", 9f, FontStyle.Bold),
                Location = new Point(310, 166),
                Size = new Size(90, 32)
            };
            btnSave.FlatAppearance.BorderSize = 0;
            btnSave.Click += (s, e) =>
            {
                string cleaned = _tbId.Text.Trim();
                if (cleaned.Length > 0)
                {
                    foreach (char c in cleaned)
                    {
                        if (c < '0' || c > '9')
                        {
                            MessageBox.Show(
                                this,
                                L10n.T("O Application ID deve conter apenas números.", "Application ID must contain digits only."),
                                "Discord RPC",
                                MessageBoxButtons.OK,
                                MessageBoxIcon.Warning);
                            return;
                        }
                    }
                }
                AppIdValue = cleaned;
                HideTitleValue = _cbHide.Checked;
                DialogResult = DialogResult.OK;
                Close();
            };

            Controls.AddRange(new Control[] { lblTitle, lblHint, _tbId, _cbHide, lblPortal, btnCancel, btnSave });
            AcceptButton = btnSave;
            CancelButton = btnCancel;
            Shown += (s, e) => UiTheme.ApplyDarkFrame(Handle);
        }
    }

    sealed class KeymapForm : Form
    {
        private readonly List<KeyBindingItem> _items;
        private readonly float _scale;
        private Rectangle[] _rowRects;
        private Rectangle _resetRect;
        private Rectangle _cancelRect;
        private Rectangle _saveRect;
        private int _hoverRow = -1;
        private int _hoverBtn = -1;
        private int _listeningIndex = -1;
        private string _hint;

        private int S(int v) { return (int)Math.Round(v * _scale); }

        public KeymapForm(List<KeyBindingItem> items, float scale)
        {
            _items = items;
            _scale = scale;
            _hint = L10n.T("Clique em um botão do Xbox e pressione a tecla desejada (ESC cancela • DEL desativa).", "Click an Xbox button and press the desired key (ESC cancels • DEL disables).");
            Text = L10n.T("Mapear Controles — Xbox → Teclado", "Map Controls — Xbox → Keyboard");
            StartPosition = FormStartPosition.CenterParent;
            FormBorderStyle = FormBorderStyle.FixedDialog;
            MaximizeBox = false;
            MinimizeBox = false;
            BackColor = UiTheme.Bg;
            ForeColor = UiTheme.Text;
            DoubleBuffered = true;
            KeyPreview = true;
            SetStyle(ControlStyles.AllPaintingInWmPaint | ControlStyles.UserPaint | ControlStyles.OptimizedDoubleBuffer, true);

            int rowsPerCol = (_items.Count + 1) / 2;
            ClientSize = new Size(S(620), S(72) + rowsPerCol * S(30) + S(80));
            ComputeLayout();

            MouseMove += OnMouseMoveCanvas;
            MouseDown += OnMouseDownCanvas;
            KeyDown += OnKeyDownCanvas;
            Shown += (s, e) => UiTheme.ApplyDarkFrame(Handle);
        }

        private void ComputeLayout()
        {
            _rowRects = new Rectangle[_items.Count];
            int pad = S(18);
            int gap = S(12);
            int colW = (ClientSize.Width - pad * 2 - gap) / 2;
            int rowsPerCol = (_items.Count + 1) / 2;
            int startY = S(58);
            for (int i = 0; i < _items.Count; i++)
            {
                int col = i / rowsPerCol;
                int row = i % rowsPerCol;
                _rowRects[i] = new Rectangle(pad + col * (colW + gap), startY + row * S(30), colW, S(25));
            }
            int btnY = startY + rowsPerCol * S(30) + S(32);
            _resetRect = new Rectangle(pad, btnY, S(150), S(32));
            _cancelRect = new Rectangle(ClientSize.Width - pad - S(248), btnY, S(108), S(32));
            _saveRect = new Rectangle(ClientSize.Width - pad - S(132), btnY, S(132), S(32));
        }

        protected override void OnPaint(PaintEventArgs e)
        {
            Graphics g = e.Graphics;
            g.SmoothingMode = SmoothingMode.AntiAlias;
            g.TextRenderingHint = TextRenderingHint.ClearTypeGridFit;

            int pad = S(18);
            using (var fTitle = new Font("Segoe UI Semibold", 11f, FontStyle.Bold))
            using (var fSub = new Font("Segoe UI", 8.2f))
            using (var fRow = new Font("Segoe UI", 8.4f))
            using (var fKey = new Font("Segoe UI Semibold", 8f, FontStyle.Bold))
            using (var bPri = new SolidBrush(UiTheme.Text))
            using (var bMut = new SolidBrush(UiTheme.Muted))
            using (var sfC = new StringFormat { Alignment = StringAlignment.Center, LineAlignment = StringAlignment.Center })
            {
                g.DrawString(L10n.T("MAPEAMENTO XBOX → TECLADO", "XBOX → KEYBOARD MAPPING"), fTitle, bPri, pad, S(14));
                g.DrawString(L10n.T("Clique em qualquer ação para redefinir a tecla", "Click any action to rebind its key"), fSub, bMut, pad, S(36));

                for (int i = 0; i < _items.Count; i++)
                {
                    var item = _items[i];
                    Rectangle r = _rowRects[i];
                    bool listening = (i == _listeningIndex);
                    bool hover = (i == _hoverRow);

                    Color bg = listening ? Color.FromArgb(40, UiTheme.Pink) : (hover ? UiTheme.SurfaceHover : UiTheme.Surface);
                    Color border = listening ? UiTheme.Pink : (hover ? UiTheme.Cyan : UiTheme.Border);
                    using (var p = UiTheme.RoundedRect(r, S(5)))
                    using (var bBg = new SolidBrush(bg))
                    using (var pen = new Pen(border, listening ? 1.3f : 1f))
                    {
                        g.FillPath(bBg, p);
                        g.DrawPath(pen, p);
                    }
                    using (var bDot = new SolidBrush(item.Accent))
                        g.FillEllipse(bDot, r.X + S(8), r.Y + S(8), S(7), S(7));
                    g.DrawString(L10n.IsEn ? item.LabelEn : item.LabelPt, fRow, bPri, r.X + S(21), r.Y + S(4));

                    string keyText = listening ? L10n.T("TECLA...", "KEY...") : (string.IsNullOrEmpty(item.Key) || item.Key == "NONE" ? "OFF" : item.Key);
                    bool modified = !string.Equals(item.Key, item.DefaultKey, StringComparison.OrdinalIgnoreCase);
                    Color kColor = listening ? UiTheme.Pink : (modified ? UiTheme.Cyan : UiTheme.Green);
                    Rectangle kr = new Rectangle(r.Right - S(94), r.Y + S(3), S(89), r.Height - S(6));
                    using (var kp = UiTheme.RoundedRect(kr, S(4)))
                    using (var bKBg = new SolidBrush(Color.FromArgb(28, kColor)))
                    using (var bKTxt = new SolidBrush(kColor))
                    {
                        g.FillPath(bKBg, kp);
                        g.DrawString(keyText, fKey, bKTxt, kr, sfC);
                    }
                }

                int rowsPerCol = (_items.Count + 1) / 2;
                int hintY = S(58) + rowsPerCol * S(30) + S(8);
                using (var bHint = new SolidBrush(_listeningIndex >= 0 ? UiTheme.Pink : UiTheme.Amber))
                    g.DrawString(_hint, fSub, bHint, pad, hintY);

                DrawBtn(g, _resetRect, L10n.T("Restaurar Padrão", "Reset Defaults"), false, _hoverBtn == 1, sfC);
                DrawBtn(g, _cancelRect, L10n.T("Cancelar", "Cancel"), false, _hoverBtn == 2, sfC);
                DrawBtn(g, _saveRect, L10n.T("Salvar", "Save"), true, _hoverBtn == 0, sfC);
            }
        }

        private void DrawBtn(Graphics g, Rectangle r, string text, bool primary, bool hover, StringFormat sf)
        {
            using (var path = UiTheme.RoundedRect(r, S(7)))
            {
                if (primary)
                {
                    using (var grad = new LinearGradientBrush(r, UiTheme.Pink, UiTheme.Cyan, 0f))
                        g.FillPath(grad, path);
                }
                else
                {
                    using (var bBg = new SolidBrush(hover ? UiTheme.SurfaceHover : UiTheme.Surface))
                    using (var pen = new Pen(hover ? UiTheme.BorderHover : UiTheme.Border, 1f))
                    {
                        g.FillPath(bBg, path);
                        g.DrawPath(pen, path);
                    }
                }
            }
            using (var f = new Font("Segoe UI Semibold", 8.6f, FontStyle.Bold))
            using (var b = new SolidBrush(primary ? Color.FromArgb(10, 12, 18) : UiTheme.Text))
                g.DrawString(text, f, b, r, sf);
        }

        private void OnMouseMoveCanvas(object sender, MouseEventArgs e)
        {
            int oldRow = _hoverRow, oldBtn = _hoverBtn;
            _hoverRow = -1; _hoverBtn = -1;
            for (int i = 0; i < _rowRects.Length; i++)
                if (_rowRects[i].Contains(e.Location)) { _hoverRow = i; break; }
            if (_saveRect.Contains(e.Location)) _hoverBtn = 0;
            else if (_resetRect.Contains(e.Location)) _hoverBtn = 1;
            else if (_cancelRect.Contains(e.Location)) _hoverBtn = 2;
            Cursor = (_hoverRow >= 0 || _hoverBtn >= 0) ? Cursors.Hand : Cursors.Default;
            if (oldRow != _hoverRow || oldBtn != _hoverBtn) Invalidate();
        }

        private void OnMouseDownCanvas(object sender, MouseEventArgs e)
        {
            if (e.Button != MouseButtons.Left) return;
            for (int i = 0; i < _rowRects.Length; i++)
            {
                if (_rowRects[i].Contains(e.Location))
                {
                    _listeningIndex = (_listeningIndex == i) ? -1 : i;
                    string lbl = L10n.IsEn ? _items[i].LabelEn : _items[i].LabelPt;
                    _hint = _listeningIndex >= 0
                        ? L10n.T("Pressione uma tecla para \"" + lbl + "\" (ESC cancela • DEL desativa)", "Press a key for \"" + lbl + "\" (ESC cancels • DEL disables)")
                        : L10n.T("Clique em um botão do Xbox e pressione a tecla desejada.", "Click an Xbox button and press the desired key.");
                    Invalidate();
                    return;
                }
            }
            if (_resetRect.Contains(e.Location))
            {
                _listeningIndex = -1;
                foreach (var it in _items) it.Key = it.DefaultKey;
                _hint = L10n.T("Padrões restaurados.", "Defaults restored.");
                Invalidate();
            }
            else if (_cancelRect.Contains(e.Location)) { DialogResult = DialogResult.Cancel; Close(); }
            else if (_saveRect.Contains(e.Location)) { DialogResult = DialogResult.OK; Close(); }
        }

        protected override bool ProcessCmdKey(ref Message msg, Keys keyData)
        {
            if (_listeningIndex >= 0) { HandleCapturedKey(keyData & Keys.KeyCode); return true; }
            return base.ProcessCmdKey(ref msg, keyData);
        }

        private void OnKeyDownCanvas(object sender, KeyEventArgs e)
        {
            if (_listeningIndex >= 0) { HandleCapturedKey(e.KeyCode); e.Handled = true; e.SuppressKeyPress = true; return; }
            if (e.KeyCode == Keys.Escape) { DialogResult = DialogResult.Cancel; Close(); }
        }

        private void HandleCapturedKey(Keys code)
        {
            if (_listeningIndex < 0) return;
            if (code == Keys.Escape) { _listeningIndex = -1; _hint = L10n.T("Cancelado.", "Canceled."); Invalidate(); return; }
            string mapped = code == Keys.Delete ? "NONE" : KeyToSpec(code);
            if (string.IsNullOrEmpty(mapped)) { _hint = L10n.T("Tecla não suportada.", "Unsupported key."); Invalidate(); return; }
            var target = _items[_listeningIndex];
            if (mapped != "NONE")
                foreach (var other in _items)
                    if (other != target && string.Equals(other.Key, mapped, StringComparison.OrdinalIgnoreCase))
                        other.Key = "NONE";
            target.Key = mapped;
            _listeningIndex = -1;
            _hint = (L10n.IsEn ? target.LabelEn : target.LabelPt) + " = " + mapped;
            Invalidate();
        }

        private static string KeyToSpec(Keys code)
        {
            if (code >= Keys.A && code <= Keys.Z) return code.ToString();
            if (code >= Keys.D0 && code <= Keys.D9) return ((char)('0' + (code - Keys.D0))).ToString();
            if (code >= Keys.NumPad0 && code <= Keys.NumPad9) return "NUM" + (code - Keys.NumPad0);
            if (code >= Keys.F1 && code <= Keys.F12) return "F" + (1 + (code - Keys.F1));
            switch (code)
            {
                case Keys.Space: return "SPACE";
                case Keys.Return: return "ENTER";
                case Keys.Tab: return "TAB";
                case Keys.Back: return "BACKSPACE";
                case Keys.ShiftKey: case Keys.LShiftKey: case Keys.RShiftKey: return "SHIFT";
                case Keys.ControlKey: case Keys.LControlKey: case Keys.RControlKey: return "CTRL";
                case Keys.Menu: case Keys.LMenu: case Keys.RMenu: return "ALT";
                case Keys.CapsLock: return "CAPSLOCK";
                case Keys.Up: return "UP";
                case Keys.Down: return "DOWN";
                case Keys.Left: return "LEFT";
                case Keys.Right: return "RIGHT";
                case Keys.Insert: return "INSERT";
                case Keys.Home: return "HOME";
                case Keys.End: return "END";
                case Keys.PageUp: return "PGUP";
                case Keys.PageDown: return "PGDN";
                default:
                    int vk = (int)code;
                    return (vk >= 8 && vk <= 254) ? ("0x" + vk.ToString("X2")) : null;
            }
        }
    }

    sealed class ControlsForm : Form
    {
        public bool MouseCamera { get; private set; }
        public bool MouseInvertY { get; private set; }
        public float MouseSens { get; private set; }
        public string MouseButtonsMode { get; private set; }
        private readonly List<KeyBindingItem> _keymap;
        private readonly float _scale;

        private readonly CheckBox _cbCam;
        private readonly CheckBox _cbInv;
        private readonly TrackBar _tbSens;
        private readonly Label _lblSensVal;
        private readonly ComboBox _cmbBtns;

        public ControlsForm(bool cam, bool inv, float sens, string btns, List<KeyBindingItem> keymap, float scale)
        {
            MouseCamera = cam;
            MouseInvertY = inv;
            MouseSens = sens;
            MouseButtonsMode = btns;
            _keymap = keymap;
            _scale = scale;

            Text = L10n.T("Controles — Mouse & Teclado", "Controls — Mouse & Keyboard");
            StartPosition = FormStartPosition.CenterParent;
            FormBorderStyle = FormBorderStyle.FixedDialog;
            MaximizeBox = false;
            MinimizeBox = false;
            BackColor = UiTheme.Bg;
            ForeColor = UiTheme.Text;
            ClientSize = new Size(420, 260);
            Font = new Font("Segoe UI", 9f);

            var lblHdr = new Label
            {
                Text = L10n.T("MOUSE E MAPEAMENTO XBOX → TECLADO", "MOUSE & XBOX → KEYBOARD MAPPING"),
                Font = new Font("Segoe UI Semibold", 9.2f, FontStyle.Bold),
                ForeColor = UiTheme.Cyan,
                Location = new Point(20, 16),
                AutoSize = true
            };

            _cbCam = new CheckBox
            {
                Text = L10n.T("Mouse como Câmera (Analógico Direito • F9 trava/solta)", "Mouse as Camera (Right Stick • F9 locks/unlocks)"),
                Checked = cam,
                ForeColor = UiTheme.Text,
                Location = new Point(20, 46),
                Size = new Size(380, 24)
            };

            _cbInv = new CheckBox
            {
                Text = L10n.T("Inverter Eixo Y", "Invert Y Axis"),
                Checked = inv,
                ForeColor = UiTheme.Muted,
                Location = new Point(20, 72),
                Size = new Size(160, 24)
            };

            var lblSens = new Label { Text = L10n.T("Sensibilidade:", "Sensitivity:"), ForeColor = UiTheme.Muted, Location = new Point(20, 108), AutoSize = true };
            _lblSensVal = new Label { Text = sens.ToString("0.0", CultureInfo.InvariantCulture) + "x", ForeColor = UiTheme.Cyan, Font = new Font("Segoe UI Semibold", 9f, FontStyle.Bold), Location = new Point(358, 108), AutoSize = true };
            _tbSens = new TrackBar
            {
                Minimum = 2,
                Maximum = 40,
                Value = Math.Max(2, Math.Min(40, (int)Math.Round(sens * 10))),
                TickStyle = TickStyle.None,
                BackColor = UiTheme.Bg,
                Location = new Point(112, 102),
                Size = new Size(238, 30)
            };
            _tbSens.ValueChanged += (s, e) =>
            {
                _lblSensVal.Text = (_tbSens.Value / 10f).ToString("0.0", CultureInfo.InvariantCulture) + "x";
            };

            var lblBtns = new Label { Text = L10n.T("Botões Mouse:", "Mouse Buttons:"), ForeColor = UiTheme.Muted, Location = new Point(20, 146), AutoSize = true };
            _cmbBtns = new ComboBox
            {
                DropDownStyle = ComboBoxStyle.DropDownList,
                BackColor = UiTheme.Surface,
                ForeColor = UiTheme.Text,
                FlatStyle = FlatStyle.Flat,
                Location = new Point(118, 142),
                Size = new Size(282, 24)
            };
            _cmbBtns.Items.AddRange(new object[]
            {
                L10n.T("Dir: Atirar | Esq: Mirar", "Right: Shoot | Left: Aim"),
                L10n.T("Esq: Atirar | Dir: Mirar", "Left: Shoot | Right: Aim"),
                L10n.T("Desativado", "Disabled")
            });
            _cmbBtns.SelectedIndex = btns == "lmb_shoot" ? 1 : (btns == "off" ? 2 : 0);

            var btnKeymap = new Button
            {
                Text = L10n.T("Mapear Botões Xbox → Teclado...", "Map Xbox → Keyboard Buttons..."),
                FlatStyle = FlatStyle.Flat,
                BackColor = UiTheme.Surface,
                ForeColor = UiTheme.Cyan,
                Location = new Point(20, 180),
                Size = new Size(380, 30)
            };
            btnKeymap.FlatAppearance.BorderColor = UiTheme.Border;
            btnKeymap.Click += (s, e) =>
            {
                var copy = new List<KeyBindingItem>(_keymap.Count);
                foreach (var it in _keymap)
                    copy.Add(new KeyBindingItem { Id = it.Id, LabelPt = it.LabelPt, LabelEn = it.LabelEn, DefaultKey = it.DefaultKey, Key = it.Key, Accent = it.Accent });
                using (var dlg = new KeymapForm(copy, _scale))
                {
                    if (dlg.ShowDialog(this) == DialogResult.OK)
                    {
                        for (int i = 0; i < _keymap.Count; i++) _keymap[i].Key = copy[i].Key;
                    }
                }
            };

            var btnCancel = new Button
            {
                Text = L10n.T("Cancelar", "Cancel"),
                FlatStyle = FlatStyle.Flat,
                BackColor = UiTheme.Surface,
                ForeColor = UiTheme.Text,
                Location = new Point(214, 218),
                Size = new Size(88, 30),
                DialogResult = DialogResult.Cancel
            };
            btnCancel.FlatAppearance.BorderColor = UiTheme.Border;

            var btnSave = new Button
            {
                Text = L10n.T("Aplicar", "Apply"),
                FlatStyle = FlatStyle.Flat,
                BackColor = UiTheme.Cyan,
                ForeColor = Color.FromArgb(10, 12, 18),
                Font = new Font("Segoe UI Semibold", 9f, FontStyle.Bold),
                Location = new Point(310, 218),
                Size = new Size(90, 30)
            };
            btnSave.FlatAppearance.BorderSize = 0;
            btnSave.Click += (s, e) =>
            {
                MouseCamera = _cbCam.Checked;
                MouseInvertY = _cbInv.Checked;
                MouseSens = _tbSens.Value / 10f;
                MouseButtonsMode = _cmbBtns.SelectedIndex == 1 ? "lmb_shoot" : (_cmbBtns.SelectedIndex == 2 ? "off" : "rmb_shoot");
                DialogResult = DialogResult.OK;
                Close();
            };

            Controls.AddRange(new Control[] { lblHdr, _cbCam, _cbInv, lblSens, _tbSens, _lblSensVal, lblBtns, _cmbBtns, btnKeymap, btnCancel, btnSave });
            AcceptButton = btnSave;
            CancelButton = btnCancel;
            Shown += (s, e) => UiTheme.ApplyDarkFrame(Handle);
        }
    }

    sealed class LauncherForm : Form
    {
        private static readonly string DownloadsDir = Path.Combine(
            Environment.GetFolderPath(Environment.SpecialFolder.UserProfile), "Downloads");
        private static readonly string RepoDir = Path.Combine(DownloadsDir, "victory-klbf-lab39");
        private static readonly string Motor3Dir = Path.Combine(DownloadsDir, "victory-motor3");
        private static readonly string BigCheeseDir = Path.Combine(DownloadsDir, "victory-bigcheese-amd");
        private static readonly string GLeafDir = Path.Combine(DownloadsDir, "victory-gleaf6");
        private static readonly string BackupsDir = Path.Combine(DownloadsDir, "victory-backups");
        private static readonly string DataDir = Path.Combine(DownloadsDir, "victory-data");
        private static readonly string ConfigPath = Path.Combine(DataDir, "launcher-config.ini");
        private static readonly string DiscordIdPath = Path.Combine(DataDir, "discord_app_id.txt");
        private static readonly string Motor1Ps1 = Path.Combine(RepoDir, "run-klbf-lab39.ps1");
        private static readonly string Motor3Ps1 = Path.Combine(Motor3Dir, "run-motor3.ps1");
        private static readonly string Motor2BigCheesePs1 = Path.Combine(BigCheeseDir, "run-bigcheese-rx6600.ps1");
        private static readonly string Motor2GLeafPs1 = Path.Combine(RepoDir, "run-gleaf-ka1qux.ps1");
        private static readonly string GameDir = Path.Combine(DownloadsDir, "GTA6.Xbox.v1.0.2.1-CYBERLEEK");
        private static readonly string Motor1PrecompileBat = Path.Combine(GameDir, "PreCompilar-Shaders-KLBF-Lab39-AMD.bat");
        private static readonly string Motor2PrecompileBat = Path.Combine(GameDir, "PreCompilar-Shaders-BigCheese-AMD.bat");

        private readonly List<BuildEntry> _m1Builds = new List<BuildEntry>();
        private readonly List<BuildEntry> _m2Builds = new List<BuildEntry>();
        private readonly List<BuildEntry> _m3Builds = new List<BuildEntry>();
        private readonly List<PresetEntry> _m1Presets = new List<PresetEntry>();
        private readonly List<PresetEntry> _m2Presets = new List<PresetEntry>();
        private readonly List<KeyBindingItem> _keymap = new List<KeyBindingItem>();

        private int _engine = 3; // 1 = Motor 1 (KLBF Lab 39), 2 = Motor 2 (BigCheese-AMD), 3 = Motor 3 (Zero-Copy)
        private int _selectedBuildM1 = 0;
        private int _selectedBuildM2 = 0;
        private int _selectedBuildM3 = 0;
        private int _selectedPresetM1 = 0;
        private int _selectedPresetM2 = 0;
        private int _selectedPresetM3 = 0;

        // Floating clickable version dropdown state
        private bool _verDropdownOpen = false;
        private int _verDropdownScroll = 0;
        private int _hoverDropdownItem = -1;
        private Rectangle _verBarRect;
        private Rectangle _verPopupRect;
        private Rectangle[] _verPopupItemRects = new Rectangle[0];
        private const int MaxDropdownVisible = 7;

        private int _hoverPreset = -1;
        // 0=Play, 1=Controls, 2=Shaders, 3=Logs, 4=DiscordCfg,
        // 5=LangPt, 6=LangEn, 7=Engine1, 8=Engine2, 9=VerBar,
        // 10=Unified/AmbientAir, 11=Boost/SeriesX, 12=Lite, 13=Hud, 14=Discord, 15=Close, 16=FrameGen
        private int _hoverCtrl = -1;

        private bool _enableHud = true;
        private bool _closeOnLaunch = true;
        private bool _unifiedMemory = true;
        private bool _liteGraphics = false;
        private bool _cpuGpuBoost = true;
        private bool _frameGen = false;
        private bool _ambientAir = false;
        private bool _seriesX = false;
        private bool _discordRpc = false;
        private bool _discordHideTitle = false;
        private string _discordAppId = "";
        private string _gameExePath = Path.Combine(GameDir, "game_scarlett_master.exe");
        private Image _splashArt = null;
        private Image _coverArt = null;
        private Icon _appIcon = null;
        private bool _mouseCamera = false;
        private bool _mouseInvertY = false;
        private float _mouseSens = 1.0f;
        private string _mouseButtons = "rmb_shoot";
        private bool _cacheM1Ok = false;
        private bool _cacheM2Ok = false;
        private string _status = "";
        private float _scale = 1f;

        private Rectangle _langPtRect, _langEnRect;
        private Rectangle _eng1Rect, _eng2Rect, _eng3Rect;
        private Rectangle[] _presetRects = new Rectangle[0];
        private Rectangle _optCardRect, _gameCardRect, _coverRect;
        private Rectangle _chkUnified, _chkBoost, _chkLite, _chkHud, _chkDiscord, _btnDiscordCfg, _chkClose, _chkFrameGen, _btnGamePath;
        private Rectangle _btnControls, _btnShaders, _btnLogs, _btnPlay;

        [DllImport("kernel32.dll")]
        private static extern bool SetProcessWorkingSetSize(IntPtr proc, IntPtr min, IntPtr max);
        [DllImport("psapi.dll")]
        private static extern bool EmptyWorkingSet(IntPtr hProcess);
        [DllImport("user32.dll")]
        private static extern bool SetProcessDPIAware();
        [DllImport("user32.dll", CharSet = CharSet.Auto)]
        private static extern bool DestroyIcon(IntPtr handle);

        private int S(int v) { return (int)Math.Round(v * _scale); }

        private List<BuildEntry> ActiveBuilds { get { return _engine == 1 ? _m1Builds : (_engine == 3 ? _m3Builds : _m2Builds); } }
        private List<PresetEntry> ActivePresets { get { return (_engine == 1 || _engine == 3) ? _m1Presets : _m2Presets; } }
        private int SelectedBuild
        {
            get { return _engine == 1 ? _selectedBuildM1 : (_engine == 3 ? _selectedBuildM3 : _selectedBuildM2); }
            set { if (_engine == 1) _selectedBuildM1 = value; else if (_engine == 3) _selectedBuildM3 = value; else _selectedBuildM2 = value; }
        }
        private int SelectedPreset
        {
            get { return _engine == 1 ? _selectedPresetM1 : (_engine == 3 ? _selectedPresetM3 : _selectedPresetM2); }
            set { if (_engine == 1) _selectedPresetM1 = value; else if (_engine == 3) _selectedPresetM3 = value; else _selectedPresetM2 = value; }
        }

        public LauncherForm()
        {
            Text = "Grand Theft Auto VI — Rodrion Studio Launcher";
            StartPosition = FormStartPosition.CenterScreen;
            FormBorderStyle = FormBorderStyle.FixedSingle;
            MaximizeBox = false;
            BackColor = UiTheme.Bg;
            ForeColor = UiTheme.Text;
            DoubleBuffered = true;
            KeyPreview = true;
            SetStyle(ControlStyles.AllPaintingInWmPaint | ControlStyles.UserPaint | ControlStyles.OptimizedDoubleBuffer, true);

            using (var g = CreateGraphics()) { _scale = g.DpiX / 96f; }
            _cacheM1Ok = File.Exists(Path.Combine(DataDir, "cache-klbf-lab39", "precompiled-v23-cbv.ok"))
                || File.Exists(Path.Combine(DataDir, "cache-klbf-lab39", "precompiled.ok"));
            _cacheM2Ok = File.Exists(Path.Combine(DataDir, "cache-bigcheese-amd", "shaders-done.txt"));

            InitDefaultKeymap();
            DiscoverBuilds();
            InitPresets();
            LoadConfig();
            try
            {
                string localExe = Path.Combine(AppDomain.CurrentDomain.BaseDirectory, "game_scarlett_master.exe");
                if (File.Exists(localExe) && (string.IsNullOrEmpty(_gameExePath) || !File.Exists(_gameExePath)))
                    _gameExePath = localExe;
            }
            catch { }
            ReloadGameArt();

            // Clamp selections safely
            if (_selectedBuildM1 < 0 || _selectedBuildM1 >= _m1Builds.Count) _selectedBuildM1 = 0;
            if (_selectedBuildM2 < 0 || _selectedBuildM2 >= _m2Builds.Count) _selectedBuildM2 = 0;
            if (_selectedBuildM3 < 0 || _selectedBuildM3 >= _m3Builds.Count) _selectedBuildM3 = 0;
            if (_selectedPresetM1 < 0 || _selectedPresetM1 >= _m1Presets.Count) _selectedPresetM1 = 0;
            if (_selectedPresetM2 < 0 || _selectedPresetM2 >= _m2Presets.Count) _selectedPresetM2 = 0;
            if (_selectedPresetM3 < 0 || _selectedPresetM3 >= _m1Presets.Count) _selectedPresetM3 = 0;

            ClientSize = new Size(S(900), S(680));
            ComputeLayout();

            MouseMove += OnMouseMoveCanvas;
            MouseLeave += (s, e) => { _hoverDropdownItem = -1; _hoverPreset = -1; _hoverCtrl = -1; Cursor = Cursors.Default; Invalidate(); };
            MouseDown += OnMouseDownCanvas;
            MouseDoubleClick += OnMouseDoubleClickCanvas;
            MouseWheel += OnMouseWheelCanvas;
            KeyDown += OnKeyDownCanvas;
            FormClosed += (s, e) => DisposeArt();
            Shown += (s, e) => { UiTheme.ApplyDarkFrame(Handle); TrimMemory(); };
        }

        private void DisposeArt()
        {
            if (_splashArt != null) { _splashArt.Dispose(); _splashArt = null; }
            if (_coverArt != null) { _coverArt.Dispose(); _coverArt = null; }
            if (_appIcon != null) { _appIcon.Dispose(); _appIcon = null; }
        }

        private string ResolveGameFolder()
        {
            try
            {
                if (!string.IsNullOrEmpty(_gameExePath))
                {
                    string dir = File.Exists(_gameExePath) ? Path.GetDirectoryName(_gameExePath) : (Directory.Exists(_gameExePath) ? _gameExePath : Path.GetDirectoryName(_gameExePath));
                    if (!string.IsNullOrEmpty(dir) && Directory.Exists(dir)) return dir;
                }
            }
            catch { }
            return Directory.Exists(GameDir) ? GameDir : "";
        }

        private static Image LoadScaledImage(string path, int maxW, int maxH)
        {
            if (!File.Exists(path)) return null;
            using (var src = Image.FromFile(path))
            {
                float ratio = Math.Min((float)maxW / src.Width, (float)maxH / src.Height);
                int w = ratio < 1f ? Math.Max(1, (int)(src.Width * ratio)) : src.Width;
                int h = ratio < 1f ? Math.Max(1, (int)(src.Height * ratio)) : src.Height;
                var bmp = new Bitmap(w, h);
                using (var g = Graphics.FromImage(bmp))
                {
                    g.InterpolationMode = InterpolationMode.HighQualityBicubic;
                    g.SmoothingMode = SmoothingMode.AntiAlias;
                    g.DrawImage(src, 0, 0, w, h);
                }
                return bmp;
            }
        }

        private void ReloadGameArt()
        {
            if (_splashArt != null) { _splashArt.Dispose(); _splashArt = null; }
            if (_coverArt != null) { _coverArt.Dispose(); _coverArt = null; }
            string dir = ResolveGameFolder();
            if (string.IsNullOrEmpty(dir)) return;
            try
            {
                string splash = Path.Combine(dir, "xbs_splash.png");
                if (File.Exists(splash)) _splashArt = LoadScaledImage(splash, 1024, 576);
                string cover = Path.Combine(dir, "xbs_logo_480.png");
                if (!File.Exists(cover)) cover = Path.Combine(dir, "xbs_logo_150.png");
                if (File.Exists(cover)) _coverArt = LoadScaledImage(cover, 360, 360);
                string iconPng = Path.Combine(dir, "xbs_logo_150.png");
                if (!File.Exists(iconPng)) iconPng = cover;
                if (File.Exists(iconPng))
                {
                    using (var bmp = (Bitmap)LoadScaledImage(iconPng, 64, 64))
                    {
                        IntPtr hIco = bmp.GetHicon();
                        try
                        {
                            using (Icon tmp = Icon.FromHandle(hIco))
                            {
                                Icon cloned = (Icon)tmp.Clone();
                                if (_appIcon != null) _appIcon.Dispose();
                                _appIcon = cloned;
                                Icon = _appIcon;
                            }
                        }
                        finally { DestroyIcon(hIco); }
                    }
                }
            }
            catch { }
        }

        private void DiscoverBuilds()
        {
            _m3Builds.Clear();
            string liveM3 = Path.Combine(Motor3Dir, "target", "release", "victory.exe");
            if (File.Exists(liveM3) && File.Exists(Motor3Ps1))
            {
                string dt = File.GetLastWriteTime(liveM3).ToString("dd/MM HH:mm");
                _m3Builds.Add(new BuildEntry
                {
                    Name = "Rodrion-VI (v2.7.2)",
                    Meta = "Renderer 6 TAA + MemoryLight+Retry + VRAM LRU + TabledReread • " + dt,
                    Badge = "LIVE",
                    ScriptPath = Motor3Ps1,
                    ExePath = liveM3,
                    IsLegacyGLeaf = false,
                    Available = true
                });
            }
            if (Directory.Exists(BackupsDir))
            {
                string[] m3dirs = Directory.GetDirectories(BackupsDir, "motor3-v*");
                Array.Sort(m3dirs, CompareVersionDirsDesc);
                foreach (string dir in m3dirs)
                {
                    string exe = Path.Combine(dir, "victory.exe");
                    if (!File.Exists(exe)) continue;
                    string folder = Path.GetFileName(dir);
                    string ver = folder.StartsWith("motor3-", StringComparison.OrdinalIgnoreCase)
                        ? folder.Substring("motor3-".Length)
                        : folder;
                    string dt = File.GetLastWriteTime(exe).ToString("dd/MM HH:mm");
                    string meta = ReadCommitMeta(Path.Combine(dir, "VERSION.txt"));
                    if (string.IsNullOrEmpty(meta)) meta = "Backup • " + dt;
                    else meta = meta + " • " + dt;
                    // Cada backup roda com o SEU proprio run-motor3.ps1 (flags da epoca);
                    // so cai no script atual se o backup nao tiver um.
                    string ownPs1 = Path.Combine(dir, "run-motor3.ps1");
                    string backupPs1 = File.Exists(ownPs1) ? ownPs1 : Motor3Ps1;
                    _m3Builds.Add(new BuildEntry
                    {
                        Name = "Motor 3 " + ver,
                        Meta = meta,
                        Badge = "BACKUP",
                        ScriptPath = backupPs1,
                        ExePath = exe,
                        IsLegacyGLeaf = false,
                        Available = File.Exists(backupPs1)
                    });
                }
            }
            if (_m3Builds.Count == 0)
                _m3Builds.Add(new BuildEntry { Name = "N/A", Meta = "missing", Badge = "", ScriptPath = Motor3Ps1, ExePath = "", Available = false });

            _m1Builds.Clear();
            string liveM1 = Path.Combine(RepoDir, "target", "release", "victory.exe");
            if (File.Exists(liveM1))
            {
                string dt = File.GetLastWriteTime(liveM1).ToString("dd/MM HH:mm");
                _m1Builds.Add(new BuildEntry
                {
                    Name = "Atual (v2.6.0)",
                    Meta = "KLBF Lab 39 • Fase 2 Async + GPU Detile + MemoryStack + 6T • " + dt,
                    Badge = "LIVE",
                    ScriptPath = Motor1Ps1,
                    ExePath = liveM1,
                    IsLegacyGLeaf = false,
                    Available = true
                });
            }

            if (Directory.Exists(BackupsDir))
            {
                string[] dirs = Directory.GetDirectories(BackupsDir, "motor1-v*");
                Array.Sort(dirs, CompareVersionDirsDesc);
                foreach (string dir in dirs)
                {
                    string exe = Path.Combine(dir, "victory.exe");
                    if (!File.Exists(exe)) continue;
                    string folder = Path.GetFileName(dir);
                    string ver = folder.StartsWith("motor1-", StringComparison.OrdinalIgnoreCase)
                        ? folder.Substring("motor1-".Length)
                        : folder;
                    string dt = File.GetLastWriteTime(exe).ToString("dd/MM HH:mm");
                    string meta = ReadCommitMeta(Path.Combine(dir, "VERSION.txt"));
                    if (string.IsNullOrEmpty(meta)) meta = "Backup • " + dt;
                    else meta = meta + " • " + dt;
                    _m1Builds.Add(new BuildEntry
                    {
                        Name = "Motor 1 " + ver,
                        Meta = meta,
                        Badge = "BACKUP",
                        ScriptPath = Motor1Ps1,
                        ExePath = exe,
                        IsLegacyGLeaf = false,
                        Available = true
                    });
                }
            }
            if (_m1Builds.Count == 0)
                _m1Builds.Add(new BuildEntry { Name = "N/A", Meta = "missing", Badge = "", ScriptPath = Motor1Ps1, ExePath = "", Available = false });

            _m2Builds.Clear();
            string liveBigCheese = Path.Combine(BigCheeseDir, "target", "release", "victory.exe");
            if (File.Exists(liveBigCheese))
            {
                string dt = File.GetLastWriteTime(liveBigCheese).ToString("dd/MM HH:mm");
                _m2Builds.Add(new BuildEntry
                {
                    Name = "BigCheese-AMD v2.0",
                    Meta = "RX 6600 8GB + 16GB RAM • FSR3 + FG3 • " + dt,
                    Badge = "NOVO",
                    ScriptPath = Motor2BigCheesePs1,
                    ExePath = liveBigCheese,
                    IsLegacyGLeaf = false,
                    Available = File.Exists(Motor2BigCheesePs1)
                });
            }
            if (Directory.Exists(BackupsDir))
            {
                string[] dirs2 = Directory.GetDirectories(BackupsDir, "motor2-*");
                Array.Sort(dirs2, CompareVersionDirsDesc);
                foreach (string dir in dirs2)
                {
                    string exe = Path.Combine(dir, "victory.exe");
                    if (!File.Exists(exe)) continue;
                    string folder = Path.GetFileName(dir);
                    string ver = folder.StartsWith("motor2-", StringComparison.OrdinalIgnoreCase)
                        ? folder.Substring("motor2-".Length)
                        : folder;
                    string dt = File.GetLastWriteTime(exe).ToString("dd/MM HH:mm");
                    _m2Builds.Add(new BuildEntry
                    {
                        Name = ver,
                        Meta = "Backup Motor 2 • " + dt,
                        Badge = "BACKUP",
                        ScriptPath = Motor2BigCheesePs1,
                        ExePath = exe,
                        IsLegacyGLeaf = false,
                        Available = File.Exists(Motor2BigCheesePs1)
                    });
                }
            }
            string liveGLeaf = Path.Combine(GLeafDir, "target", "release", "victory.exe");
            if (File.Exists(liveGLeaf) && File.Exists(Motor2GLeafPs1))
            {
                _m2Builds.Add(new BuildEntry
                {
                    Name = "GLeaf-6 (Ka1qux)",
                    Meta = "Motor 2 anterior • Shaders Ka1qux",
                    Badge = "LEGADO",
                    ScriptPath = Motor2GLeafPs1,
                    ExePath = liveGLeaf,
                    IsLegacyGLeaf = true,
                    Available = true
                });
            }
            if (_m2Builds.Count == 0)
                _m2Builds.Add(new BuildEntry { Name = "N/A", Meta = "missing", Badge = "", ScriptPath = Motor2BigCheesePs1, ExePath = "", Available = false });
        }

        private static int CompareVersionDirsDesc(string a, string b)
        {
            try
            {
                DateTime ta = Directory.GetLastWriteTimeUtc(a);
                DateTime tb = Directory.GetLastWriteTimeUtc(b);
                int c = tb.CompareTo(ta);
                if (c != 0) return c;
            }
            catch { }
            return StringComparer.OrdinalIgnoreCase.Compare(b, a);
        }

        private static string ReadCommitMeta(string versionFile)
        {
            if (!File.Exists(versionFile)) return "";
            try
            {
                foreach (string ln in File.ReadAllLines(versionFile))
                {
                    if (ln.StartsWith("commit=", StringComparison.OrdinalIgnoreCase))
                        return ln.Substring(7).Trim();
                    if (ln.StartsWith("Base:", StringComparison.OrdinalIgnoreCase))
                        return ln.Length > 48 ? ln.Substring(0, 48).Trim() : ln.Trim();
                }
            }
            catch { }
            return "";
        }

        private void InitPresets()
        {
            _m1Presets.Clear();
            _m1Presets.Add(new PresetEntry { TitlePt = "FSR 2.4 Equilibrado (720p)", TitleEn = "FSR 2.4 Balanced (720p)", SubPt = "720p • Frames reais puros + ms estável • Iluminação direcional", SubEn = "720p • Pure real frames + stable ms • Directional lighting", TagPt = "RECOMENDADO", TagEn = "RECOMMENDED", TagColor = UiTheme.Green, Args = "-Res720p" });
            _m1Presets.Add(new PresetEntry { TitlePt = "Alta Qualidade Gráfica (1080p)", TitleEn = "High Graphics Quality (1080p)", SubPt = "1080p • Texturas Full (Mips 0) + Reflexos + Atmosfera (sem FG)", SubEn = "1080p • Full textures (Mips 0) + Reflections + Air (no FG)", TagPt = "QUALIDADE+", TagEn = "HIGH GFX", TagColor = UiTheme.Pink, Args = "-HighGraphics" });
            _m1Presets.Add(new PresetEntry { TitlePt = "FSR 2.4 Nativo (1080p)", TitleEn = "FSR 2.4 Native (1080p)", SubPt = "1080p • Padrão nítido com menor latência e menor VRAM", SubEn = "1080p • Sharp standard with lower latency & VRAM usage", TagPt = "1080p", TagEn = "1080p", TagColor = UiTheme.Cyan, Args = "" });
            _m1Presets.Add(new PresetEntry { TitlePt = "Simple Ultraleve (720p)", TitleEn = "Simple Ultralight (720p)", SubPt = "720p • Menor consumo de RAM e VRAM", SubEn = "720p • Lowest RAM & VRAM usage", TagPt = "LEVE", TagEn = "LIGHT", TagColor = UiTheme.Blue, Args = "-SimpleUpscale -Res720p" });
            _m1Presets.Add(new PresetEntry { TitlePt = "Modo Seguro (720p)", TitleEn = "Safe Mode (720p)", SubPt = "720p • Flags conservadoras", SubEn = "720p • Conservative flags", TagPt = "SAFE", TagEn = "SAFE", TagColor = UiTheme.Amber, Args = "-Safe -Res720p" });

            _m2Presets.Clear();
            _m2Presets.Add(new PresetEntry { TitlePt = "1080p FSR3 Quality", TitleEn = "1080p FSR3 Quality", SubPt = "Visual nítido • Iluminação & texturas BigCheese • 8GB VRAM", SubEn = "Sharp 1080p • BigCheese lighting & textures • 8GB VRAM", TagPt = "RECOMENDADO", TagEn = "RECOMMENDED", TagColor = UiTheme.Green, Args = "" });
            _m2Presets.Add(new PresetEntry { TitlePt = "720p FSR3 Max FPS", TitleEn = "720p FSR3 Max FPS", SubPt = "Máximo FPS real e maior folga na RX 6600 8 GB", SubEn = "Max real FPS and extra headroom on RX 6600 8 GB", TagPt = "MAX FPS", TagEn = "MAX FPS", TagColor = UiTheme.Pink, Args = "-Res720p" });
            _m2Presets.Add(new PresetEntry { TitlePt = "1080p FSR3 + Ambient Air", TitleEn = "1080p FSR3 + Ambient Air", SubPt = "Atmosfera volumétrica + reflexos • Frames reais", SubEn = "Volumetric atmosphere + reflections • Real frames", TagPt = "ULTRA VISUAL", TagEn = "ULTRA VISUAL", TagColor = UiTheme.Cyan, Args = "-AmbientAir" });
            _m2Presets.Add(new PresetEntry { TitlePt = "720p FSR3 Estável", TitleEn = "720p FSR3 Stable", SubPt = "720p • Frames reais puros com menor latência", SubEn = "720p • Pure real frames with lowest input lag", TagPt = "ESTÁVEL", TagEn = "STABLE", TagColor = UiTheme.Blue, Args = "-Res720p" });
            _m2Presets.Add(new PresetEntry { TitlePt = "Modo Seguro (720p)", TitleEn = "Safe Mode (720p)", SubPt = "Desliga THIN/PORTs para diagnóstico", SubEn = "Disables THIN/PORTs for troubleshooting", TagPt = "SAFE", TagEn = "SAFE", TagColor = UiTheme.Amber, Args = "-Safe -Res720p" });
        }

        private void InitDefaultKeymap()
        {
            _keymap.Clear();
            Action<string, string, string, string, Color> add = (id, pt, en, def, col) =>
                _keymap.Add(new KeyBindingItem { Id = id, LabelPt = pt, LabelEn = en, DefaultKey = def, Key = def, Accent = col });
            add("A", "Botão A", "Button A", "ENTER", UiTheme.Green);
            add("B", "Botão B", "Button B", "BACKSPACE", UiTheme.Red);
            add("X", "Botão X", "Button X", "X", UiTheme.Blue);
            add("Y", "Botão Y", "Button Y", "Y", UiTheme.Amber);
            add("LB", "LB / L1", "LB / L1", "Q", UiTheme.Cyan);
            add("RB", "RB / R1", "RB / R1", "E", UiTheme.Cyan);
            add("LT", "LT / L2", "LT / L2", "Z", UiTheme.Pink);
            add("RT", "RT / R2", "RT / R2", "C", UiTheme.Pink);
            add("MENU", "Start / Menu", "Start / Menu", "ESC", UiTheme.Slate);
            add("VIEW", "Back / View", "Back / View", "TAB", UiTheme.Slate);
            add("LS", "L3", "L3", "F", UiTheme.Slate);
            add("RS", "R3", "R3", "H", UiTheme.Slate);
            add("UP", "D-Pad Cima", "D-Pad Up", "UP", UiTheme.Cyan);
            add("DOWN", "D-Pad Baixo", "D-Pad Down", "DOWN", UiTheme.Cyan);
            add("LEFT", "D-Pad Esq", "D-Pad Left", "LEFT", UiTheme.Cyan);
            add("RIGHT", "D-Pad Dir", "D-Pad Right", "RIGHT", UiTheme.Cyan);
            add("LY+", "Frente (LS ↑)", "Forward (LS ↑)", "W", UiTheme.Green);
            add("LY-", "Trás (LS ↓)", "Back (LS ↓)", "S", UiTheme.Green);
            add("LX-", "Esq (LS ←)", "Left (LS ←)", "A", UiTheme.Green);
            add("LX+", "Dir (LS →)", "Right (LS →)", "D", UiTheme.Green);
            add("RY+", "Câmera ↑", "Camera ↑", "I", UiTheme.Amber);
            add("RY-", "Câmera ↓", "Camera ↓", "K", UiTheme.Amber);
            add("RX-", "Câmera ←", "Camera ←", "J", UiTheme.Amber);
            add("RX+", "Câmera →", "Camera →", "L", UiTheme.Amber);
        }

        private string SerializeCustomKeymap()
        {
            var diffs = new List<string>();
            foreach (var it in _keymap)
                if (!string.Equals(it.Key, it.DefaultKey, StringComparison.OrdinalIgnoreCase))
                    diffs.Add(it.Id + "=" + (string.IsNullOrEmpty(it.Key) ? "NONE" : it.Key));
            return string.Join(",", diffs.ToArray());
        }

        private void ApplyKeymapString(string spec)
        {
            if (string.IsNullOrWhiteSpace(spec)) return;
            foreach (string pair in spec.Split(new[] { ',', ';' }, StringSplitOptions.RemoveEmptyEntries))
            {
                int eq = pair.IndexOf('=');
                if (eq <= 0) continue;
                string id = pair.Substring(0, eq).Trim();
                string val = pair.Substring(eq + 1).Trim().ToUpperInvariant();
                foreach (var it in _keymap)
                    if (string.Equals(it.Id, id, StringComparison.OrdinalIgnoreCase)) { it.Key = val; break; }
            }
        }

        private void LoadConfig()
        {
            try
            {
                if (File.Exists(DiscordIdPath))
                    _discordAppId = File.ReadAllText(DiscordIdPath).Trim();
            }
            catch { }

            try
            {
                if (!File.Exists(ConfigPath)) return;
                foreach (string raw in File.ReadAllLines(ConfigPath))
                {
                    int eq = raw.IndexOf('=');
                    if (eq <= 0) continue;
                    string k = raw.Substring(0, eq).Trim();
                    string v = raw.Substring(eq + 1).Trim();
                    if (k == "lang") L10n.IsEn = string.Equals(v, "en", StringComparison.OrdinalIgnoreCase);
                    else if (k == "engine") _engine = (v == "3") ? 3 : ((v == "2") ? 2 : 1);
                    else if (k == "preset")
                    {
                        int idx;
                        if (int.TryParse(v, out idx) && idx >= 0 && idx < _m1Presets.Count) _selectedPresetM1 = idx;
                    }
                    else if (k == "preset_m2")
                    {
                        int idx;
                        if (int.TryParse(v, out idx) && idx >= 0 && idx < _m2Presets.Count) _selectedPresetM2 = idx;
                    }
                    else if (k == "preset_m3")
                    {
                        int idx;
                        if (int.TryParse(v, out idx) && idx >= 0 && idx < _m1Presets.Count) _selectedPresetM3 = idx;
                    }
                    else if (k == "build_version")
                    {
                        for (int i = 0; i < _m1Builds.Count; i++)
                            if (string.Equals(_m1Builds[i].Name, v, StringComparison.OrdinalIgnoreCase)) { _selectedBuildM1 = i; break; }
                    }
                    else if (k == "build_version_m2")
                    {
                        for (int i = 0; i < _m2Builds.Count; i++)
                            if (string.Equals(_m2Builds[i].Name, v, StringComparison.OrdinalIgnoreCase)) { _selectedBuildM2 = i; break; }
                    }
                    else if (k == "build_version_m3")
                    {
                        for (int i = 0; i < _m3Builds.Count; i++)
                            if (string.Equals(_m3Builds[i].Name, v, StringComparison.OrdinalIgnoreCase)) { _selectedBuildM3 = i; break; }
                    }
                    else if (k == "hud") _enableHud = (v == "1");
                    else if (k == "close_on_launch") _closeOnLaunch = (v == "1");
                    else if (k == "unified_memory") _unifiedMemory = (v != "0");
                    else if (k == "lite_graphics") _liteGraphics = (v == "1");
                    else if (k == "cpu_gpu_boost") _cpuGpuBoost = (v == "1");
                    else if (k == "framegen") _frameGen = (v == "1");
                    else if (k == "ambient_air") _ambientAir = (v == "1");
                    else if (k == "series_x") _seriesX = (v == "1");
                    else if (k == "discord_rpc") _discordRpc = (v == "1");
                    else if (k == "discord_hide_title") _discordHideTitle = (v == "1");
                    else if (k == "mouse_camera") _mouseCamera = (v == "1");
                    else if (k == "mouse_invert_y") _mouseInvertY = (v == "1");
                    else if (k == "mouse_sens")
                    {
                        float s;
                        if (float.TryParse(v, NumberStyles.Float, CultureInfo.InvariantCulture, out s))
                            _mouseSens = Math.Max(0.2f, Math.Min(4.0f, s));
                    }
                    else if (k == "mouse_buttons" && (v == "rmb_shoot" || v == "lmb_shoot" || v == "off")) _mouseButtons = v;
                    else if (k == "keymap") ApplyKeymapString(v);
                    else if (k == "game_exe" && !string.IsNullOrEmpty(v)) _gameExePath = v;
                }
            }
            catch { }
        }

        private void SaveConfig()
        {
            try
            {
                Directory.CreateDirectory(DataDir);
                string buildName = (_selectedBuildM1 >= 0 && _selectedBuildM1 < _m1Builds.Count) ? _m1Builds[_selectedBuildM1].Name : "Atual (v2.6.0)";
                string buildNameM2 = (_selectedBuildM2 >= 0 && _selectedBuildM2 < _m2Builds.Count) ? _m2Builds[_selectedBuildM2].Name : "BigCheese-AMD v2.0";
                string buildNameM3 = (_selectedBuildM3 >= 0 && _selectedBuildM3 < _m3Builds.Count) ? _m3Builds[_selectedBuildM3].Name : "Rodrion-VI (v2.7.2)";
                File.WriteAllLines(ConfigPath, new[]
                {
                    "lang=" + (L10n.IsEn ? "en" : "pt"),
                    "engine=" + _engine,
                    "preset=" + _selectedPresetM1,
                    "preset_m2=" + _selectedPresetM2,
                    "preset_m3=" + _selectedPresetM3,
                    "build_version=" + buildName,
                    "build_version_m2=" + buildNameM2,
                    "build_version_m3=" + buildNameM3,
                    "hud=" + (_enableHud ? "1" : "0"),
                    "close_on_launch=" + (_closeOnLaunch ? "1" : "0"),
                    "unified_memory=" + (_unifiedMemory ? "1" : "0"),
                    "lite_graphics=" + (_liteGraphics ? "1" : "0"),
                    "cpu_gpu_boost=" + (_cpuGpuBoost ? "1" : "0"),
                    "framegen=" + (_frameGen ? "1" : "0"),
                    "ambient_air=" + (_ambientAir ? "1" : "0"),
                    "series_x=" + (_seriesX ? "1" : "0"),
                    "discord_rpc=" + (_discordRpc ? "1" : "0"),
                    "discord_hide_title=" + (_discordHideTitle ? "1" : "0"),
                    "mouse_camera=" + (_mouseCamera ? "1" : "0"),
                    "mouse_invert_y=" + (_mouseInvertY ? "1" : "0"),
                    "mouse_sens=" + _mouseSens.ToString("0.00", CultureInfo.InvariantCulture),
                    "mouse_buttons=" + _mouseButtons,
                    "keymap=" + SerializeCustomKeymap(),
                    "game_exe=" + _gameExePath
                });
                if (!string.IsNullOrEmpty(_discordAppId))
                    File.WriteAllText(DiscordIdPath, _discordAppId);
                else if (File.Exists(DiscordIdPath))
                    File.Delete(DiscordIdPath);
            }
            catch { }
        }

        private void ComputeLayout()
        {
            int pad = S(24);
            int w = ClientSize.Width - pad * 2; // ~852

            // Top Nav Bar: Nav links on left, Language flags & Rockstar emblem on right
            int navY = S(14);
            _btnControls = new Rectangle(pad, navY, S(86), S(24));
            _btnShaders  = new Rectangle(pad + S(90), navY, S(74), S(24));
            _btnLogs     = new Rectangle(pad + S(168), navY, S(64), S(24));

            int flagBtnW = S(52);
            int flagBtnH = S(24);
            int emblemW = S(32);
            _langEnRect = new Rectangle(ClientSize.Width - pad - emblemW - S(10) - flagBtnW, navY, flagBtnW, flagBtnH);
            _langPtRect = new Rectangle(_langEnRect.X - S(6) - flagBtnW, navY, flagBtnW, flagBtnH);

            // Hero CTA & Framed GTA VI Cover Art inside the 228px Sunset Hero
            _btnPlay = new Rectangle(pad, S(162), S(278), S(42));
            _coverRect = new Rectangle(ClientSize.Width - pad - S(146), S(58), S(146), S(146));

            // Engine Selector Cards (Row 1 below Hero)
            int engY = S(254);
            int engGap = S(10);
            int engW = (w - engGap * 2) / 3;
            _eng1Rect = new Rectangle(pad, engY, engW, S(46));
            _eng2Rect = new Rectangle(pad + engW + engGap, engY, engW, S(46));
            _eng3Rect = new Rectangle(pad + (engW + engGap) * 2, engY, w - (engW + engGap) * 2, S(46));

            // Version Selector Dropdown Bar
            int verY = engY + S(62);
            _verBarRect = new Rectangle(pad, verY, w, S(40));
            ComputeDropdownLayout();

            // Lower Two-Column Deck: Presets (Left 452px) & Options + Game Path (Right 384px)
            int deckY = verY + S(62);
            int leftW = S(452);
            int colGap = S(16);
            int rightX = pad + leftW + colGap;
            int rightW = ClientSize.Width - pad - rightX;

            var presets = ActivePresets;
            _presetRects = new Rectangle[presets.Count];
            for (int i = 0; i < presets.Count; i++)
            {
                _presetRects[i] = new Rectangle(pad, deckY + i * S(47), leftW, S(42));
            }

            // Right Column: Game Path Box + Options Card
            int cardH = 5 * S(47) - S(5); // Matches 5 preset rows cleanly (~230px)
            _optCardRect = new Rectangle(rightX, deckY, rightW, cardH);

            int inPad = S(14);
            int inW = rightW - inPad * 2;
            int inX = rightX + inPad;

            _gameCardRect = new Rectangle(inX, deckY + S(11), inW, S(34));
            _btnGamePath = new Rectangle(_gameCardRect.Right - S(94), _gameCardRect.Y + S(5), S(88), S(24));

            int togStartY = _gameCardRect.Bottom + S(10);
            int togStep = S(24);
            _chkUnified  = new Rectangle(inX, togStartY + 0 * togStep, inW, S(22));
            _chkBoost    = new Rectangle(inX, togStartY + 1 * togStep, inW, S(22));
            _chkLite     = new Rectangle(inX, togStartY + 2 * togStep, inW, S(22));
            _chkHud      = new Rectangle(inX, togStartY + 3 * togStep, inW, S(22));
            _chkClose    = new Rectangle(inX, togStartY + 4 * togStep, inW, S(22));
            _chkDiscord  = new Rectangle(inX, togStartY + 5 * togStep, inW - S(64), S(22));
            _btnDiscordCfg = new Rectangle(inX + inW - S(58), togStartY + 5 * togStep, S(58), S(22));
            _chkFrameGen = new Rectangle(inX, togStartY + 6 * togStep, inW, S(22));
        }

        private void ComputeDropdownLayout()
        {
            var builds = ActiveBuilds;
            int total = builds.Count;
            int visible = Math.Min(total, MaxDropdownVisible);
            int maxScroll = Math.Max(0, total - visible);
            if (_verDropdownScroll > maxScroll) _verDropdownScroll = maxScroll;
            if (_verDropdownScroll < 0) _verDropdownScroll = 0;

            int rowH = S(38);
            int padV = S(6);
            int popH = visible * rowH + padV * 2;
            _verPopupRect = new Rectangle(_verBarRect.X, _verBarRect.Bottom + S(4), _verBarRect.Width, popH);
            _verPopupItemRects = new Rectangle[visible];
            int scrollW = (total > visible) ? S(10) : 0;
            for (int i = 0; i < visible; i++)
            {
                _verPopupItemRects[i] = new Rectangle(
                    _verPopupRect.X + S(6),
                    _verPopupRect.Y + padV + i * rowH,
                    _verPopupRect.Width - S(12) - scrollW,
                    rowH - S(2));
            }
        }

        private static void DrawCoverImage(Graphics g, Image img, Rectangle dst)
        {
            if (img == null || dst.Width <= 0 || dst.Height <= 0) return;
            float srcRatio = (float)img.Width / img.Height;
            float dstRatio = (float)dst.Width / dst.Height;
            RectangleF srcRect;
            if (srcRatio > dstRatio)
            {
                float sw = img.Height * dstRatio;
                srcRect = new RectangleF((img.Width - sw) * 0.5f, 0f, sw, img.Height);
            }
            else
            {
                float sh = img.Width / dstRatio;
                srcRect = new RectangleF(0f, (img.Height - sh) * 0.35f, img.Width, sh);
            }
            var oldMode = g.InterpolationMode;
            g.InterpolationMode = InterpolationMode.HighQualityBicubic;
            g.DrawImage(img, dst, srcRect, GraphicsUnit.Pixel);
            g.InterpolationMode = oldMode;
        }

        private void DrawVicePalmFallback(Graphics g, Rectangle hero)
        {
            using (var sunGrad = new LinearGradientBrush(hero, Color.FromArgb(72, 34, 96), Color.FromArgb(204, 88, 128), 90f))
                g.FillRectangle(sunGrad, hero);
            using (var sunBrush = new SolidBrush(Color.FromArgb(145, 255, 198, 92)))
                g.FillEllipse(sunBrush, hero.Width - S(300), S(42), S(118), S(118));
            using (var sil = new SolidBrush(Color.FromArgb(170, 14, 16, 26)))
            {
                g.FillRectangle(sil, hero.Width - S(42), S(88), S(8), hero.Height - S(88));
                g.FillRectangle(sil, S(48), S(112), S(7), hero.Height - S(112));
            }
        }

        protected override void OnPaint(PaintEventArgs e)
        {
            Graphics g = e.Graphics;
            g.SmoothingMode = SmoothingMode.AntiAlias;
            g.TextRenderingHint = TextRenderingHint.ClearTypeGridFit;

            Color engAccent = (_engine == 3) ? UiTheme.Green : ((_engine == 1) ? UiTheme.Cyan : UiTheme.Pink);
            int pad = S(24);
            int heroH = S(234);
            Rectangle heroRect = new Rectangle(0, 0, ClientSize.Width, heroH);

            // 1. Full-bleed Vice City GTA VI Sunset Hero Banner
            if (_splashArt != null)
            {
                DrawCoverImage(g, _splashArt, heroRect);
            }
            else
            {
                DrawVicePalmFallback(g, heroRect);
            }

            // Atmospheric dusk scrim (readable left text + smooth fade into #0C0E13 body)
            using (var leftScrim = new LinearGradientBrush(heroRect, Color.FromArgb(205, 12, 14, 22), Color.FromArgb(42, 12, 14, 22), 0f))
                g.FillRectangle(leftScrim, heroRect);
            using (var topScrim = new LinearGradientBrush(new Rectangle(0, 0, ClientSize.Width, S(54)), Color.FromArgb(170, 10, 12, 18), Color.FromArgb(0, 10, 12, 18), 90f))
                g.FillRectangle(topScrim, 0, 0, ClientSize.Width, S(54));
            Rectangle fadeRect = new Rectangle(0, S(128), ClientSize.Width, heroH - S(128));
            using (var btmFade = new LinearGradientBrush(fadeRect, Color.FromArgb(0, 12, 14, 19), UiTheme.Bg, 90f))
                g.FillRectangle(btmFade, fadeRect);

            // Top 3px Vice neon accent bar
            using (var grad = new LinearGradientBrush(new Rectangle(0, 0, ClientSize.Width, S(3)), UiTheme.Pink, UiTheme.Cyan, 0f))
                g.FillRectangle(grad, 0, 0, ClientSize.Width, S(3));

            using (var fHero = new Font("Segoe UI Semibold", 22f, FontStyle.Bold))
            using (var fHeroSub = new Font("Segoe UI Semibold", 9.6f, FontStyle.Bold))
            using (var fSec = new Font("Segoe UI Semibold", 7.2f, FontStyle.Bold))
            using (var fItem = new Font("Segoe UI Semibold", 9.0f, FontStyle.Bold))
            using (var fItemSub = new Font("Segoe UI", 7.7f))
            using (var fPill = new Font("Segoe UI Semibold", 7.4f, FontStyle.Bold))
            using (var fMicro = new Font("Segoe UI", 7.0f))
            using (var bTxt = new SolidBrush(UiTheme.Text))
            using (var bMut = new SolidBrush(UiTheme.Muted))
            using (var sfC = new StringFormat { Alignment = StringAlignment.Center, LineAlignment = StringAlignment.Center })
            {
                // Top Bar Nav Pills (Controls / Shaders / Logs)
                DrawGlassNavPill(g, _btnControls, _mouseCamera ? L10n.T("Controles •", "Controls •") : L10n.T("Controles", "Controls"), _hoverCtrl == 1, fPill, sfC);
                DrawGlassNavPill(g, _btnShaders, "Shaders", _hoverCtrl == 2, fPill, sfC);
                DrawGlassNavPill(g, _btnLogs, "Logs", _hoverCtrl == 3, fPill, sfC);

                // Language flags + Rockstar Gold R★ Emblem on top-right
                DrawLangButton(g, _langPtRect, true, !L10n.IsEn, _hoverCtrl == 5, fPill, sfC);
                DrawLangButton(g, _langEnRect, false, L10n.IsEn, _hoverCtrl == 6, fPill, sfC);
                Rectangle emblemR = new Rectangle(ClientSize.Width - pad - S(28), S(12), S(28), S(28));
                using (var eb = new SolidBrush(Color.FromArgb(245, 196, 56)))
                using (var epen = new Pen(Color.FromArgb(255, 232, 130), 1.3f))
                using (var ef = new Font("Segoe UI Black", 10.5f, FontStyle.Bold))
                using (var et = new SolidBrush(Color.FromArgb(16, 16, 20)))
                {
                    g.FillEllipse(eb, emblemR);
                    g.DrawEllipse(epen, emblemR);
                    g.DrawString("R★", ef, et, emblemR, sfC);
                }

                // Hero Left: GTA VI Brand, Engine Badge, Game Path, Hardware Badges, Big CTA Button
                g.DrawString("GRAND THEFT AUTO", fHero, bTxt, pad, S(54));
                float gtaW = g.MeasureString("GRAND THEFT AUTO", fHero).Width;
                using (var bViGrad = new LinearGradientBrush(new Rectangle(pad + (int)gtaW, S(54), Math.Max(1, S(48)), Math.Max(1, S(38))), UiTheme.Pink, UiTheme.Cyan, 45f))
                    g.DrawString("VI", fHero, bViGrad, pad + gtaW - S(4), S(54));

                var builds = ActiveBuilds;
                BuildEntry activeBuild = (SelectedBuild >= 0 && SelectedBuild < builds.Count) ? builds[SelectedBuild] : builds[0];
                string engName = _engine == 3 ? "RODRION-VI ZERO-COPY" : (_engine == 1 ? "MOTOR 1 · KLBF LAB 39" : "MOTOR 2 · BIGCHEESE AMD");
                using (var bEng = new SolidBrush(engAccent))
                    g.DrawString(engName + "  ·  " + activeBuild.Name, fHeroSub, bEng, pad + S(2), S(97));

                bool cacheOk = (_engine == 1 || _engine == 3) ? _cacheM1Ok : _cacheM2Ok;
                int px = pad + S(2);
                px = DrawHeaderBadge(g, px, S(122), "Ryzen 5 4500", UiTheme.Slate, fMicro, sfC) + S(6);
                px = DrawHeaderBadge(g, px, S(122), "RX 6600 8GB ReBAR", UiTheme.Cyan, fMicro, sfC) + S(6);
                px = DrawHeaderBadge(g, px, S(122), "16GB RAM", UiTheme.Blue, fMicro, sfC) + S(6);
                DrawHeaderBadge(
                    g, px, S(122),
                    cacheOk ? L10n.T("27k Shaders ✓", "27k Shaders ✓") : L10n.T("Cache Frio", "Cold Cache"),
                    cacheOk ? UiTheme.Green : UiTheme.Amber, fMicro, sfC);

                string verTag = activeBuild.Name;
                if (verTag.Length > 20) verTag = verTag.Substring(0, 19) + "…";
                string playText = L10n.T("▶  JOGAR AGORA  ·  ", "▶  PLAY NOW  ·  ") + verTag;
                DrawActionBtn(g, _btnPlay, playText, true, !_verDropdownOpen && _hoverCtrl == 0, sfC);

                // Hero Right: Official GTA VI Framed Cover Card (from xbs_logo_480.png in game folder)
                Rectangle covShadow = new Rectangle(_coverRect.X + S(4), _coverRect.Y + S(6), _coverRect.Width, _coverRect.Height);
                using (var sp = UiTheme.RoundedRect(covShadow, S(12)))
                using (var sb = new SolidBrush(Color.FromArgb(165, 0, 0, 0)))
                    g.FillPath(sb, sp);

                using (var cp = UiTheme.RoundedRect(_coverRect, S(11)))
                {
                    var oldClip = g.Clip;
                    g.SetClip(cp);
                    if (_coverArt != null)
                    {
                        DrawCoverImage(g, _coverArt, _coverRect);
                    }
                    else
                    {
                        using (var cf = new LinearGradientBrush(_coverRect, Color.FromArgb(244, 63, 148), Color.FromArgb(34, 211, 238), 135f))
                            g.FillRectangle(cf, _coverRect);
                        using (var cfTxt = new Font("Segoe UI Black", 24f, FontStyle.Bold))
                            g.DrawString("VI", cfTxt, Brushes.White, _coverRect, sfC);
                    }
                    Rectangle strip = new Rectangle(_coverRect.X, _coverRect.Bottom - S(22), _coverRect.Width, S(22));
                    using (var stb = new SolidBrush(Color.FromArgb(200, 10, 12, 18)))
                        g.FillRectangle(stb, strip);
                    g.DrawString("XBOX SERIES · 1.0.2.1", fMicro, bTxt, strip, sfC);
                    g.Clip = oldClip;

                    using (var framePen = new Pen(Color.FromArgb(180, UiTheme.Pink), 1.6f))
                        g.DrawPath(framePen, cp);
                }

                // Divider separating Hero & Control Deck
                using (var divPen = new Pen(Color.FromArgb(36, 44, 62), 1f))
                    g.DrawLine(divPen, pad, S(233), ClientSize.Width - pad, S(233));

                // Section 0: Engine Selector
                g.DrawString(L10n.T("SELECIONAR MOTOR", "SELECT ENGINE"), fSec, bMut, pad, S(239));
                DrawEngineCard(
                    g, _eng1Rect,
                    L10n.T("MOTOR 1 · KLBF", "ENGINE 1 · KLBF"),
                    L10n.T("Lab 39 v2.6.0 • Estável", "Lab 39 v2.6.0 • Stable"),
                    "", UiTheme.Cyan, _engine == 1, _hoverCtrl == 7, fItem, fMicro, fMicro, sfC);
                DrawEngineCard(
                    g, _eng2Rect,
                    L10n.T("MOTOR 2 · AMD", "ENGINE 2 · AMD"),
                    "BigCheese v2.0 • FSR3",
                    "", UiTheme.Pink, _engine == 2, _hoverCtrl == 8, fItem, fMicro, fMicro, sfC);
                DrawEngineCard(
                    g, _eng3Rect,
                    L10n.T("MOTOR 3 · RODRION-VI", "ENGINE 3 · RODRION-VI"),
                    "v2.7.2 • Renderer 6 + MemStack",
                    L10n.T("NOVO", "NEW"), UiTheme.Green, _engine == 3, _hoverCtrl == 17, fItem, fMicro, fMicro, sfC);

                // Section 1: Version Selector Bar
                string verHeader = _engine == 3
                    ? L10n.T("VERSÃO DO RODRION-VI (CLIQUE PARA ESCOLHER)", "RODRION-VI VERSION (CLICK TO CHOOSE)")
                    : (_engine == 1
                        ? L10n.T("VERSÃO DO MOTOR 1 (CLIQUE PARA ESCOLHER)", "ENGINE 1 VERSION (CLICK TO CHOOSE)")
                        : L10n.T("VERSÃO DO MOTOR 2 (CLIQUE PARA ESCOLHER)", "ENGINE 2 VERSION (CLICK TO CHOOSE)"));
                g.DrawString(verHeader, fSec, bMut, pad, S(302));
                DrawVersionSelectorBar(g, builds, engAccent, fItem, fItemSub, fPill, fMicro, sfC);

                // Section 2 (Left): Graphics Presets
                g.DrawString(L10n.T("PERFIL GRÁFICO", "GRAPHICS PRESET"), fSec, bMut, pad, S(364));
                var presets = ActivePresets;
                for (int i = 0; i < _presetRects.Length; i++)
                {
                    PresetEntry pItem = presets[i];
                    Rectangle r = _presetRects[i];
                    bool sel = (i == SelectedPreset);
                    bool hov = (!_verDropdownOpen && i == _hoverPreset);

                    Color bg = sel ? UiTheme.SurfaceActive : (hov ? UiTheme.SurfaceHover : UiTheme.Surface);
                    Color bd = sel ? engAccent : (hov ? UiTheme.BorderHover : UiTheme.Border);
                    using (var path = UiTheme.RoundedRect(r, S(9)))
                    using (var bBg = new SolidBrush(bg))
                    using (var pen = new Pen(bd, sel ? 1.5f : 1f))
                    {
                        g.FillPath(bBg, path);
                        g.DrawPath(pen, path);
                    }
                    if (sel)
                    {
                        Rectangle bar = new Rectangle(r.X + S(2), r.Y + S(7), S(3), r.Height - S(14));
                        using (var gradBar = new LinearGradientBrush(bar, UiTheme.Pink, UiTheme.Cyan, 90f))
                            g.FillRectangle(gradBar, bar);
                    }

                    g.DrawString(L10n.IsEn ? pItem.TitleEn : pItem.TitlePt, fItem, bTxt, r.X + S(14), r.Y + S(4));
                    g.DrawString(L10n.IsEn ? pItem.SubEn : pItem.SubPt, fItemSub, bMut, r.X + S(14), r.Y + S(22));

                    string tag = L10n.IsEn ? pItem.TagEn : pItem.TagPt;
                    int tw = (int)g.MeasureString(tag, fPill).Width + S(14);
                    Rectangle tr = new Rectangle(r.Right - tw - S(10), r.Y + S(11), tw, S(20));
                    using (var tp = UiTheme.RoundedRect(tr, S(10)))
                    using (var tb = new SolidBrush(Color.FromArgb(30, pItem.TagColor)))
                    using (var tpen = new Pen(Color.FromArgb(95, pItem.TagColor), 1f))
                    using (var tt = new SolidBrush(pItem.TagColor))
                    {
                        g.FillPath(tb, tp);
                        g.DrawPath(tpen, tp);
                        g.DrawString(tag, fPill, tt, tr, sfC);
                    }
                }

                // Section 3 (Right): Game Path + Options Card
                g.DrawString(L10n.T("CAMINHO DO JOGO E OPÇÕES", "GAME PATH & OPTIONS"), fSec, bMut, _optCardRect.X, S(364));
                using (var cardPath = UiTheme.RoundedRect(_optCardRect, S(10)))
                using (var cb = new SolidBrush(Color.FromArgb(16, 19, 27)))
                using (var cp = new Pen(UiTheme.Border, 1f))
                {
                    g.FillPath(cb, cardPath);
                    g.DrawPath(cp, cardPath);
                }

                // Game executable selector box
                bool gameOk = !string.IsNullOrEmpty(_gameExePath) && File.Exists(_gameExePath);
                string folderName = "";
                try { folderName = Path.GetFileName(Path.GetDirectoryName(_gameExePath) ?? ""); } catch { }
                if (folderName.Length > 26) folderName = folderName.Substring(0, 24) + "..";
                using (var gPath = UiTheme.RoundedRect(_gameCardRect, S(7)))
                using (var gFill = new SolidBrush(UiTheme.Surface))
                using (var gPen = new Pen(gameOk ? Color.FromArgb(90, UiTheme.Green) : UiTheme.Amber, 1f))
                {
                    g.FillPath(gFill, gPath);
                    g.DrawPath(gPen, gPath);
                }
                string gameLbl = gameOk ? ("✓ " + folderName) : L10n.T("⚠ Selecione game_scarlett_master.exe", "⚠ Select game_scarlett_master.exe");
                using (var bGame = new SolidBrush(gameOk ? UiTheme.Text : UiTheme.Amber))
                    g.DrawString(gameLbl, fItemSub, bGame, _gameCardRect.X + S(10), _gameCardRect.Y + S(9));
                DrawMiniPill(g, _btnGamePath, L10n.T("Procurar...", "Browse..."), gameOk ? UiTheme.Cyan : UiTheme.Amber, !_verDropdownOpen && _hoverCtrl == 18, true, sfC);

                // Clean aligned toggles
                bool isM1 = (_engine == 1 || _engine == 3);
                if (isM1)
                {
                    DrawToggle(g, _chkUnified, _unifiedMemory, L10n.T("Memória Unificada (Tiled)", "Unified Memory (Tiled)"), UiTheme.Cyan, !_verDropdownOpen && _hoverCtrl == 10, true);
                    DrawToggle(g, _chkBoost, _cpuGpuBoost, L10n.T("Boost CPU↔GPU + MemStack", "CPU↔GPU Boost + MemStack"), UiTheme.Green, !_verDropdownOpen && _hoverCtrl == 11, true);
                    DrawToggle(g, _chkLite, _liteGraphics, L10n.T("Modo Gráfico Leve", "Lite Graphics Mode"), UiTheme.Amber, !_verDropdownOpen && _hoverCtrl == 12, true);
                    DrawToggle(g, _chkHud, _enableHud, L10n.T("HUD de FPS", "FPS Overlay HUD"), UiTheme.Cyan, !_verDropdownOpen && _hoverCtrl == 13, true);
                    DrawToggle(g, _chkClose, _closeOnLaunch, L10n.T("Fechar ao Jogar", "Close on Launch"), UiTheme.Slate, !_verDropdownOpen && _hoverCtrl == 15, true);
                    string rpcLbl = _discordRpc && string.IsNullOrEmpty(_discordAppId)
                        ? L10n.T("Discord RPC (sem ID)", "Discord RPC (no ID)")
                        : "Discord Rich Presence";
                    DrawToggle(g, _chkDiscord, _discordRpc, rpcLbl, UiTheme.Blurple, !_verDropdownOpen && _hoverCtrl == 14, true);
                    DrawMiniPill(g, _btnDiscordCfg, string.IsNullOrEmpty(_discordAppId) ? "Set ID" : "ID ✓", UiTheme.Blurple, !_verDropdownOpen && _hoverCtrl == 4, true, sfC);
                    DrawToggle(g, _chkFrameGen, _frameGen, L10n.T("FSR FrameGen (só 30+ FPS)", "FSR FrameGen (30+ FPS only)"), UiTheme.Pink, !_verDropdownOpen && _hoverCtrl == 16, true);
                }
                else
                {
                    DrawToggle(g, _chkUnified, _ambientAir, L10n.T("Ambient Air (Névoa 3D)", "Ambient Air (Fog/Haze)"), UiTheme.Cyan, !_verDropdownOpen && _hoverCtrl == 10, true);
                    DrawToggle(g, _chkBoost, _seriesX, L10n.T("Perfil Series X (mais RAM)", "Series X Profile (more RAM)"), UiTheme.Amber, !_verDropdownOpen && _hoverCtrl == 11, true);
                    DrawToggle(g, _chkLite, _enableHud, L10n.T("Painel F3 (FPS / VRAM)", "F3 Overlay (FPS / VRAM)"), UiTheme.Pink, !_verDropdownOpen && _hoverCtrl == 12, true);
                    DrawToggle(g, _chkHud, _closeOnLaunch, L10n.T("Fechar ao Jogar", "Close on Launch"), UiTheme.Slate, !_verDropdownOpen && _hoverCtrl == 13, true);
                    DrawToggle(g, _chkClose, _frameGen, L10n.T("FSR FrameGen 3 (só 30+ FPS)", "FSR FrameGen 3 (30+ FPS only)"), UiTheme.Pink, !_verDropdownOpen && _hoverCtrl == 16, true);
                    g.DrawString(
                        L10n.T("BigCheese: F3 (FPS) • F6 (Mouse) • F5 (Pé/Carro)", "BigCheese: F3 (FPS) • F6 (Mouse) • F5 (Foot/Drive)"),
                        fMicro, bMut, _chkDiscord.X, _chkDiscord.Y + S(4));
                }

                // Bottom Status Strip
                string footer = !string.IsNullOrEmpty(_status)
                    ? _status
                    : (gameOk ? L10n.T("Executável pronto: ", "Executable ready: ") + _gameExePath : L10n.T("Defina o executável do jogo para iniciar.", "Set the game executable to launch."));
                using (var bSt = new SolidBrush(!string.IsNullOrEmpty(_status) ? engAccent : UiTheme.Muted))
                    g.DrawString(footer, fMicro, bSt, pad, S(646));

                // Version Dropdown Popup (drawn last, on top of everything)
                if (_verDropdownOpen)
                {
                    DrawVersionDropdownPopup(g, builds, engAccent, fItem, fMicro, fPill, sfC);
                }
            }
        }

        private void DrawGlassNavPill(Graphics g, Rectangle r, string txt, bool hov, Font f, StringFormat sf)
        {
            Color bg = hov ? Color.FromArgb(190, 38, 46, 66) : Color.FromArgb(135, 16, 20, 30);
            Color bd = hov ? UiTheme.Cyan : Color.FromArgb(80, 148, 163, 184);
            using (var p = UiTheme.RoundedRect(r, S(7)))
            using (var bf = new SolidBrush(bg))
            using (var pen = new Pen(bd, 1f))
            using (var bt = new SolidBrush(hov ? UiTheme.Text : Color.FromArgb(220, 232, 244)))
            {
                g.FillPath(bf, p);
                g.DrawPath(pen, p);
                g.DrawString(txt, f, bt, r, sf);
            }
        }

        private int DrawHeaderBadge(Graphics g, int x, int y, string text, Color col, Font f, StringFormat sf)
        {
            int w = (int)g.MeasureString(text, f).Width + S(12);
            int h = S(17);
            Rectangle r = new Rectangle(x, y, w, h);
            using (var p = UiTheme.RoundedRect(r, S(8)))
            using (var bf = new SolidBrush(Color.FromArgb(26, col)))
            using (var pen = new Pen(Color.FromArgb(85, col), 1f))
            using (var bt = new SolidBrush(col))
            {
                g.FillPath(bf, p);
                g.DrawPath(pen, p);
                g.DrawString(text, f, bt, r, sf);
            }
            return x + w;
        }

        private void DrawVersionSelectorBar(Graphics g, List<BuildEntry> builds, Color accent, Font fItem, Font fSub, Font fPill, Font fMicro, StringFormat sfC)
        {
            BuildEntry cur = (SelectedBuild >= 0 && SelectedBuild < builds.Count) ? builds[SelectedBuild] : builds[0];
            bool hov = (_hoverCtrl == 9);
            Color bg = _verDropdownOpen ? UiTheme.SurfaceActive : (hov ? UiTheme.SurfaceHover : UiTheme.Surface);
            Color bd = _verDropdownOpen ? accent : (hov ? UiTheme.BorderHover : UiTheme.Border);

            using (var p = UiTheme.RoundedRect(_verBarRect, S(9)))
            using (var bf = new SolidBrush(bg))
            using (var pen = new Pen(bd, _verDropdownOpen ? 1.5f : 1.1f))
            {
                g.FillPath(bf, p);
                g.DrawPath(pen, p);
            }

            // Status dot
            using (var bDot = new SolidBrush(cur.Available ? accent : UiTheme.Red))
                g.FillEllipse(bDot, _verBarRect.X + S(13), _verBarRect.Y + S(16), S(8), S(8));

            // Selected version name + meta
            int textX = _verBarRect.X + S(29);
            using (var bt = new SolidBrush(UiTheme.Text))
                g.DrawString(cur.Name, fItem, bt, textX, _verBarRect.Y + S(4));

            if (!string.IsNullOrEmpty(cur.Badge))
            {
                int nameW = (int)g.MeasureString(cur.Name, fItem).Width;
                Color bc = (cur.Badge == "NOVO" || cur.Badge == "LIVE") ? UiTheme.Green : (cur.Badge == "LEGADO" ? UiTheme.Amber : UiTheme.Cyan);
                DrawHeaderBadge(g, textX + nameW + S(6), _verBarRect.Y + S(5), cur.Badge, bc, fMicro, sfC);
            }
            if (!string.IsNullOrEmpty(cur.Meta))
            {
                using (var bm = new SolidBrush(UiTheme.Muted))
                    g.DrawString(cur.Meta, fSub, bm, textX, _verBarRect.Y + S(21));
            }

            // Right side: version count pill + chevron
            string countTxt = builds.Count + " " + (builds.Count == 1 ? L10n.T("versão", "version") : L10n.T("versões", "versions"));
            int cw = (int)g.MeasureString(countTxt, fMicro).Width + S(14);
            Rectangle cr = new Rectangle(_verBarRect.Right - cw - S(30), _verBarRect.Y + S(11), cw, S(18));
            using (var cp = UiTheme.RoundedRect(cr, S(9)))
            using (var cbf = new SolidBrush(Color.FromArgb(24, accent)))
            using (var ct = new SolidBrush(accent))
            {
                g.FillPath(cbf, cp);
                g.DrawString(countTxt, fMicro, ct, cr, sfC);
            }

            Rectangle chevR = new Rectangle(_verBarRect.Right - S(26), _verBarRect.Y, S(20), _verBarRect.Height);
            using (var bc = new SolidBrush(_verDropdownOpen ? accent : UiTheme.Muted))
                g.DrawString(_verDropdownOpen ? "▴" : "▾", fPill, bc, chevR, sfC);
        }

        private void DrawVersionDropdownPopup(Graphics g, List<BuildEntry> builds, Color accent, Font fItem, Font fMicro, Font fPill, StringFormat sfC)
        {
            // Subtle shadow behind popup
            Rectangle shadowR = new Rectangle(_verPopupRect.X + S(2), _verPopupRect.Y + S(5), _verPopupRect.Width, _verPopupRect.Height);
            using (var sp = UiTheme.RoundedRect(shadowR, S(10)))
            using (var sb = new SolidBrush(Color.FromArgb(140, 0, 0, 0)))
                g.FillPath(sb, sp);

            // Popup surface
            using (var pp = UiTheme.RoundedRect(_verPopupRect, S(10)))
            using (var pb = new SolidBrush(Color.FromArgb(20, 24, 34)))
            using (var ppen = new Pen(accent, 1.4f))
            {
                g.FillPath(pb, pp);
                g.DrawPath(ppen, pp);
            }

            for (int i = 0; i < _verPopupItemRects.Length; i++)
            {
                int idx = _verDropdownScroll + i;
                if (idx >= builds.Count) break;
                BuildEntry b = builds[idx];
                Rectangle r = _verPopupItemRects[i];
                bool sel = (idx == SelectedBuild);
                bool hov = (i == _hoverDropdownItem);

                if (sel || hov)
                {
                    Color ibg = sel ? Color.FromArgb(34, accent) : UiTheme.SurfaceHover;
                    using (var ip = UiTheme.RoundedRect(r, S(7)))
                    using (var ib = new SolidBrush(ibg))
                        g.FillPath(ib, ip);
                }
                if (sel)
                {
                    Rectangle bar = new Rectangle(r.X + S(2), r.Y + S(6), S(3), r.Height - S(12));
                    using (var bb = new SolidBrush(accent))
                        g.FillRectangle(bb, bar);
                }

                using (var bt = new SolidBrush(sel ? accent : (b.Available ? UiTheme.Text : UiTheme.Dim)))
                    g.DrawString(b.Name, fItem, bt, r.X + S(12), r.Y + S(3));

                if (!string.IsNullOrEmpty(b.Meta))
                {
                    using (var bm = new SolidBrush(UiTheme.Muted))
                        g.DrawString(b.Meta, fMicro, bm, r.X + S(12), r.Y + S(20));
                }

                if (!string.IsNullOrEmpty(b.Badge))
                {
                    Color bc = (b.Badge == "NOVO" || b.Badge == "LIVE") ? UiTheme.Green : (b.Badge == "LEGADO" ? UiTheme.Amber : UiTheme.Cyan);
                    int bw = (int)g.MeasureString(b.Badge, fMicro).Width + S(12);
                    Rectangle br = new Rectangle(r.Right - bw - (sel ? S(28) : S(8)), r.Y + S(9), bw, S(17));
                    using (var bp = UiTheme.RoundedRect(br, S(8)))
                    using (var bbf = new SolidBrush(Color.FromArgb(26, bc)))
                    using (var bbt = new SolidBrush(bc))
                    {
                        g.FillPath(bbf, bp);
                        g.DrawString(b.Badge, fMicro, bbt, br, sfC);
                    }
                }
                if (sel)
                {
                    Rectangle ckR = new Rectangle(r.Right - S(24), r.Y, S(20), r.Height);
                    using (var bck = new SolidBrush(accent))
                        g.DrawString("✓", fPill, bck, ckR, sfC);
                }
            }

            // Scrollbar indicator if more versions than MaxDropdownVisible
            if (builds.Count > _verPopupItemRects.Length)
            {
                int trackX = _verPopupRect.Right - S(9);
                int trackY = _verPopupRect.Y + S(8);
                int trackH = _verPopupRect.Height - S(16);
                using (var tb = new SolidBrush(Color.FromArgb(40, 255, 255, 255)))
                    g.FillRectangle(tb, trackX, trackY, S(4), trackH);

                int thumbH = Math.Max(S(20), (int)(trackH * ((float)_verPopupItemRects.Length / builds.Count)));
                int maxScroll = Math.Max(1, builds.Count - _verPopupItemRects.Length);
                int thumbY = trackY + (int)((trackH - thumbH) * ((float)_verDropdownScroll / maxScroll));
                using (var th = new SolidBrush(accent))
                    g.FillRectangle(th, trackX, thumbY, S(4), thumbH);
            }
        }

        private void DrawLangButton(Graphics g, Rectangle r, bool isBrazil, bool active, bool hov, Font fPill, StringFormat sf)
        {
            Color bg = active ? UiTheme.SurfaceActive : (hov ? UiTheme.SurfaceHover : UiTheme.Surface);
            Color bd = active ? UiTheme.Cyan : (hov ? UiTheme.BorderHover : UiTheme.Border);
            using (var p = UiTheme.RoundedRect(r, S(7)))
            using (var bf = new SolidBrush(bg))
            using (var pen = new Pen(bd, active ? 1.3f : 1f))
            {
                g.FillPath(bf, p);
                g.DrawPath(pen, p);
            }
            Rectangle flagR = new Rectangle(r.X + S(6), r.Y + S(6), S(18), S(12));
            if (isBrazil) UiTheme.DrawBrazilFlag(g, flagR);
            else UiTheme.DrawUsFlag(g, flagR);

            Rectangle txtR = new Rectangle(flagR.Right + S(3), r.Y, r.Right - flagR.Right - S(5), r.Height);
            using (var bt = new SolidBrush(active ? UiTheme.Text : UiTheme.Muted))
                g.DrawString(isBrazil ? "PT" : "EN", fPill, bt, txtR, sf);
        }

        private void DrawEngineCard(Graphics g, Rectangle r, string name, string desc, string badge, Color accent, bool active, bool hov, Font fName, Font fDesc, Font fMicro, StringFormat sfC)
        {
            Color bg = active ? Color.FromArgb(30, accent) : (hov ? UiTheme.SurfaceHover : UiTheme.Surface);
            Color bd = active ? accent : (hov ? UiTheme.BorderHover : UiTheme.Border);
            using (var p = UiTheme.RoundedRect(r, S(10)))
            using (var bf = new SolidBrush(bg))
            using (var pen = new Pen(bd, active ? 1.6f : 1f))
            {
                g.FillPath(bf, p);
                g.DrawPath(pen, p);
            }
            using (var bDot = new SolidBrush(active ? accent : UiTheme.Dim))
                g.FillEllipse(bDot, r.X + S(12), r.Y + S(18), S(9), S(9));
            using (var bt = new SolidBrush(active ? accent : UiTheme.Text))
                g.DrawString(name, fName, bt, r.X + S(27), r.Y + S(7));
            using (var bm = new SolidBrush(active ? UiTheme.Text : UiTheme.Muted))
                g.DrawString(desc, fDesc, bm, r.X + S(27), r.Y + S(25));

            if (!string.IsNullOrEmpty(badge))
            {
                int bw = (int)g.MeasureString(badge, fMicro).Width + S(10);
                Rectangle br = new Rectangle(r.Right - bw - S(8), r.Y + S(7), bw, S(16));
                using (var bp = UiTheme.RoundedRect(br, S(8)))
                using (var bbf = new SolidBrush(Color.FromArgb(40, UiTheme.Green)))
                using (var bbt = new SolidBrush(UiTheme.Green))
                {
                    g.FillPath(bbf, bp);
                    g.DrawString(badge, fMicro, bbt, br, sfC);
                }
            }
        }

        private void DrawToggle(Graphics g, Rectangle r, bool on, string label, Color accent, bool hov, bool enabled)
        {
            int trackW = S(28);
            int trackH = S(15);
            Rectangle track = new Rectangle(r.X, r.Y + S(4), trackW, trackH);
            Color trackBg = !enabled ? UiTheme.SurfaceDisabled : (on ? accent : (hov ? Color.FromArgb(46, 54, 72) : Color.FromArgb(34, 40, 54)));
            using (var tp = UiTheme.RoundedRect(track, trackH / 2))
            using (var bf = new SolidBrush(trackBg))
                g.FillPath(bf, tp);

            int knobD = S(11);
            int knobX = on ? (track.Right - knobD - S(2)) : (track.X + S(2));
            int knobY = track.Y + S(2);
            using (var bk = new SolidBrush(enabled ? Color.White : UiTheme.Dim))
                g.FillEllipse(bk, knobX, knobY, knobD, knobD);

            Color tc = !enabled ? UiTheme.Dim : ((on || hov) ? UiTheme.Text : UiTheme.Muted);
            using (var f = new Font("Segoe UI", 8.3f))
            using (var b = new SolidBrush(tc))
                g.DrawString(label, f, b, track.Right + S(8), r.Y + S(3));
        }

        private void DrawMiniPill(Graphics g, Rectangle r, string txt, Color col, bool hov, bool enabled, StringFormat sf)
        {
            Color c = enabled ? col : UiTheme.Dim;
            using (var p = UiTheme.RoundedRect(r, S(6)))
            using (var bf = new SolidBrush(!enabled ? UiTheme.SurfaceDisabled : (hov ? Color.FromArgb(52, c) : Color.FromArgb(26, c))))
            using (var pen = new Pen(Color.FromArgb(!enabled ? 50 : (hov ? 190 : 105), c), 1f))
            using (var f = new Font("Segoe UI Semibold", 7.2f, FontStyle.Bold))
            using (var bt = new SolidBrush(c))
            {
                g.FillPath(bf, p);
                g.DrawPath(pen, p);
                g.DrawString(txt, f, bt, r, sf);
            }
        }

        private void DrawActionBtn(Graphics g, Rectangle r, string text, bool primary, bool hov, StringFormat sf)
        {
            if (primary)
            {
                Rectangle glow = new Rectangle(r.X - S(1), r.Y + S(2), r.Width + S(2), r.Height + S(2));
                using (var gp = UiTheme.RoundedRect(glow, S(10)))
                using (var gb = new SolidBrush(Color.FromArgb(hov ? 55 : 32, UiTheme.Pink)))
                    g.FillPath(gb, gp);
            }
            using (var path = UiTheme.RoundedRect(r, S(9)))
            {
                if (primary)
                {
                    Color c1 = hov ? Color.FromArgb(255, 86, 164) : UiTheme.Pink;
                    Color c2 = hov ? Color.FromArgb(62, 228, 250) : UiTheme.Cyan;
                    using (var grad = new LinearGradientBrush(r, c1, c2, 0f))
                        g.FillPath(grad, path);
                }
                else
                {
                    using (var bf = new SolidBrush(hov ? UiTheme.SurfaceHover : UiTheme.Surface))
                    using (var pen = new Pen(hov ? UiTheme.BorderHover : UiTheme.Border, 1f))
                    {
                        g.FillPath(bf, path);
                        g.DrawPath(pen, path);
                    }
                }
            }
            using (var f = new Font("Segoe UI Semibold", primary ? 9.2f : 8.3f, FontStyle.Bold))
            using (var bt = new SolidBrush(primary ? Color.FromArgb(10, 12, 18) : UiTheme.Text))
                g.DrawString(text, f, bt, r, sf);
        }

        private void OnMouseMoveCanvas(object sender, MouseEventArgs e)
        {
            if (_verDropdownOpen)
            {
                int oh = _hoverDropdownItem;
                _hoverDropdownItem = -1;
                for (int i = 0; i < _verPopupItemRects.Length; i++)
                    if (_verPopupItemRects[i].Contains(e.Location)) { _hoverDropdownItem = i; break; }
                bool overBar = _verBarRect.Contains(e.Location);
                Cursor = (_hoverDropdownItem >= 0 || overBar) ? Cursors.Hand : Cursors.Default;
                if (oh != _hoverDropdownItem) Invalidate();
                return;
            }

            int op = _hoverPreset, oc = _hoverCtrl;
            _hoverPreset = -1; _hoverCtrl = -1;

            for (int i = 0; i < _presetRects.Length; i++)
                if (_presetRects[i].Contains(e.Location)) { _hoverPreset = i; break; }

            if (_btnPlay.Contains(e.Location)) _hoverCtrl = 0;
            else if (_btnControls.Contains(e.Location)) _hoverCtrl = 1;
            else if (_btnShaders.Contains(e.Location)) _hoverCtrl = 2;
            else if (_btnLogs.Contains(e.Location)) _hoverCtrl = 3;
            else if (_btnDiscordCfg.Contains(e.Location) && (_engine == 1 || _engine == 3)) _hoverCtrl = 4;
            else if (_langPtRect.Contains(e.Location)) _hoverCtrl = 5;
            else if (_langEnRect.Contains(e.Location)) _hoverCtrl = 6;
            else if (_eng1Rect.Contains(e.Location)) _hoverCtrl = 7;
            else if (_eng2Rect.Contains(e.Location)) _hoverCtrl = 8;
            else if (_eng3Rect.Contains(e.Location)) _hoverCtrl = 17;
            else if (_verBarRect.Contains(e.Location)) _hoverCtrl = 9;
            else if (_chkUnified.Contains(e.Location)) _hoverCtrl = 10;
            else if (_chkBoost.Contains(e.Location)) _hoverCtrl = 11;
            else if (_chkLite.Contains(e.Location)) _hoverCtrl = 12;
            else if (_chkHud.Contains(e.Location)) _hoverCtrl = 13;
            else if (_chkClose.Contains(e.Location)) _hoverCtrl = (_engine == 1 || _engine == 3) ? 15 : 16;
            else if (_chkDiscord.Contains(e.Location) && (_engine == 1 || _engine == 3)) _hoverCtrl = 14;
            else if (_chkFrameGen.Contains(e.Location) && (_engine == 1 || _engine == 3)) _hoverCtrl = 16;
            else if (_btnGamePath.Contains(e.Location)) _hoverCtrl = 18;

            Cursor = (_hoverPreset >= 0 || _hoverCtrl >= 0) ? Cursors.Hand : Cursors.Default;
            if (op != _hoverPreset || oc != _hoverCtrl) Invalidate();
        }

        private void OnMouseWheelCanvas(object sender, MouseEventArgs e)
        {
            if (!_verDropdownOpen) return;
            var builds = ActiveBuilds;
            int maxScroll = Math.Max(0, builds.Count - MaxDropdownVisible);
            if (maxScroll == 0) return;
            _verDropdownScroll -= Math.Sign(e.Delta);
            if (_verDropdownScroll < 0) _verDropdownScroll = 0;
            if (_verDropdownScroll > maxScroll) _verDropdownScroll = maxScroll;
            Invalidate();
        }

        private void OnMouseDownCanvas(object sender, MouseEventArgs e)
        {
            if (e.Button != MouseButtons.Left) return;

            if (_verDropdownOpen)
            {
                for (int i = 0; i < _verPopupItemRects.Length; i++)
                {
                    if (_verPopupItemRects[i].Contains(e.Location))
                    {
                        int idx = _verDropdownScroll + i;
                        if (idx >= 0 && idx < ActiveBuilds.Count)
                        {
                            SelectedBuild = idx;
                            _status = L10n.T("Versão selecionada: ", "Selected version: ") + ActiveBuilds[idx].Name;
                            SaveConfig();
                        }
                        _verDropdownOpen = false;
                        _hoverDropdownItem = -1;
                        Invalidate();
                        return;
                    }
                }
                _verDropdownOpen = false;
                _hoverDropdownItem = -1;
                Invalidate();
                if (_verBarRect.Contains(e.Location)) return;
                // Fall through if clicked outside so user doesn't need two clicks
            }

            if (_verBarRect.Contains(e.Location))
            {
                _verDropdownOpen = !_verDropdownOpen;
                _hoverDropdownItem = -1;
                if (_verDropdownOpen)
                {
                    // Center scroll around currently selected build
                    int vis = Math.Min(ActiveBuilds.Count, MaxDropdownVisible);
                    _verDropdownScroll = Math.Max(0, Math.Min(SelectedBuild - vis / 2, Math.Max(0, ActiveBuilds.Count - vis)));
                    ComputeDropdownLayout();
                }
                Invalidate();
                return;
            }

            if (_langPtRect.Contains(e.Location))
            {
                L10n.IsEn = false; _status = ""; SaveConfig(); Invalidate(); return;
            }
            if (_langEnRect.Contains(e.Location))
            {
                L10n.IsEn = true; _status = ""; SaveConfig(); Invalidate(); return;
            }
            if (_eng1Rect.Contains(e.Location))
            {
                if (_engine != 1) { _engine = 1; _verDropdownOpen = false; _status = ""; ComputeLayout(); SaveConfig(); Invalidate(); }
                return;
            }
            if (_eng2Rect.Contains(e.Location))
            {
                if (_engine != 2) { _engine = 2; _verDropdownOpen = false; _status = ""; ComputeLayout(); SaveConfig(); Invalidate(); }
                return;
            }
            if (_eng3Rect.Contains(e.Location))
            {
                if (_engine != 3) { _engine = 3; _verDropdownOpen = false; _status = ""; ComputeLayout(); SaveConfig(); Invalidate(); }
                return;
            }

            for (int i = 0; i < _presetRects.Length; i++)
            {
                if (_presetRects[i].Contains(e.Location))
                {
                    SelectedPreset = i; _status = ""; SaveConfig(); Invalidate(); return;
                }
            }

            if (_engine == 1 || _engine == 3)
            {
                if (_chkUnified.Contains(e.Location)) { _unifiedMemory = !_unifiedMemory; SaveConfig(); Invalidate(); }
                else if (_chkBoost.Contains(e.Location)) { _cpuGpuBoost = !_cpuGpuBoost; SaveConfig(); Invalidate(); }
                else if (_chkLite.Contains(e.Location)) { _liteGraphics = !_liteGraphics; SaveConfig(); Invalidate(); }
                else if (_chkHud.Contains(e.Location)) { _enableHud = !_enableHud; SaveConfig(); Invalidate(); }
                else if (_chkClose.Contains(e.Location)) { _closeOnLaunch = !_closeOnLaunch; SaveConfig(); Invalidate(); }
                else if (_chkFrameGen.Contains(e.Location)) { _frameGen = !_frameGen; SaveConfig(); Invalidate(); }
                else if (_chkDiscord.Contains(e.Location))
                {
                    _discordRpc = !_discordRpc;
                    if (_discordRpc && string.IsNullOrEmpty(_discordAppId)) OpenDiscordConfig();
                    else { SaveConfig(); Invalidate(); }
                }
                else if (_btnDiscordCfg.Contains(e.Location)) { OpenDiscordConfig(); }
            }
            else
            {
                if (_chkUnified.Contains(e.Location)) { _ambientAir = !_ambientAir; SaveConfig(); Invalidate(); }
                else if (_chkBoost.Contains(e.Location)) { _seriesX = !_seriesX; SaveConfig(); Invalidate(); }
                else if (_chkLite.Contains(e.Location)) { _enableHud = !_enableHud; SaveConfig(); Invalidate(); }
                else if (_chkHud.Contains(e.Location)) { _closeOnLaunch = !_closeOnLaunch; SaveConfig(); Invalidate(); }
                else if (_chkClose.Contains(e.Location)) { _frameGen = !_frameGen; SaveConfig(); Invalidate(); }
            }

            if (_btnGamePath.Contains(e.Location)) { OpenGamePathDialog(); return; }
            if (_btnControls.Contains(e.Location)) { OpenControlsDialog(); }
            else if (_btnShaders.Contains(e.Location))
            {
                string gameDir = ResolveGameFolder();
                string batName = (_engine == 1 || _engine == 3) ? "PreCompilar-Shaders-KLBF-Lab39-AMD.bat" : "PreCompilar-Shaders-BigCheese-AMD.bat";
                string bat = !string.IsNullOrEmpty(gameDir) ? Path.Combine(gameDir, batName) : Path.Combine(GameDir, batName);
                if (!File.Exists(bat)) bat = Path.Combine(Motor3Dir, batName);
                if (File.Exists(bat))
                    Process.Start(new ProcessStartInfo { FileName = bat, WorkingDirectory = Path.GetDirectoryName(bat), UseShellExecute = true });
                else { _status = L10n.T("Script de pré-compilação não encontrado.", "Precompile script not found."); Invalidate(); }
            }
            else if (_btnLogs.Contains(e.Location))
            {
                try { Process.Start("explorer.exe", DataDir); } catch { }
            }
            else if (_btnPlay.Contains(e.Location)) { LaunchSelected(); }
        }

        private void OnMouseDoubleClickCanvas(object sender, MouseEventArgs e)
        {
            if (e.Button != MouseButtons.Left || _verDropdownOpen) return;
            for (int i = 0; i < _presetRects.Length; i++)
                if (_presetRects[i].Contains(e.Location)) { SelectedPreset = i; SaveConfig(); LaunchSelected(); return; }
        }

        private void OnKeyDownCanvas(object sender, KeyEventArgs e)
        {
            if (e.KeyCode == Keys.Escape)
            {
                if (_verDropdownOpen) { _verDropdownOpen = false; Invalidate(); return; }
                Close();
                return;
            }
            var presets = ActivePresets;
            if (e.KeyCode == Keys.Up && SelectedPreset > 0) { SelectedPreset--; SaveConfig(); Invalidate(); }
            else if (e.KeyCode == Keys.Down && SelectedPreset < presets.Count - 1) { SelectedPreset++; SaveConfig(); Invalidate(); }
            else if (e.KeyCode == Keys.Enter) LaunchSelected();
        }

        private void OpenDiscordConfig()
        {
            using (var dlg = new DiscordConfigForm(_discordAppId, _discordHideTitle))
            {
                if (dlg.ShowDialog(this) == DialogResult.OK)
                {
                    _discordAppId = dlg.AppIdValue;
                    _discordHideTitle = dlg.HideTitleValue;
                    if (!string.IsNullOrEmpty(_discordAppId)) _discordRpc = true;
                    _status = string.IsNullOrEmpty(_discordAppId)
                        ? L10n.T("Discord App ID limpo.", "Discord App ID cleared.")
                        : L10n.T("Discord RPC salvo (ID " + _discordAppId + ").", "Discord RPC saved (ID " + _discordAppId + ").");
                    SaveConfig();
                    Invalidate();
                }
            }
        }

        private void OpenControlsDialog()
        {
            using (var dlg = new ControlsForm(_mouseCamera, _mouseInvertY, _mouseSens, _mouseButtons, _keymap, _scale))
            {
                if (dlg.ShowDialog(this) == DialogResult.OK)
                {
                    _mouseCamera = dlg.MouseCamera;
                    _mouseInvertY = dlg.MouseInvertY;
                    _mouseSens = dlg.MouseSens;
                    _mouseButtons = dlg.MouseButtonsMode;
                    _status = L10n.T("Controles salvos.", "Controls saved.");
                    SaveConfig();
                    Invalidate();
                }
            }
        }

        private void OpenGamePathDialog()
        {
            using (var ofd = new OpenFileDialog())
            {
                ofd.Title = L10n.T("Selecionar executável do jogo (game_scarlett_master.exe)", "Select game executable (game_scarlett_master.exe)");
                ofd.Filter = "Xbox Executable (*.exe)|*.exe|All Files (*.*)|*.*";
                ofd.CheckFileExists = true;
                try
                {
                    string initDir = Path.GetDirectoryName(_gameExePath);
                    if (!string.IsNullOrEmpty(initDir) && Directory.Exists(initDir)) ofd.InitialDirectory = initDir;
                    else if (Directory.Exists(DownloadsDir)) ofd.InitialDirectory = DownloadsDir;
                }
                catch { }

                if (ofd.ShowDialog(this) == DialogResult.OK && File.Exists(ofd.FileName))
                {
                    _gameExePath = ofd.FileName;
                    SaveConfig();
                    ReloadGameArt();
                    try
                    {
                        string gameFolder = Path.GetDirectoryName(_gameExePath);
                        if (!string.IsNullOrEmpty(gameFolder))
                        {
                            foreach (string dir in new[] { Motor3Dir, RepoDir, BigCheeseDir })
                            {
                                string toml = Path.Combine(dir, "victory.toml");
                                if (!File.Exists(toml)) continue;
                                string[] lines = File.ReadAllLines(toml);
                                bool updated = false;
                                for (int i = 0; i < lines.Length; i++)
                                {
                                    if (lines[i].TrimStart().StartsWith("game_dir", StringComparison.OrdinalIgnoreCase))
                                    {
                                        lines[i] = "game_dir = '" + gameFolder + "'";
                                        updated = true;
                                        break;
                                    }
                                }
                                if (updated) File.WriteAllLines(toml, lines);
                            }
                        }
                    }
                    catch { }
                    _status = L10n.T("Caminho do jogo salvo!", "Game path saved!");
                    Invalidate();
                }
            }
        }

        private static bool ScriptSupportsParam(string scriptPath, string paramName)
        {
            try
            {
                if (!File.Exists(scriptPath)) return false;
                string head = File.ReadAllText(scriptPath);
                int end = head.IndexOf(')');
                if (end > 0) head = head.Substring(0, end);
                return head.IndexOf("$" + paramName, StringComparison.OrdinalIgnoreCase) >= 0;
            }
            catch { return false; }
        }

        private void LaunchSelected()
        {
            var builds = ActiveBuilds;
            var presets = ActivePresets;
            if (SelectedBuild < 0 || SelectedBuild >= builds.Count) return;
            BuildEntry build = builds[SelectedBuild];
            if (!build.Available || string.IsNullOrEmpty(build.ExePath) || !File.Exists(build.ExePath))
            {
                _status = L10n.T("Build não disponível em disco.", "Build not available on disk.");
                Invalidate();
                return;
            }

            PresetEntry preset = presets[SelectedPreset];
            SaveConfig();

            string script = !string.IsNullOrEmpty(build.ScriptPath) ? build.ScriptPath : (_engine == 3 ? Motor3Ps1 : (_engine == 1 ? Motor1Ps1 : Motor2BigCheesePs1));
            if (!File.Exists(script))
            {
                _status = L10n.T("Script não encontrado: ", "Script not found: ") + Path.GetFileName(script);
                Invalidate();
                return;
            }

            var parts = new List<string>();
            if (!string.IsNullOrEmpty(preset.Args)) parts.Add(preset.Args);
            if (_engine == 1 || _engine == 3)
            {
                parts.Add("-ExePath \"" + build.ExePath + "\"");
                if (!string.IsNullOrEmpty(_gameExePath) && File.Exists(_gameExePath) && ScriptSupportsParam(script, "GameExe"))
                    parts.Add("-GameExe \"" + _gameExePath + "\"");
                if (_frameGen && (string.IsNullOrEmpty(preset.Args) || (preset.Args.IndexOf("-SimpleUpscale", StringComparison.OrdinalIgnoreCase) < 0 && preset.Args.IndexOf("-Safe", StringComparison.OrdinalIgnoreCase) < 0)))
                    parts.Add("-FrameGen");
                if (!_enableHud) parts.Add("-NoHud");
                if (!_unifiedMemory) parts.Add("-NoUnifiedMemory");
                if (_liteGraphics) parts.Add("-LiteGraphics");
                if (_cpuGpuBoost) parts.Add("-CpuGpuBoost");
                if (_discordRpc)
                {
                    parts.Add("-DiscordRpc");
                    if (!string.IsNullOrEmpty(_discordAppId)) parts.Add("-DiscordAppId \"" + _discordAppId + "\"");
                    if (_discordHideTitle) parts.Add("-DiscordHideTitle");
                }
                if (_mouseCamera)
                {
                    parts.Add("-MouseCamera");
                    parts.Add("-MouseSens " + _mouseSens.ToString("0.00", CultureInfo.InvariantCulture));
                    if (_mouseInvertY) parts.Add("-MouseInvertY");
                }
                if (_mouseButtons != "off") parts.Add("-MouseButtons " + _mouseButtons);
                string km = SerializeCustomKeymap();
                if (!string.IsNullOrEmpty(km)) parts.Add("-Keymap \"" + km + "\"");
            }
            else if (build.IsLegacyGLeaf)
            {
                if (!_enableHud) parts.Add("-NoHud");
                if (_liteGraphics) parts.Add("-LowMemory");
            }
            else
            {
                parts.Add("-ExePath \"" + build.ExePath + "\"");
                if (!_frameGen) parts.Add("-NoFrameGen");
                if (_ambientAir && (string.IsNullOrEmpty(preset.Args) || preset.Args.IndexOf("-AmbientAir", StringComparison.OrdinalIgnoreCase) < 0))
                    parts.Add("-AmbientAir");
                if (_seriesX) parts.Add("-SeriesX");
                if (!_enableHud) parts.Add("-NoPanel");
            }

            try
            {
                Process.Start(new ProcessStartInfo
                {
                    FileName = "powershell.exe",
                    Arguments = "-NoProfile -ExecutionPolicy Bypass -File \"" + script + "\" " + string.Join(" ", parts.ToArray()),
                    WorkingDirectory = Path.GetDirectoryName(script),
                    UseShellExecute = true
                });

                if (_closeOnLaunch) Close();
                else
                {
                    string engLbl = _engine == 3 ? "Rodrion-VI" : (_engine == 1 ? L10n.T("Motor 1", "Engine 1") : L10n.T("Motor 2", "Engine 2"));
                    _status = L10n.T("Iniciado: ", "Launched: ") + engLbl + " • " + build.Name;
                    TrimMemory();
                    Invalidate();
                }
            }
            catch (Exception ex)
            {
                _status = L10n.T("Erro: ", "Error: ") + ex.Message;
                Invalidate();
            }
        }

        private static void TrimMemory()
        {
            try
            {
                GC.Collect(GC.MaxGeneration, GCCollectionMode.Forced, true);
                GC.WaitForPendingFinalizers();
                IntPtr h = Process.GetCurrentProcess().Handle;
                EmptyWorkingSet(h);
                SetProcessWorkingSetSize(h, (IntPtr)(-1), (IntPtr)(-1));
            }
            catch { }
        }

        [STAThread]
        static void Main()
        {
            try { SetProcessDPIAware(); } catch { }
            Application.EnableVisualStyles();
            Application.SetCompatibleTextRenderingDefault(false);
            Application.Run(new LauncherForm());
        }
    }
}
