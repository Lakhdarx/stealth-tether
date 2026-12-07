// refs: System.Windows.Forms
// TrayHotkey: the tray's keyboard shortcuts (tray only, never used by the admin copy).
//   - Silent mode "way back in", a system-wide shortcut (Ctrl+Alt+Shift+S): raises Pressed
//   - Internet lock on/off, a second shortcut the user can change (default Ctrl+Alt+Shift+L): raises LockPressed
//   - a signal from a second launch of the app (Desktop / Start menu shortcut while the tray is running): raises
//     ShowRequested. The second launch sets the named event Local\StealthTetherShowIcon and exits.
// Create it on the tray's UI thread (the shortcut's messages go to the thread that registered it).
using System;
using System.Runtime.InteropServices;
using System.Threading;
using System.Windows.Forms;

namespace StealthTether
{
    public class TrayHotkey : IMessageFilter, IDisposable
    {
        [DllImport("user32.dll", SetLastError = true)]
        static extern bool RegisterHotKey(IntPtr hWnd, int id, uint fsModifiers, uint vk);
        [DllImport("user32.dll")]
        static extern bool UnregisterHotKey(IntPtr hWnd, int id);

        const int WM_HOTKEY = 0x0312;
        const int Id = 0x5354;   // "ST"
        const int LockId = 0x534C;   // "SL"
        const uint MOD_ALT = 1, MOD_CONTROL = 2, MOD_SHIFT = 4, MOD_NOREPEAT = 0x4000;
        public const string ShowEventName = @"Local\StealthTetherShowIcon";

        public event EventHandler Pressed;
        public event EventHandler LockPressed;
        bool lockRegistered;
        public event EventHandler ShowRequested;
        public readonly bool Registered;
        public readonly int RegisterError;

        readonly EventWaitHandle showEvent;
        readonly System.Windows.Forms.Timer poll;

        public TrayHotkey()
        {
            // hWnd = null: WM_HOTKEY is posted to this thread's queue, where Application's loop hands it to PreFilterMessage
            Registered = RegisterHotKey(IntPtr.Zero, Id, MOD_CONTROL | MOD_ALT | MOD_SHIFT | MOD_NOREPEAT, (uint)Keys.S);
            if (!Registered) RegisterError = Marshal.GetLastWin32Error();   // 1409 = another app already uses it
            Application.AddMessageFilter(this);
            showEvent = new EventWaitHandle(false, EventResetMode.AutoReset, ShowEventName);
            poll = new System.Windows.Forms.Timer();
            poll.Interval = 400;
            poll.Tick += delegate {
                if (showEvent.WaitOne(0) && ShowRequested != null) ShowRequested(this, EventArgs.Empty);
            };
            poll.Start();
        }

        public bool PreFilterMessage(ref Message m)
        {
            if (m.Msg == WM_HOTKEY && m.WParam.ToInt32() == Id)
            {
                if (Pressed != null) Pressed(this, EventArgs.Empty);
                return true;
            }
            if (m.Msg == WM_HOTKEY && m.WParam.ToInt32() == LockId)
            {
                if (LockPressed != null) LockPressed(this, EventArgs.Empty);
                return true;
            }
            return false;
        }

        // The Internet lock shortcut: "Ctrl+Alt+Shift+L" style text (Ctrl, Alt, Shift, Win + one key name from Keys).
        // Returns 0 = OK, else the Win32 error (1409 = another app already uses it), -1 = text not understood.
        // Replaces the previous lock shortcut; null/empty just removes it.
        public int SetLockShortcut(string text)
        {
            if (lockRegistered) { UnregisterHotKey(IntPtr.Zero, LockId); lockRegistered = false; }
            if (string.IsNullOrEmpty(text)) return 0;
            uint mods; Keys key;
            if (!ParseShortcut(text, out mods, out key)) return -1;
            if (!RegisterHotKey(IntPtr.Zero, LockId, mods | MOD_NOREPEAT, (uint)key)) return Marshal.GetLastWin32Error();
            lockRegistered = true;
            return 0;
        }

        public static bool ParseShortcut(string text, out uint mods, out Keys key)
        {
            mods = 0; key = Keys.None;
            foreach (string raw in text.Split('+'))
            {
                string p = raw.Trim();
                if (p.Length == 0) return false;
                if (p.Equals("Ctrl", StringComparison.OrdinalIgnoreCase)) mods |= MOD_CONTROL;
                else if (p.Equals("Alt", StringComparison.OrdinalIgnoreCase)) mods |= MOD_ALT;
                else if (p.Equals("Shift", StringComparison.OrdinalIgnoreCase)) mods |= MOD_SHIFT;
                else if (p.Equals("Win", StringComparison.OrdinalIgnoreCase)) mods |= 8;   // MOD_WIN
                else
                {
                    if (key != Keys.None) return false;   // only one non-modifier key
                    try { key = (Keys)Enum.Parse(typeof(Keys), p, true); } catch { return false; }
                }
            }
            return key != Keys.None && mods != 0;
        }

        // "Ctrl+Alt+Shift+L" for a key press (as seen in a KeyDown event); null while only modifiers are held
        public static string FormatShortcut(Keys keyData)
        {
            Keys key = keyData & Keys.KeyCode;
            if (key == Keys.None || key == Keys.ControlKey || key == Keys.ShiftKey || key == Keys.Menu ||
                key == Keys.LWin || key == Keys.RWin) return null;
            string s = "";
            if ((keyData & Keys.Control) != 0) s += "Ctrl+";
            if ((keyData & Keys.Alt) != 0) s += "Alt+";
            if ((keyData & Keys.Shift) != 0) s += "Shift+";
            return s + key.ToString();
        }

        // second launch: ask the running tray to show its icon
        public static bool SignalRunningTray()
        {
            EventWaitHandle h;
            if (!EventWaitHandle.TryOpenExisting(ShowEventName, out h)) return false;
            using (h) h.Set();
            return true;
        }

        public void Dispose()
        {
            poll.Stop(); poll.Dispose();
            Application.RemoveMessageFilter(this);
            if (Registered) UnregisterHotKey(IntPtr.Zero, Id);
            if (lockRegistered) UnregisterHotKey(IntPtr.Zero, LockId);
            showEvent.Dispose();
        }
    }
}
