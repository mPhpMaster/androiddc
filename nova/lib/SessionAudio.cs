using System;
using System.Runtime.InteropServices;

public static class SessionAudio {
    [ComImport, Guid("BCDE0395-E52F-467C-8E3D-C4579291692E")]
    private class Enumerator {}
    [ComImport, Guid("A95664D2-9614-4F35-A746-DE8DB63617E6"), InterfaceType(ComInterfaceType.InterfaceIsIUnknown)]
    private interface Devices {
        void Skip();
        void GetDefault(int kind,int role,out Device device);
    }
    [ComImport, Guid("D666063F-1587-4E43-81F1-B948E807363F"), InterfaceType(ComInterfaceType.InterfaceIsIUnknown)]
    private interface Device {
        void Activate(ref Guid id,int context,IntPtr parameters,[MarshalAs(UnmanagedType.IUnknown)] out object result);
    }
    [ComImport, Guid("77AA99A0-1BD6-484F-8BC7-2C654C9A9B6F"), InterfaceType(ComInterfaceType.InterfaceIsIUnknown)]
    private interface Manager {
        void Skip1(); void Skip2();
        void GetSessions(out Sessions result);
    }
    [ComImport, Guid("E2F5BB11-0570-40CA-ACDD-3AA01277DEE8"), InterfaceType(ComInterfaceType.InterfaceIsIUnknown)]
    private interface Sessions {
        void Count(out int count);
        void Get(int index,[MarshalAs(UnmanagedType.IUnknown)] out object session);
    }
    [ComImport, Guid("BFB7FF88-7239-4FC9-8FA2-07C950BE9C6D"), InterfaceType(ComInterfaceType.InterfaceIsIUnknown)]
    private interface Control {
        void Skip1(); void Skip2(); void Skip3(); void Skip4(); void Skip5();
        void Skip6(); void Skip7(); void Skip8(); void Skip9(); void Skip10(); void Skip11();
        void ProcessId(out uint id);
    }
    [ComImport, Guid("87CE5498-68D6-44E5-9215-6DA47EF883D8"), InterfaceType(ComInterfaceType.InterfaceIsIUnknown)]
    private interface Volume {
        void SetVolume(float value,ref Guid context);
        void GetVolume(out float value);
        void Mute([MarshalAs(UnmanagedType.Bool)] bool value,ref Guid context);
        void IsMuted([MarshalAs(UnmanagedType.Bool)] out bool muted);
    }
    public static int Toggle(uint pid) {
        if (pid==0) throw new ArgumentException("No process");
        Device dev;
        ((Devices)new Enumerator()).GetDefault(0,1,out dev);
        Guid id=typeof(Manager).GUID;
        object raw;
        dev.Activate(ref id,23,IntPtr.Zero,out raw);
        Sessions sessions;
        ((Manager)raw).GetSessions(out sessions);
        int count;
        sessions.Count(out count);
        int state=-1;
        for(int i=0;i<count;i++) {
            object obj;
            sessions.Get(i,out obj);
            uint owner;
            ((Control)obj).ProcessId(out owner);
            if (owner!=pid) continue;
            Volume volume=(Volume)obj;
            bool muted;
            volume.IsMuted(out muted);
            if(state<0) state=muted?0:1;
            Guid context=Guid.Empty;
            volume.Mute(state==1,ref context);
        }
        return state;
    }
}
