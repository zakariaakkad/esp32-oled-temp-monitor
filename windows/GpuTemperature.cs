using System;
using System.Runtime.InteropServices;

// Windows WDDM adapter temperature, reported in tenths of a degree Celsius.
public static class LaptopGpuTemperature {
    [StructLayout(LayoutKind.Sequential)] private struct Luid { public uint Low; public int High; }
    [StructLayout(LayoutKind.Sequential)] private struct Adapter { public uint Handle; public Luid Id; public uint Sources; public int Preferred; }
    [StructLayout(LayoutKind.Sequential)] private struct Enumeration { public uint Count; public IntPtr Adapters; }
    [StructLayout(LayoutKind.Sequential)] private struct Query { public uint Handle; public uint Type; public IntPtr Data; public uint Size; }
    [StructLayout(LayoutKind.Sequential)] private struct Perf {
        public uint Physical;
        public ulong MemoryFrequency, MaxMemoryFrequency, MaxMemoryFrequencyOC, MemoryBandwidth, PcieBandwidth;
        public uint FanRpm, Power, Temperature;
        public byte PowerStateOverride;
    }
    [DllImport("gdi32.dll")] private static extern int D3DKMTEnumAdapters2(ref Enumeration value);
    [DllImport("gdi32.dll")] private static extern int D3DKMTQueryAdapterInfo(ref Query value);
    [DllImport("gdi32.dll")] private static extern int D3DKMTCloseAdapter(ref uint handle);
    public static double? Read() {
        int size=Marshal.SizeOf(typeof(Adapter));
        IntPtr buffer=Marshal.AllocHGlobal(size*16);
        Enumeration enumeration=new Enumeration { Count=16, Adapters=buffer };
        try {
            if(D3DKMTEnumAdapters2(ref enumeration)!=0) return null;
            double? result=null;
            for(int i=0;i<Math.Min(enumeration.Count,16);i++) {
                Adapter adapter=(Adapter)Marshal.PtrToStructure(IntPtr.Add(buffer,i*size),typeof(Adapter));
                IntPtr data=Marshal.AllocHGlobal(Marshal.SizeOf(typeof(Perf)));
                try {
                    Marshal.StructureToPtr(new Perf(),data,false);
                    Query query=new Query { Handle=adapter.Handle,Type=62,Data=data,Size=(uint)Marshal.SizeOf(typeof(Perf)) };
                    if(D3DKMTQueryAdapterInfo(ref query)==0) {
                        Perf perf=(Perf)Marshal.PtrToStructure(data,typeof(Perf));
                        double t=perf.Temperature/10.0;
                        if(t>0 && t<=125 && (!result.HasValue || t>result.Value)) result=t;
                    }
                } finally { Marshal.FreeHGlobal(data); D3DKMTCloseAdapter(ref adapter.Handle); }
            }
            return result;
        } finally { Marshal.FreeHGlobal(buffer); }
    }
}
