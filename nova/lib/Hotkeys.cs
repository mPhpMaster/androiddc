using System;
using System.Runtime.InteropServices;
using System.Windows.Interop;

public sealed class NovaHotkeys : IDisposable {
    [DllImport("user32.dll",SetLastError=true)] private static extern bool RegisterHotKey(IntPtr hwnd,int id,uint modifiers,uint key);
    [DllImport("user32.dll")] private static extern bool UnregisterHotKey(IntPtr hwnd,int id);
    private readonly HwndSource source;
    private readonly HwndSourceHook hook;
    private readonly Action<int> action;
    private int registered;
    private readonly int baseId;
    [DllImport("user32.dll")] public static extern IntPtr GetForegroundWindow();
    public NovaHotkeys(IntPtr handle,Action<int> callback) : this(handle,callback,0xAD00,new int[]{0x4B,0x4D,0x53},0x4003) {}
    public NovaHotkeys(IntPtr handle,Action<int> callback,int id,int[] bindings,uint modifiers) {
        baseId = id;
        source=HwndSource.FromHwnd(handle);
        action=callback;
        hook=OnMessage;
        source.AddHook(hook);

        for (int i=0;i<bindings.Length;i++) {
            if (!RegisterHotKey(handle,baseId+i,modifiers,(uint)bindings[i])) {
                Dispose();
                throw new InvalidOperationException("Global shortcut already in use");
            }
            registered++;
        }
    }
    private IntPtr OnMessage(IntPtr hwnd,int message,IntPtr wParam,IntPtr lParam,ref bool handled) {
        long key=wParam.ToInt64()-baseId;
        if (message==0x312 && key>=0 && key<registered) {
            handled=true;
            source.Dispatcher.BeginInvoke(action,(int)key);
        }
        return IntPtr.Zero;
    }
    public void Dispose() {
        for (int i=0;i<registered;i++) UnregisterHotKey(source.Handle,baseId+i);
        registered=0;
        if (!source.IsDisposed) source.RemoveHook(hook);
    }
}
