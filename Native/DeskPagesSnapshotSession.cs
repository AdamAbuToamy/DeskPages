using System;
using System.Collections.Generic;
using System.Diagnostics;
using System.IO;
using System.Runtime.InteropServices;
using System.Text;
using System.Threading;

// RAM hot images plus user-bound encrypted local snapshots; no timed expiry.
public sealed class DeskPagesSnapshotSession:IDisposable {
    public static readonly string Folder=Path.Combine(Environment.GetFolderPath(Environment.SpecialFolder.LocalApplicationData),"DeskPages","HiddenPages");
    static string ModePath {get{return Path.Combine(Folder,"capture-settings.txt");}}
    public bool Enabled {get;private set;}
    readonly List<FileSystemWatcher> watchers=new List<FileSystemWatcher>();
    long dirtyAt,nextReport,nextHook,retryAt;int pending=1,observerFailed,observerUnhealthy,scopeDirty=1;bool disposed;
    string sceneContext="",scope="";bool storeReady;
    ulong sceneSignals;long nextPrime;
    int forcePixels;bool forceWarm;
    public bool RefreshPixels {get{return forceWarm;}}
    readonly Dictionary<int,string> readyKeys=new Dictionary<int,string>();
    readonly DeskPagesSnapshotCatalog catalog;string warmingKey;int[] pages=new int[0];int catalogReady;
    public void SetPages(int[] value){pages=(int[])value.Clone();catalog.SetPages(value);}
    public void TrackItems(string[] rows){catalog.SetRows(rows);}
    public string PageStamp(int page){return catalog.Digest(page);}
    void InvalidatePages(int[] values){if(disposed)return;foreach(int page in values)DeskPagesAnimation.InvalidateSnapshotPage(page);if(Array.IndexOf(values,Volatile.Read(ref currentPage))>=0)RequestCheck();}
    void FileChanged(string path){catalog.FileChanged(path,Volatile.Read(ref currentPage));}
    public void ScheduleWarm(string key){if(string.IsNullOrEmpty(key)){RequestCheck(forceWarm);return;}if(DeskPagesAnimation.ScheduleWarmSnapshot(key)){warmingKey=key;DeskPagesStartupGate.Log("snapshot background capture queued; page="+key.Split(':')[0]+"; pixelHint="+forceWarm);}else{retryAt=Now+100;RequestCheck(forceWarm);}}
    public void SceneContext(string value){value=value??"";if(sceneContext!=value){sceneContext=value;Invalidate();}}
    public bool EnsureScene(){
        if(!Enabled)return false;
        ulong signal=DeskPagesAnimation.SceneSignals;bool verifySignal=signal!=sceneSignals;
        if(verifySignal){sceneSignals=signal;Interlocked.Exchange(ref scopeDirty,1);}
        if(Volatile.Read(ref observerUnhealthy)!=0)Interlocked.Exchange(ref scopeDirty,1);if(Interlocked.Exchange(ref scopeDirty,0)==0 && storeReady)return true;
        string next=DeskPagesSnapshotScope.Hash(sceneContext);
        if(!storeReady){
            string folder=Path.Combine(Folder,"Snapshots");Directory.CreateDirectory(folder);
            var acl=new System.Security.AccessControl.DirectorySecurity();acl.SetAccessRuleProtection(true,false);
            var inherit=System.Security.AccessControl.InheritanceFlags.ContainerInherit|System.Security.AccessControl.InheritanceFlags.ObjectInherit;
            foreach(var sid in new[]{System.Security.Principal.WindowsIdentity.GetCurrent().User,new System.Security.Principal.SecurityIdentifier(System.Security.Principal.WellKnownSidType.LocalSystemSid,null)})acl.AddAccessRule(new System.Security.AccessControl.FileSystemAccessRule(sid,System.Security.AccessControl.FileSystemRights.FullControl,inherit,System.Security.AccessControl.PropagationFlags.None,System.Security.AccessControl.AccessControlType.Allow));
            Directory.SetAccessControl(folder,acl);storeReady=true;
        }
        if(scope!=next){DeskPagesAnimation.InvalidateSnapshots();DeskPagesAnimation.ConfigureSnapshotStore(Path.Combine(Folder,"Snapshots"),next);readyKeys.Clear();scope=next;DeskPagesStartupGate.Log("snapshot scene changed; encrypted records validated by scope");}
        else if(verifySignal)DeskPagesStartupGate.Log("snapshot scene notification validated unchanged; resident and persistent images retained");
        return true;
    }
    public string KnownKey(int page){if(!EnsureScene())return "";var stamp=PageStamp(page);if(stamp.Length==0)return "";string key=DeskPagesAnimation.SavedSnapshotKey(page);return key.EndsWith(":"+stamp,StringComparison.Ordinal)?key:"";}
    public bool NeedsCapture(string key){int page;if(!EnsureScene() || !int.TryParse(key.Split(':')[0],out page))return true;return KnownKey(page)!=key;}
    public void Captured(string key,bool ok){int page;if(ok && int.TryParse(key.Split(':')[0],out page))readyKeys[page]=key;else {retryAt=Now+250;RequestCheck(forceWarm);}}
    [DllImport("user32.dll")]static extern short GetAsyncKeyState(int key);
    int currentPage;
    public void SetPage(int page){Volatile.Write(ref currentPage,page);}
    Stopwatch navigation;long inputAgeAtStart,queueWait;bool cachedPreview;long firstSlide=-1;ulong captureAtStart;
    public void MarkSlideStarted(bool cached=false){if(navigation!=null){firstSlide=navigation.ElapsedMilliseconds;cachedPreview=cached;}}
    delegate void WinEvent(IntPtr hook,uint evt,IntPtr hwnd,int obj,int child,uint thread,uint time);
    readonly WinEvent callback;IntPtr hook;uint explorerPid;
    [DllImport("user32.dll")]static extern IntPtr SetWinEventHook(uint min,uint max,IntPtr dll,WinEvent cb,uint pid,uint tid,uint flags);
    [DllImport("user32.dll")]static extern bool UnhookWinEvent(IntPtr value);
    [DllImport("user32.dll",CharSet=CharSet.Unicode)]static extern IntPtr FindWindowW(string cls,string title);
    [DllImport("user32.dll")]static extern uint GetWindowThreadProcessId(IntPtr hwnd,out uint pid);
    [DllImport("user32.dll")]static extern IntPtr GetAncestor(IntPtr hwnd,uint flags);
    [DllImport("user32.dll",CharSet=CharSet.Unicode)]static extern int GetClassNameW(IntPtr hwnd,StringBuilder name,int size);
    static string Class(IntPtr hwnd){var b=new StringBuilder(80);GetClassNameW(hwnd,b,b.Capacity);return b.ToString();}
    static long Now {get{return (long)(Stopwatch.GetTimestamp()*1000.0/Stopwatch.Frequency);}}
    public DeskPagesSnapshotSession(){
        catalog=new DeskPagesSnapshotCatalog(InvalidatePages,delegate{Interlocked.Exchange(ref catalogReady,1);});
        Directory.CreateDirectory(Folder);bool saved;try{Enabled=File.Exists(ModePath)&&bool.TryParse(File.ReadAllText(ModePath).Trim(),out saved)&&saved;}catch(IOException){Enabled=false;}catch(UnauthorizedAccessException){Enabled=false;}
        callback=Changed;if(Enabled)RefreshHook();
        foreach(var path in new[]{Environment.GetFolderPath(Environment.SpecialFolder.DesktopDirectory),Environment.GetFolderPath(Environment.SpecialFolder.CommonDesktopDirectory)}){
            if(!Directory.Exists(path))continue;
            try{var w=new FileSystemWatcher(path){IncludeSubdirectories=false,NotifyFilter=NotifyFilters.FileName|NotifyFilters.DirectoryName|NotifyFilters.LastWrite|NotifyFilters.Size|NotifyFilters.CreationTime};
                // Folder timestamps change during work inside projects/downloads.
                // Let the catalog verify their stable folder stamp, just like
                // files; this notification alone is not a new desktop image.
                w.Changed+=delegate(object sender,FileSystemEventArgs args){FileChanged(args.FullPath);};w.Created+=delegate(object sender,FileSystemEventArgs args){FileChanged(args.FullPath);};w.Deleted+=delegate(object sender,FileSystemEventArgs args){FileChanged(args.FullPath);};w.Renamed+=delegate(object sender,RenamedEventArgs args){FileChanged(args.OldFullPath);FileChanged(args.FullPath);};w.Error+=delegate{Interlocked.Exchange(ref observerUnhealthy,1);Interlocked.Exchange(ref observerFailed,1);Invalidate();};w.EnableRaisingEvents=Enabled;watchers.Add(w);
            }catch(Exception ex){DeskPagesStartupGate.Log("snapshot watcher: "+ex.Message);Enabled=false;}
        }
        if(watchers.Count==0 || hook==IntPtr.Zero)Enabled=false;
        DeskPagesAnimation.SnapshotCacheEnabled=Enabled;
        try{using(var p=Process.GetCurrentProcess())File.WriteAllLines(Path.Combine(Folder,"performance-agent.pid"),new[]{p.Id.ToString(),p.StartTime.ToUniversalTime().Ticks.ToString()});}catch(IOException){}catch(UnauthorizedAccessException){}
    }
    void RefreshHook(){uint pid;GetWindowThreadProcessId(FindWindowW("Progman",null),out pid);if(pid==explorerPid && hook!=IntPtr.Zero)return;
        if(hook!=IntPtr.Zero)UnhookWinEvent(hook);explorerPid=pid;
        hook=pid==0?IntPtr.Zero:SetWinEventHook(0x8000,0x8019,IntPtr.Zero,callback,pid,0,2);
        Invalidate();
    }
    void Changed(IntPtr h,uint evt,IntPtr hwnd,int obj,int child,uint tid,uint at){
        if(disposed || !Enabled || DeskPagesAnimation.IsVisible || hwnd==IntPtr.Zero || !DeskPagesSnapshotInvalidation.ChangesImage(evt))return;
        if((evt==0x800b || evt==0x800c) && child<=0)return;
        string root=Class(GetAncestor(hwnd,2));if((root=="Progman" || root=="WorkerW") && (Class(hwnd)=="SysListView32" || Class(hwnd)=="SHELLDLL_DefView" || obj==0)){
            if(evt==0x8015)Interlocked.Exchange(ref scopeDirty,1);
            RequestCheck(DeskPagesSnapshotInvalidation.RequiresPixelRefresh(evt));
        }
    }
    public void RequestLayoutRefresh(){retryAt=0;RequestCheck(false);Interlocked.Exchange(ref dirtyAt,Now-40);}
    void RequestCheck(bool pixels=true){if(disposed)return;if(pixels)Interlocked.Exchange(ref forcePixels,1);Interlocked.Exchange(ref dirtyAt,Now);Interlocked.Exchange(ref pending,1);}
    public void Invalidate(){Interlocked.Exchange(ref scopeDirty,1);RequestCheck(false);}
    public void SetEnabled(bool value){
        // Never enable a stale cache when file or shell event observation failed.
        if(value){RefreshHook();scope="";}
        if(value && (watchers.Count==0 || hook==IntPtr.Zero))throw new InvalidOperationException("Desktop change tracking is unavailable. Use direct capture.");
        DeskPagesStartupGate.AtomicText(ModePath,value.ToString());Enabled=value;DeskPagesAnimation.SnapshotCacheEnabled=value;foreach(var w in watchers)w.EnableRaisingEvents=value;
        if(!value && hook!=IntPtr.Zero){UnhookWinEvent(hook);hook=IntPtr.Zero;}Invalidate();
        if(!value)DeskPagesAnimation.ClearSnapshots();
    }
    public bool ShouldWarm(){
        if(!Enabled || disposed || warmingKey!=null || Now<retryAt || DeskPagesAnimation.PreloadPending)return false;
        if(Interlocked.CompareExchange(ref pending,0,0)==0 || Now-Interlocked.Read(ref dirtyAt)<40 || (GetAsyncKeyState(1)&0x8000)!=0)return false;
        if(!EnsureScene() || DeskPagesAnimation.PreloadPending)return false;Interlocked.Exchange(ref pending,0);forceWarm=Interlocked.Exchange(ref forcePixels,0)!=0;return true;
    }
    public void BeginSample(long received=0,long waited=0){inputAgeAtStart=received>0?Math.Max(0,Now-received):0;queueWait=waited;navigation=Stopwatch.StartNew();firstSlide=-1;cachedPreview=false;captureAtStart=DeskPagesAnimation.ForegroundCaptureCalls;DeskPagesAnimation.SnapshotSourceKey="";DeskPagesAnimation.SnapshotTargetKey="";}
    public void Source(string key){DeskPagesAnimation.SnapshotSourceKey=key;}
    public void Target(string key){DeskPagesAnimation.SnapshotTargetKey=key;}
    public void EndSample(bool success){
        if(navigation==null)return;navigation.Stop();
        try{using(var p=Process.GetCurrentProcess()){
            string path=Path.Combine(Folder,"transition-performance-v5.csv");
            string header="Utc,Mode,Success,CommandToSlideMs,SourcePrepareMs,TargetPrepareMs,CacheBytes,SourceHits,TargetHits,CacheMisses,CaptureCalls,WorkingSetBytes,PrivateBytes,GCBytes,Handles,DesktopReadyMs,CachedPreview,CaptureCallsDuringNavigation,DiskHits,DiskWrites,DiskErrors,InputQueueWaitMs,InputToSlideSubmitMs,InputToDesktopReadyMs,ResidentLimitBytes,ResidentImages,Preloads,IdleCaptures,SnapshotWorkerErrors,DeferredPersists\r\n";
            DeskPagesDiagnostics.Append(path,header,DateTime.UtcNow.ToString("o")+","+(Enabled?"cached":"direct")+","+success+","+(firstSlide>=0?firstSlide:navigation.ElapsedMilliseconds)+","+DeskPagesAnimation.SnapshotValuesCsv()+","+p.WorkingSet64+","+p.PrivateMemorySize64+","+GC.GetTotalMemory(false)+","+p.HandleCount+","+navigation.ElapsedMilliseconds+","+cachedPreview+","+(DeskPagesAnimation.ForegroundCaptureCalls-captureAtStart)+","+DeskPagesAnimation.DiskValuesCsv()+","+queueWait+","+(firstSlide>=0?inputAgeAtStart+firstSlide:-1)+","+(inputAgeAtStart+navigation.ElapsedMilliseconds)+","+DeskPagesAnimation.ResidentValuesCsv()+"\r\n");
        }}catch(Exception ex){DeskPagesStartupGate.Log("performance sample: "+ex.Message);}finally{navigation=null;DeskPagesAnimation.SnapshotSourceKey="";DeskPagesAnimation.SnapshotTargetKey="";}
    }
    public void Poll(){
        // Rehydrate missing hot images from persistent storage while idle, not
        // on the first navigation after a resource purge or application switch.
        // Prime performs disk work on the native worker; hot hits do no disk I/O.
        if(Enabled && EnsureScene() && Now>=nextPrime){nextPrime=Now+1000;DeskPagesAnimation.PrimeSnapshots(pages,currentPage);}
        if(Interlocked.Exchange(ref catalogReady,0)!=0)DeskPagesAnimation.PrimeSnapshots(pages,currentPage);
        if(warmingKey!=null){int result=DeskPagesAnimation.TakeWarmResult();if(result!=1){string key=warmingKey;warmingKey=null;Captured(key,result==2);}}
        if(Enabled && scopeDirty!=0){EnsureScene();DeskPagesAnimation.PrimeSnapshots(pages,currentPage);}
        if(Interlocked.Exchange(ref observerFailed,0)!=0){
            bool healthy=true;foreach(var watcher in watchers)try{watcher.EnableRaisingEvents=false;watcher.EnableRaisingEvents=Enabled;}catch(Exception ex){healthy=false;DeskPagesStartupGate.Log("snapshot watcher retry: "+ex.Message);}
            catalog.Rescan();
            RequestCheck();
            Interlocked.Exchange(ref observerUnhealthy,healthy?0:1);if(!healthy)Interlocked.Exchange(ref observerFailed,1);Invalidate();DeskPagesStartupGate.Log("snapshot watcher rescan; caching preference retained");
        }
        long now=Now;if(Enabled && now>=nextHook){nextHook=now+2000;RefreshHook();}if(now<nextReport)return;nextReport=now+5000;
        try{File.WriteAllText(Path.Combine(Folder,"snapshot-resources.txt"),DeskPagesAnimation.SnapshotCacheBytes.ToString());
            string request=Path.Combine(Folder,"capture-mode.request");if(File.Exists(request)){bool value;if(bool.TryParse(File.ReadAllText(request).Trim(),out value))SetEnabled(value);File.Delete(request);}
        }catch(IOException){}catch(UnauthorizedAccessException){}
    }
    public void Dispose(){disposed=true;catalog.Dispose();if(hook!=IntPtr.Zero)UnhookWinEvent(hook);foreach(var w in watchers)w.Dispose();watchers.Clear();DeskPagesAnimation.ClearSnapshots();try{string path=Path.Combine(Folder,"performance-agent.pid");if(File.Exists(path) && File.ReadAllLines(path)[0]==Process.GetCurrentProcess().Id.ToString())File.Delete(path);}catch(IOException){}catch(UnauthorizedAccessException){}}
}
