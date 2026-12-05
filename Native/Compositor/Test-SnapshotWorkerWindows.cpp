#define WIN32_LEAN_AND_MEAN
#define NOMINMAX
#include <windows.h>
#include <algorithm>
#include <atomic>
#include <iostream>
#include <stdexcept>
#include "SnapshotPipeline.h"
#include "SnapshotWorkerContext.h"
using namespace deskpages;
int main(){
    SetProcessDpiAwarenessContext(DPI_AWARENESS_CONTEXT_UNAWARE);
    if(GetAwarenessFromDpiAwarenessContext(GetThreadDpiAwarenessContext())!=DPI_AWARENESS_UNAWARE)return 2;
    SnapshotCache cache(4096,3);std::atomic<uint64_t> epoch{1};std::atomic<int> saves{0},awareness{-1},priority{0};
    SnapshotPipeline pipe(cache,epoch,[]{return GetTickCount64();},[](std::wstring,std::wstring){},[](int){return L"";},
      [](const std::wstring&,SnapshotArea)->SnapshotPipeline::Image{return {};},
      [&](const std::wstring&,SnapshotArea,const std::vector<unsigned char>&){++saves;},
      [&](SnapshotArea)->SnapshotPipeline::Image{
        awareness=GetAwarenessFromDpiAwarenessContext(GetThreadDpiAwarenessContext());priority=GetThreadPriority(GetCurrentThread());
        if(awareness!=DPI_AWARENESS_PER_MONITOR_AWARE)throw std::runtime_error("Snapshot worker uses virtualized coordinates");
        return std::make_shared<const std::vector<unsigned char>>(16,42);
      },InitializeSnapshotWorker);
    pipe.Configure(L"fixture",L"scope");pipe.Warm(L"1:layout",{0,0,2,2});
    auto start=GetTickCount64();while(pipe.warmResult==1 && GetTickCount64()-start<5000)Sleep(1);
    pipe.Stop();std::cout<<"WorkerDpi="<<awareness<<" Priority="<<priority<<" Captures="<<pipe.captures<<" Errors="<<pipe.errors<<" Saved="<<saves<<std::endl;
    if(awareness!=DPI_AWARENESS_PER_MONITOR_AWARE || priority!=THREAD_PRIORITY_BELOW_NORMAL || pipe.errors || saves!=1)return 1;
    std::cout<<"PASS: production snapshot-worker initializer uses physical per-monitor coordinates from a DPI-unaware process; background priority preserved. Synthetic pixels, no desktop mutation.\n";return 0;
}
