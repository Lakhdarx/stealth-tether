// refs: System.Windows.Forms
// TrayHotkey: the Silent mode "way back in" (tray only, never used by the admin copy).
//   - a system-wide keyboard shortcut (Ctrl+Alt+Shift+S): raises Pressed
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
        const uint MOD_ALT = 1, MOD_CONTROL = 2, MOD_SHIFT = 4, MOD_NOREPEAT = 0x4000;
        public const string ShowEventName = @"Local\StealthTetherShowIcon";

        public event EventHandler Pressed;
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
            return false;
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
            showEvent.Dispose();
        }
    }
}
