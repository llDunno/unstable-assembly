# Runs a program on a separate, invisible Windows desktop so that no window can
# ever appear on a real monitor. The GPU still renders, so screenshots work.
# Usage: run_hidden.ps1 -Exe path -Arguments "..." [-TimeoutSec 60] [-Log file]
param(
  [Parameter(Mandatory)][string]$Exe,
  [string]$Arguments = "",
  [int]$TimeoutSec = 60,
  [string]$WorkDir = (Get-Location).Path
)
Add-Type -TypeDefinition @'
using System;
using System.Text;
using System.Runtime.InteropServices;
public static class HiddenDesk {
  [StructLayout(LayoutKind.Sequential, CharSet = CharSet.Unicode)]
  public struct STARTUPINFO { public int cb; public string r; public string lpDesktop; public string title;
    public int x, y, w, h, cx, cy, fill, flags; public short show, r2; public IntPtr r3, i, o, e; }
  [StructLayout(LayoutKind.Sequential)]
  public struct PROCESS_INFORMATION { public IntPtr hProcess, hThread; public int pid, tid; }
  [DllImport("user32.dll", CharSet = CharSet.Unicode, SetLastError = true)]
  public static extern IntPtr CreateDesktopW(string n, IntPtr d, IntPtr m, int f, uint a, IntPtr s);
  [DllImport("user32.dll")] public static extern bool CloseDesktop(IntPtr h);
  [DllImport("kernel32.dll", CharSet = CharSet.Unicode, SetLastError = true)]
  public static extern bool CreateProcessW(string app, StringBuilder cmd, IntPtr a, IntPtr b, bool inh, uint fl,
    IntPtr env, string dir, ref STARTUPINFO si, out PROCESS_INFORMATION pi);
  [DllImport("kernel32.dll")] public static extern uint WaitForSingleObject(IntPtr h, uint ms);
  [DllImport("kernel32.dll")] public static extern bool GetExitCodeProcess(IntPtr h, out uint c);
  [DllImport("kernel32.dll")] public static extern bool TerminateProcess(IntPtr h, uint c);
  [DllImport("kernel32.dll")] public static extern bool CloseHandle(IntPtr h);
  public static int Run(string exe, string args, string dir, int sec) {
    IntPtr d = CreateDesktopW("UnstableAssemblyHidden", IntPtr.Zero, IntPtr.Zero, 0, 0x10000000, IntPtr.Zero);
    if (d == IntPtr.Zero) throw new System.ComponentModel.Win32Exception();
    try {
      var si = new STARTUPINFO(); si.cb = Marshal.SizeOf(typeof(STARTUPINFO)); si.lpDesktop = "WinSta0\\UnstableAssemblyHidden";
      PROCESS_INFORMATION pi;
      if (!CreateProcessW(null, new StringBuilder("\"" + exe + "\" " + args), IntPtr.Zero, IntPtr.Zero, false,
          0x08000000, IntPtr.Zero, dir, ref si, out pi)) throw new System.ComponentModel.Win32Exception();
      uint code = 124;
      if (WaitForSingleObject(pi.hProcess, (uint)sec * 1000) == 0) GetExitCodeProcess(pi.hProcess, out code);
      else { TerminateProcess(pi.hProcess, 124); Console.WriteLine("TIMEOUT: stopped pid " + pi.pid); }
      CloseHandle(pi.hThread); CloseHandle(pi.hProcess);
      return (int)code;
    } finally { CloseDesktop(d); }
  }
}
'@
$code = [HiddenDesk]::Run($Exe, $Arguments, $WorkDir, $TimeoutSec)
Write-Output "exit=$code"
exit $code
