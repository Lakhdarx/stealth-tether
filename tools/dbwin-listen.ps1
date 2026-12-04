# dbwin-listen.ps1: captures OutputDebugString messages in this session (like DebugView), for $Seconds.
# Used to read the Windhawk styler mod's logs (Wh_Log) from ShellHost.exe. Read-only, no admin.
param([int]$Seconds = 600, [string]$Out = "$PSScriptRoot\..\test-results\styler-log.txt", [string]$ProcessName = 'ShellHost')
Add-Type @'
using System; using System.Text; using System.Threading; using System.IO; using System.Runtime.InteropServices;
public static class DbWin {
  [StructLayout(LayoutKind.Sequential)] struct SA { public int n; public IntPtr sd; public bool inh; }
  [DllImport("advapi32.dll", SetLastError=true)] static extern bool InitializeSecurityDescriptor(IntPtr sd, uint rev);
  [DllImport("advapi32.dll", SetLastError=true)] static extern bool SetSecurityDescriptorDacl(IntPtr sd, bool present, IntPtr dacl, bool def);
  [DllImport("kernel32.dll", SetLastError=true, CharSet=CharSet.Unicode)] static extern IntPtr CreateEvent(ref SA sa, bool manual, bool init, string name);
  [DllImport("kernel32.dll", SetLastError=true, CharSet=CharSet.Unicode)] static extern IntPtr CreateFileMapping(IntPtr f, ref SA sa, uint prot, uint hi, uint lo, string name);
  [DllImport("kernel32.dll", SetLastError=true)] static extern IntPtr MapViewOfFile(IntPtr m, uint acc, uint hi, uint lo, UIntPtr n);
  [DllImport("kernel32.dll")] static extern bool SetEvent(IntPtr e);
  [DllImport("kernel32.dll")] static extern uint WaitForSingleObject(IntPtr h, uint ms);
  public static int Run(int seconds, string outPath, int[] pids) {
    IntPtr sd = Marshal.AllocHGlobal(64); InitializeSecurityDescriptor(sd, 1); SetSecurityDescriptorDacl(sd, true, IntPtr.Zero, false);
    SA sa = new SA(); sa.n = Marshal.SizeOf(sa); sa.sd = sd;
    IntPtr ready = CreateEvent(ref sa, false, false, "DBWIN_BUFFER_READY");
    IntPtr data = CreateEvent(ref sa, false, false, "DBWIN_DATA_READY");
    IntPtr map = CreateFileMapping(new IntPtr(-1), ref sa, 4, 0, 4096, "DBWIN_BUFFER");
    if (ready == IntPtr.Zero || data == IntPtr.Zero || map == IntPtr.Zero) throw new Exception("DBWIN setup failed " + Marshal.GetLastWin32Error());
    IntPtr view = MapViewOfFile(map, 4, 0, 0, new UIntPtr(4096));
    int count = 0; DateTime end = DateTime.Now.AddSeconds(seconds);
    using (var w = new StreamWriter(outPath, false, new UTF8Encoding(true))) {
      w.AutoFlush = true;
      SetEvent(ready);
      while (DateTime.Now < end) {
        if (WaitForSingleObject(data, 500) == 0) {
          int pid = Marshal.ReadInt32(view);
          string msg = Marshal.PtrToStringAnsi(new IntPtr(view.ToInt64() + 4));
          if (pids.Length == 0 || Array.IndexOf(pids, pid) >= 0) { w.WriteLine(DateTime.Now.ToString("HH:mm:ss.fff") + " [" + pid + "] " + (msg ?? "").TrimEnd()); count++; }
          SetEvent(ready);
        }
      }
    }
    return count; } }
'@
$pids = [int[]]@(Get-Process $ProcessName -ErrorAction SilentlyContinue | ForEach-Object { $_.Id })
"listening for $Seconds s (pids: $pids) -> $Out"
$n = [DbWin]::Run($Seconds, $Out, $pids)
"captured $n lines"
