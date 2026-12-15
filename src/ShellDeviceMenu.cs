// ShellDeviceMenu: reads and invokes the right-click menu of a device in the
// classic "Devices and Printers" shell folder. Used to trigger
// "Connect using > Access point" on the phone (Bluetooth PAN) without Settings.
// C# 5 compatible (compiled with the .NET Framework 4.x csc that ships with Windows).
using System;
using System.Collections.Generic;
using System.Runtime.InteropServices;
using System.Text;

namespace StealthTether
{
    public class MenuEntry
    {
        public string Path;   // e.g. "Connect using > Access point"
        public uint Id;       // command id (offset from idCmdFirst)
        public bool IsSubmenu;
        public bool Disabled;
    }

    public static class ShellDeviceMenu
    {
        public const string DevicesFolder = "shell:::{A8A91A66-3A7D-4424-8D24-04E180695C7A}";
        const uint IdFirst = 1, IdLast = 0x7FFF;

        // ---------- public API ----------
        public static List<string> ListDevices()
        {
            var names = new List<string>();
            foreach (var it in EnumItems()) { names.Add(DisplayName(it)); Marshal.ReleaseComObject(it); }
            return names;
        }

        public static List<MenuEntry> GetMenu(string deviceName)
        {
            var result = new List<MenuEntry>();
            WithMenu(deviceName, delegate(IContextMenu cm, IntPtr hMenu) {
                Walk(cm, hMenu, "", result);
                return true;
            });
            return result;
        }

        // Invokes the first menu item whose path ends with the given text (case-insensitive,
        // '&' accelerators ignored). Returns the path invoked, or null if not found.
        public static string Invoke(string deviceName, string itemText)
        {
            string invoked = null;
            WithMenu(deviceName, delegate(IContextMenu cm, IntPtr hMenu) {
                var entries = new List<MenuEntry>();
                Walk(cm, hMenu, "", entries);
                string want = Clean(itemText).ToLowerInvariant();
                foreach (var e in entries)
                {
                    if (e.IsSubmenu || e.Disabled) continue;
                    string p = e.Path.ToLowerInvariant();
                    if (p == want || p.EndsWith("> " + want) || p.EndsWith(want))
                    {
                        var ci = new CMINVOKECOMMANDINFO();
                        ci.cbSize = Marshal.SizeOf(typeof(CMINVOKECOMMANDINFO));
                        ci.lpVerb = new IntPtr((int)(e.Id - IdFirst));
                        ci.nShow = 1;
                        // The command can show a modal Windows error box (seen 2026-12-15 with the phone's tethering
                        // off: "Bluetooth Personal Area Network - An unexpected error occurred. [OK]"), and then
                        // doesn't return until someone clicks OK (7 minutes in that test). Close such a box.
                        LastDialogText = null;
                        uint uiThread = GetCurrentThreadId();
                        s_watching = true;
                        using (var watch = new System.Threading.Timer(delegate { if (s_watching) CloseDialogsOf(uiThread); }, null, 500, 500))
                        {
                            try { cm.InvokeCommand(ref ci); }
                            finally { s_watching = false; }   // a late timer tick must not close our own boxes
                        }
                        invoked = e.Path;
                        return true;
                    }
                }
                return true;
            });
            return invoked;
        }

        // Text of the Windows error box that was closed during the last Invoke, or null if there was none.
        public static volatile string LastDialogText;
        static volatile bool s_watching;

        // ---------- internals ----------
        delegate bool MenuAction(IContextMenu cm, IntPtr hMenu);
        delegate bool EnumWindowsProc(IntPtr hwnd, IntPtr lParam);

        // Runs on a timer thread while InvokeCommand runs on the UI thread: closes any visible dialog box (class
        // #32770) owned by the UI thread. Nothing else of ours is a #32770 there during the command.
        static void CloseDialogsOf(uint uiThread)
        {
            try
            {
                EnumThreadWindows(uiThread, delegate(IntPtr h, IntPtr l) {
                    var cls = new StringBuilder(64);
                    GetClassName(h, cls, cls.Capacity);
                    if (cls.ToString() != "#32770" || !IsWindowVisible(h)) return true;
                    var text = new StringBuilder(GetWindowText(h));
                    EnumChildWindows(h, delegate(IntPtr c, IntPtr l2) {
                        var cc = new StringBuilder(64);
                        GetClassName(c, cc, cc.Capacity);
                        string t = GetWindowText(c);
                        if (cc.ToString() == "Static" && t.Length > 0) text.Append(": ").Append(t);
                        return true;
                    }, IntPtr.Zero);
                    if (LastDialogText == null) LastDialogText = text.ToString();
                    PostMessage(h, 0x0111 /*WM_COMMAND*/, new IntPtr(1) /*IDOK*/, IntPtr.Zero);
                    PostMessage(h, 0x0010 /*WM_CLOSE*/, IntPtr.Zero, IntPtr.Zero);
                    return true;
                }, IntPtr.Zero);
            }
            catch { }
        }

        static string GetWindowText(IntPtr h)
        {
            int n = GetWindowTextLength(h);
            if (n <= 0) return "";
            var sb = new StringBuilder(n + 1);
            GetWindowText(h, sb, sb.Capacity);
            return sb.ToString();
        }

        static void WithMenu(string deviceName, MenuAction action)
        {
            IShellItem item = FindItem(deviceName);
            if (item == null) throw new Exception("Device not found in Devices and Printers: " + deviceName);
            object o;
            Guid bhid = BHID_SFUIObject, iid = typeof(IContextMenu).GUID;
            item.BindToHandler(IntPtr.Zero, ref bhid, ref iid, out o);
            var cm = (IContextMenu)o;
            IntPtr hMenu = CreatePopupMenu();
            try
            {
                cm.QueryContextMenu(hMenu, 0, IdFirst, IdLast, 0 /*CMF_NORMAL*/);
                action(cm, hMenu);
            }
            finally
            {
                DestroyMenu(hMenu);
                Marshal.ReleaseComObject(cm);
                Marshal.ReleaseComObject(item);
            }
        }

        static void Walk(IContextMenu cm, IntPtr hMenu, string prefix, List<MenuEntry> outList)
        {
            int n = GetMenuItemCount(hMenu);
            for (int i = 0; i < n; i++)
            {
                var mii = new MENUITEMINFO();
                mii.cbSize = (uint)Marshal.SizeOf(typeof(MENUITEMINFO));
                mii.fMask = 0x2 | 0x4 | 0x40 | 0x100 | 0x1; // ID|SUBMENU|STRING|FTYPE|STATE
                mii.dwTypeData = IntPtr.Zero;
                if (!GetMenuItemInfo(hMenu, (uint)i, true, ref mii)) continue;
                if ((mii.fType & 0x800) != 0) continue; // separator
                string text = "";
                if (mii.cch > 0)
                {
                    mii.cch++;
                    IntPtr buf = Marshal.AllocHGlobal((int)mii.cch * 2);
                    try
                    {
                        mii.dwTypeData = buf;
                        GetMenuItemInfo(hMenu, (uint)i, true, ref mii);
                        text = Marshal.PtrToStringUni(buf);
                    }
                    finally { Marshal.FreeHGlobal(buf); }
                }
                string path = prefix + Clean(text);
                bool isSub = mii.hSubMenu != IntPtr.Zero;
                outList.Add(new MenuEntry { Path = path, Id = mii.wID, IsSubmenu = isSub, Disabled = (mii.fState & 0x3) != 0 });
                if (isSub)
                {
                    // Lazily-filled submenus need WM_INITMENUPOPUP
                    var cm2 = cm as IContextMenu2;
                    if (cm2 != null) { try { cm2.HandleMenuMsg(0x0117, mii.hSubMenu, new IntPtr(i)); } catch { } }
                    Walk(cm, mii.hSubMenu, path + " > ", outList);
                }
            }
        }

        static string Clean(string s)
        {
            if (s == null) return "";
            int tab = s.IndexOf('\t');
            if (tab >= 0) s = s.Substring(0, tab);
            return s.Replace("&&", "\u0001").Replace("&", "").Replace("\u0001", "&").Trim();
        }

        static IShellItem FindItem(string deviceName)
        {
            IShellItem found = null;
            foreach (var it in EnumItems())
            {
                if (found == null && string.Equals(DisplayName(it), deviceName, StringComparison.OrdinalIgnoreCase)) found = it;
                else Marshal.ReleaseComObject(it);
            }
            return found;
        }

        static IEnumerable<IShellItem> EnumItems()
        {
            Guid iidItem = typeof(IShellItem).GUID;
            IShellItem folder;
            SHCreateItemFromParsingName(DevicesFolder, IntPtr.Zero, ref iidItem, out folder);
            object o;
            Guid bhid = BHID_EnumItems, iidEnum = typeof(IEnumShellItems).GUID;
            folder.BindToHandler(IntPtr.Zero, ref bhid, ref iidEnum, out o);
            var en = (IEnumShellItems)o;
            var list = new List<IShellItem>();
            while (true)
            {
                IShellItem[] arr = new IShellItem[1];
                uint fetched;
                int hr = en.Next(1, arr, out fetched);
                if (hr != 0 || fetched == 0) break;
                list.Add(arr[0]);
            }
            Marshal.ReleaseComObject(en);
            Marshal.ReleaseComObject(folder);
            return list;
        }

        static string DisplayName(IShellItem it)
        {
            IntPtr p;
            it.GetDisplayName(0 /*SIGDN_NORMALDISPLAY*/, out p);
            string s = Marshal.PtrToStringUni(p);
            Marshal.FreeCoTaskMem(p);
            return s;
        }

        // ---------- interop ----------
        static Guid BHID_EnumItems = new Guid("94f60519-2850-4924-aa5a-d15e84868039");
        static Guid BHID_SFUIObject = new Guid("3981e225-f559-11d3-8e3a-00c04f6837d5");

        [DllImport("shell32.dll", CharSet = CharSet.Unicode, PreserveSig = false)]
        static extern void SHCreateItemFromParsingName(string path, IntPtr pbc, ref Guid riid, out IShellItem item);
        [DllImport("kernel32.dll")] static extern uint GetCurrentThreadId();
        [DllImport("user32.dll")] static extern bool EnumThreadWindows(uint threadId, EnumWindowsProc cb, IntPtr lParam);
        [DllImport("user32.dll")] static extern bool EnumChildWindows(IntPtr parent, EnumWindowsProc cb, IntPtr lParam);
        [DllImport("user32.dll", CharSet = CharSet.Unicode)] static extern int GetClassName(IntPtr h, StringBuilder sb, int max);
        [DllImport("user32.dll", CharSet = CharSet.Unicode)] static extern int GetWindowText(IntPtr h, StringBuilder sb, int max);
        [DllImport("user32.dll", CharSet = CharSet.Unicode)] static extern int GetWindowTextLength(IntPtr h);
        [DllImport("user32.dll")] static extern bool IsWindowVisible(IntPtr h);
        [DllImport("user32.dll")] static extern bool PostMessage(IntPtr h, uint msg, IntPtr w, IntPtr l);
        [DllImport("user32.dll")] static extern IntPtr CreatePopupMenu();
        [DllImport("user32.dll")] static extern bool DestroyMenu(IntPtr h);
        [DllImport("user32.dll")] static extern int GetMenuItemCount(IntPtr h);
        [DllImport("user32.dll", CharSet = CharSet.Unicode)]
        static extern bool GetMenuItemInfo(IntPtr h, uint item, bool byPos, ref MENUITEMINFO mii);

        [StructLayout(LayoutKind.Sequential, CharSet = CharSet.Unicode)]
        struct MENUITEMINFO
        {
            public uint cbSize, fMask, fType, fState, wID;
            public IntPtr hSubMenu, hbmpChecked, hbmpUnchecked, dwItemData, dwTypeData;
            public uint cch;
            public IntPtr hbmpItem;
        }

        [StructLayout(LayoutKind.Sequential)]
        struct CMINVOKECOMMANDINFO
        {
            public int cbSize, fMask;
            public IntPtr hwnd, lpVerb, lpParameters, lpDirectory;
            public int nShow, dwHotKey;
            public IntPtr hIcon;
        }

        [ComImport, Guid("43826d1e-e718-42ee-bc55-a1e261c37bfe"), InterfaceType(ComInterfaceType.InterfaceIsIUnknown)]
        interface IShellItem
        {
            void BindToHandler(IntPtr pbc, ref Guid bhid, ref Guid riid, [MarshalAs(UnmanagedType.Interface)] out object ppv);
            void GetParent(out IShellItem ppsi);
            void GetDisplayName(uint sigdn, out IntPtr name);
            void GetAttributes(uint mask, out uint attribs);
            void Compare(IShellItem psi, uint hint, out int order);
        }

        [ComImport, Guid("70629033-e363-4a28-a567-0db78006e6d7"), InterfaceType(ComInterfaceType.InterfaceIsIUnknown)]
        interface IEnumShellItems
        {
            [PreserveSig] int Next(uint celt, [Out, MarshalAs(UnmanagedType.LPArray, SizeParamIndex = 0)] IShellItem[] items, out uint fetched);
            void Skip(uint celt);
            void Reset();
            void Clone(out IEnumShellItems e);
        }

        [ComImport, Guid("000214e4-0000-0000-c000-000000000046"), InterfaceType(ComInterfaceType.InterfaceIsIUnknown)]
        interface IContextMenu
        {
            [PreserveSig] int QueryContextMenu(IntPtr hmenu, uint indexMenu, uint idCmdFirst, uint idCmdLast, uint flags);
            void InvokeCommand(ref CMINVOKECOMMANDINFO ci);
            void GetCommandString(UIntPtr idCmd, uint type, IntPtr reserved, StringBuilder name, uint cch);
        }

        [ComImport, Guid("000214f4-0000-0000-c000-000000000046"), InterfaceType(ComInterfaceType.InterfaceIsIUnknown)]
        interface IContextMenu2
        {
            [PreserveSig] int QueryContextMenu(IntPtr hmenu, uint indexMenu, uint idCmdFirst, uint idCmdLast, uint flags);
            void InvokeCommand(ref CMINVOKECOMMANDINFO ci);
            void GetCommandString(UIntPtr idCmd, uint type, IntPtr reserved, StringBuilder name, uint cch);
            void HandleMenuMsg(uint msg, IntPtr wParam, IntPtr lParam);
        }
    }
}
