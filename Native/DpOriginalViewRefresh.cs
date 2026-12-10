using System;
using System.Runtime.InteropServices;
using System.Collections.Generic;

public static class DpOriginalViewRefresh
{
    [DllImport("shell32.dll",EntryPoint="SHChangeNotify",ExactSpelling=true)]
    static extern void NotifyPath(int change,uint flags,[MarshalAs(UnmanagedType.LPWStr)]string path,IntPtr unused);
    [DllImport("shell32.dll",EntryPoint="SHChangeNotify",ExactSpelling=true)]
    static extern void NotifyId(int change,uint flags,IntPtr pidl,IntPtr unused);
    [DllImport("shell32.dll",ExactSpelling=true)]
    static extern int SHGetSpecialFolderLocation(IntPtr owner,int folder,out IntPtr pidl);
    sealed class Change {public string Path;public IntPtr Id;public int Kind=0x800;}
    public static int NotifyAttributes(string[] paths,string[] classIds){
        var changes=new List<Change>();var unique=new HashSet<string>(StringComparer.OrdinalIgnoreCase);
        try{
            foreach(string path in paths??new string[0]){
                // SHCNF_PATHW has MAX_PATH semantics. Unsupported paths keep
                // the verified full-refresh fallback instead of being truncated.
                if(string.IsNullOrEmpty(path)||path.Length>=260||!System.IO.Path.IsPathRooted(path)||!unique.Add(path))continue;
                changes.Add(new Change{Path=path});
            }
            bool namespaceChanged=false;foreach(string text in classIds??new string[0]){Guid id;if(Guid.TryParse(text,out id)){namespaceChanged=true;break;}}
            if(namespaceChanged){
                // Virtual system-icon visibility is part of the Desktop
                // namespace; notify a directory-content change, not a global
                // icon-cache reset or association change.
                IntPtr pidl=IntPtr.Zero;int hr=SHGetSpecialFolderLocation(IntPtr.Zero,0,out pidl);
                if(hr>=0 && pidl!=IntPtr.Zero)changes.Add(new Change{Id=pidl,Kind=0x1000});
                else if(pidl!=IntPtr.Zero)Marshal.FreeCoTaskMem(pidl);
            }
            for(int i=0;i<changes.Count;i++){
                var change=changes[i];uint flush=i==changes.Count-1?0x2000U:0; // FLUSHNOWAIT: never wait for other clients.
                if(change.Path!=null)NotifyPath(0x800,5U|flush,change.Path,IntPtr.Zero); // ATTRIBUTES, PATHW
                else NotifyId(change.Kind,flush,change.Id,IntPtr.Zero); // UPDATEDIR, absolute Desktop IDLIST
            }
            return changes.Count;
        }finally{foreach(var change in changes)if(change.Id!=IntPtr.Zero)Marshal.FreeCoTaskMem(change.Id);}
    }
    [ComImport, Guid("000214E3-0000-0000-C000-000000000046"),
     InterfaceType(ComInterfaceType.InterfaceIsIUnknown)]
    private interface IShellView
    {
        void Slot3(); void Slot4(); void Slot5();
        void Slot6(); void Slot7();

        [PreserveSig]
        int Refresh();
    }

    public static void Run(object view)
    {
        Marshal.ThrowExceptionForHR(((IShellView)view).Refresh());
    }
}
