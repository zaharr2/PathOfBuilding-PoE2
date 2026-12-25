param(
    [string]$Root = (Resolve-Path "$PSScriptRoot\..\..").Path,
    [int]$WatchSeconds = 20
)
# Start PoB (LiveLaunch) and only WATCH the foreground window.
# The focus guard is inside src/LiveLaunch.lua now, so this script does not touch any window.
# It starts PoB with SW_SHOWMINNOACTIVE (for the loading console) and logs who is the foreground window, about once per millisecond.
$src = @'
using System;
using System.Text;
using System.Threading;
using System.Diagnostics;
using System.Runtime.InteropServices;

public static class PobStart3
{
    [StructLayout(LayoutKind.Sequential, CharSet = CharSet.Unicode)]
    struct STARTUPINFO
    {
        public int cb; public string lpReserved; public string lpDesktop; public string lpTitle;
        public int dwX, dwY, dwXSize, dwYSize, dwXCountChars, dwYCountChars, dwFillAttribute, dwFlags;
        public short wShowWindow, cbReserved2; public IntPtr lpReserved2, hStdInput, hStdOutput, hStdError;
    }
    [StructLayout(LayoutKind.Sequential)]
    struct PROCESS_INFORMATION { public IntPtr hProcess, hThread; public int dwProcessId, dwThreadId; }
    [StructLayout(LayoutKind.Sequential)]
    struct LASTINPUTINFO { public uint cbSize; public uint dwTime; }

    [DllImport("kernel32.dll", SetLastError = true, CharSet = CharSet.Unicode)]
    static extern bool CreateProcess(string app, StringBuilder cmd, IntPtr pa, IntPtr ta, bool inherit, uint flags, IntPtr env, string cwd, ref STARTUPINFO si, out PROCESS_INFORMATION pi);
    [DllImport("kernel32.dll")] static extern bool CloseHandle(IntPtr h);
    [DllImport("kernel32.dll")] static extern uint GetTickCount();
    [DllImport("winmm.dll")] static extern uint timeBeginPeriod(uint ms);
    [DllImport("winmm.dll")] static extern uint timeEndPeriod(uint ms);
    [DllImport("user32.dll")] static extern bool GetLastInputInfo(ref LASTINPUTINFO i);
    [DllImport("user32.dll")] static extern IntPtr GetForegroundWindow();
    [DllImport("user32.dll")] static extern uint GetWindowThreadProcessId(IntPtr h, out uint pid);
    [DllImport("user32.dll")] static extern bool IsWindowVisible(IntPtr h);
    [DllImport("user32.dll")] static extern bool IsIconic(IntPtr h);
    [DllImport("user32.dll", CharSet = CharSet.Unicode)] static extern int GetClassName(IntPtr h, StringBuilder s, int n);
    delegate bool EnumProc(IntPtr h, IntPtr l);
    [DllImport("user32.dll")] static extern bool EnumWindows(EnumProc p, IntPtr l);

    static uint PidOf(IntPtr h) { uint p; GetWindowThreadProcessId(h, out p); return p; }
    static string Cls(IntPtr h) { StringBuilder s = new StringBuilder(256); GetClassName(h, s, 256); return s.ToString(); }
    static uint IdleMs() { LASTINPUTINFO i = new LASTINPUTINFO(); i.cbSize = 8; GetLastInputInfo(ref i); return GetTickCount() - i.dwTime; }

    static IntPtr FindMain(uint pid)
    {
        IntPtr found = IntPtr.Zero;
        EnumWindows(delegate(IntPtr h, IntPtr l) { if (PidOf(h) == pid && Cls(h) == "GLFW30") { found = h; return false; } return true; }, IntPtr.Zero);
        return found;
    }

    public static string Run(string exe, string script, string cwd, int watchMs)
    {
        StringBuilder log = new StringBuilder();
        IntPtr before = GetForegroundWindow();
        log.AppendLine("before start: foreground hwnd " + before + " pid " + PidOf(before) + " class " + Cls(before) + "; last user input " + IdleMs() + " ms ago");

        STARTUPINFO si = new STARTUPINFO();
        si.cb = Marshal.SizeOf(typeof(STARTUPINFO));
        si.dwFlags = 1;        // STARTF_USESHOWWINDOW
        // SW_SHOWMINNOACTIVE. Only the loading console uses this value: it is a window of another thread, it exists
        // before Lua runs, and with a normal show it opens in the middle of the screen, where a click activates it.
        // The main window does not use this value: it opens in its normal size, and LiveLaunch.lua keeps it inactive.
        si.wShowWindow = 7;
        PROCESS_INFORMATION pi;
        StringBuilder cmd = new StringBuilder("\"" + exe + "\" \"" + script + "\"");
        if (!CreateProcess(exe, cmd, IntPtr.Zero, IntPtr.Zero, false, 0, IntPtr.Zero, cwd, ref si, out pi))
            return "CreateProcess failed, error " + Marshal.GetLastWin32Error();
        CloseHandle(pi.hThread); CloseHandle(pi.hProcess);
        uint pid = (uint)pi.dwProcessId;
        log.AppendLine("started pid " + pid);

        timeBeginPeriod(1);
        Stopwatch sw = Stopwatch.StartNew();
        int samples = 0, pobSamples = 0, emptySamples = 0, changes = 0;
        long pobMs = 0, last = 0, firstWindowMs = -1;
        IntPtr prev = before;
        StringBuilder timeline = new StringBuilder();
        while (sw.ElapsedMilliseconds < watchMs)
        {
            long now = sw.ElapsedMilliseconds;
            samples++;
            IntPtr fg = GetForegroundWindow();
            bool pobFg = fg != IntPtr.Zero && PidOf(fg) == pid;
            if (pobFg) { pobSamples++; pobMs += now - last; }
            if (fg == IntPtr.Zero) emptySamples++;
            if (fg != prev)
            {
                changes++;
                if (changes <= 40) timeline.AppendLine("  " + now + " ms: foreground -> " + (fg == IntPtr.Zero ? "none" : ("hwnd " + fg + " pid " + PidOf(fg) + " class " + Cls(fg) + (pobFg ? "  <== PoB" : ""))));
                prev = fg;
            }
            if (firstWindowMs < 0 && (samples % 20) == 0 && FindMain(pid) != IntPtr.Zero) firstWindowMs = now;
            last = now;
            Thread.Sleep(1);
        }
        timeEndPeriod(1);
        IntPtr end = GetForegroundWindow();
        IntPtr main = FindMain(pid);
        log.AppendLine("watched " + watchMs + " ms, " + samples + " samples; PoB window first seen at about " + firstWindowMs + " ms");
        log.AppendLine("samples with PoB as the foreground window: " + pobSamples + " (about " + pobMs + " ms)");
        log.AppendLine("samples with no foreground window: " + emptySamples);
        log.AppendLine("foreground changes: " + changes);
        log.Append(timeline);
        log.AppendLine("end: foreground hwnd " + end + " pid " + PidOf(end) + " class " + Cls(end) + ", is PoB: " + (PidOf(end) == pid) + ", same as before start: " + (end == before) + "; last user input " + IdleMs() + " ms ago");
        if (main != IntPtr.Zero) log.AppendLine("end: PoB main window hwnd " + main + " visible " + IsWindowVisible(main) + " minimized " + IsIconic(main));
        else log.AppendLine("end: no PoB main window found");
        return log.ToString();
    }
}
'@
Add-Type -TypeDefinition $src
$exe = "$Root\runtime\Path{space}of{space}Building-PoE2.exe"
[PobStart3]::Run($exe, "$Root\src\LiveLaunch.lua", "$Root\runtime", $WatchSeconds * 1000)
