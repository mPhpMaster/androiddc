using System;
using System.Runtime.InteropServices;

public static class NovaWindow
{
    [StructLayout(LayoutKind.Sequential)]
    private struct Rect { public int Left, Top, Right, Bottom; }
    [DllImport("user32.dll")] private static extern bool GetWindowRect(IntPtr window, out Rect rect);
    [DllImport("user32.dll")] private static extern int GetWindowLong(IntPtr window, int index);
    [DllImport("user32.dll")] private static extern int SetWindowLong(IntPtr window, int index, int value);
    [DllImport("user32.dll")] public static extern bool PrintWindow(IntPtr window, IntPtr target, int flags);
    private static readonly System.Collections.Generic.Dictionary<IntPtr,int[]> saved =
        new System.Collections.Generic.Dictionary<IntPtr,int[]>();

    [DllImport("user32.dll")] public static extern bool IsIconic(IntPtr window);
    [DllImport("user32.dll")] public static extern bool IsZoomed(IntPtr window);
    public static int[] Bounds(IntPtr window) {
        Rect r;
        if (!GetWindowRect(window, out r)) throw new InvalidOperationException("Window unavailable");
        return new int[] { r.Left, r.Top, r.Right-r.Left, r.Bottom-r.Top, GetWindowLong(window,-16), GetWindowLong(window,-20) };
    }
    public static void Mini(IntPtr window, int x, int y) {
        if (!saved.ContainsKey(window)) saved[window] = Bounds(window);
        int[] b = saved[window];
        SetWindowLong(window,-16,b[4] & ~0x00C40000);
        double scale = Math.Min(350.0/Math.Max(1,b[2]),350.0/Math.Max(1,b[3]));
        SetWindowPos(window,new IntPtr(-1),x,y,(int)(scale*b[2]),(int)(scale*b[3]),48);
    }
    public static void Restore(IntPtr window) {
        int[] b;
        if (!saved.TryGetValue(window,out b)) return;
        SetWindowLong(window,-16,b[4]);
        SetWindowPos(window,new IntPtr((b[5]&8)==8 ? -1 : -2),b[0],b[1],b[2],b[3],48);
        saved.Remove(window);
    }
    public static void Forget(IntPtr window) { saved.Remove(window); }

    [DllImport("user32.dll")]
    public static extern bool ShowWindow(IntPtr window, int command);

    [DllImport("user32.dll")]
    public static extern bool SetForegroundWindow(IntPtr window);

    [DllImport("user32.dll", SetLastError = true)]
    public static extern bool SetWindowPos(IntPtr window, IntPtr after,
        int x, int y, int width, int height, uint flags);
}
