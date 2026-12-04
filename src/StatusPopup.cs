// refs: System.Windows.Forms, System.Drawing
// StatusPopup: small dark box above the clock that says what Stealth Tether is doing right now.
// Used instead of Windows notifications: those stay in the notification history (a giveaway); this leaves nothing.
// Never takes focus, no taskbar button, no Alt+Tab entry. Click it to hide it.
using System;
using System.Drawing;
using System.Runtime.InteropServices;
using System.Windows.Forms;

namespace StealthTether
{
    public class StatusPopup : Form
    {
        [DllImport("dwmapi.dll")]
        static extern int DwmSetWindowAttribute(IntPtr hwnd, int attr, ref int value, int size);

        readonly Label title;
        readonly Label text;
        readonly ProgressBar bar;
        readonly Timer hideTimer;

        public StatusPopup()
        {
            FormBorderStyle = FormBorderStyle.None;
            ShowInTaskbar = false;
            TopMost = true;
            StartPosition = FormStartPosition.Manual;
            BackColor = Color.FromArgb(32, 32, 32);
            ForeColor = Color.White;
            Size = new Size(340, 100);
            Font = new Font("Segoe UI", 9.5f);

            title = new Label();
            title.Text = "Stealth Tether";
            title.Font = new Font("Segoe UI Semibold", 10f);
            title.ForeColor = Color.White;
            title.SetBounds(16, 12, 308, 22);

            text = new Label();
            text.ForeColor = Color.FromArgb(220, 220, 220);
            text.SetBounds(16, 36, 308, 40);

            bar = new ProgressBar();
            bar.Style = ProgressBarStyle.Marquee;
            bar.MarqueeAnimationSpeed = 25;
            bar.SetBounds(16, 82, 308, 6);

            Controls.Add(title);
            Controls.Add(text);
            Controls.Add(bar);

            hideTimer = new Timer();
            hideTimer.Tick += delegate { hideTimer.Stop(); Hide(); };
            EventHandler hide = delegate { hideTimer.Stop(); Hide(); };
            Click += hide; title.Click += hide; text.Click += hide;
        }

        protected override bool ShowWithoutActivation { get { return true; } }

        protected override CreateParams CreateParams
        {
            get
            {
                CreateParams cp = base.CreateParams;
                cp.ExStyle |= 0x08000000 | 0x00000080 | 0x00000008; // NOACTIVATE | TOOLWINDOW | TOPMOST
                return cp;
            }
        }

        protected override void OnHandleCreated(EventArgs e)
        {
            base.OnHandleCreated(e);
            try { int round = 2; DwmSetWindowAttribute(Handle, 33, ref round, 4); } catch { } // Windows 11 rounded corners
        }

        // working = show the moving bar; autoHideMs > 0 = hide after that long
        public void ShowStatus(string message, bool working, int autoHideMs, bool error)
        {
            text.Text = message;
            text.ForeColor = error ? Color.FromArgb(255, 150, 140) : Color.FromArgb(220, 220, 220);
            bar.Visible = working;
            // grow/shrink to fit the text: a long message (e.g. "Can't reach <phone>...") used to be cut after 2 lines
            int w = text.Width;
            int h1 = text.GetPreferredSize(new Size(w, 0)).Height;
            int h2 = TextRenderer.MeasureText(message ?? "", text.Font, new Size(w, 0), TextFormatFlags.WordBreak).Height;
            int th = Math.Max(20, Math.Max(h1, h2) + 2);
            text.Height = th;
            bar.Top = text.Bottom + 6;
            Height = Math.Max(100, (working ? bar.Bottom : text.Bottom) + 14);
            hideTimer.Stop();
            Rectangle wa = Screen.PrimaryScreen.WorkingArea;
            Location = new Point(wa.Right - Width - 12, wa.Bottom - Height - 12);
            if (!Visible) Show();
            Refresh();
            if (autoHideMs > 0) { hideTimer.Interval = autoHideMs; hideTimer.Start(); }
        }
    }
}
