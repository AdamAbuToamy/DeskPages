#pragma once
namespace deskpages {
inline void InitializeSnapshotWorker(){
    // PowerShell can be DPI-unaware even though the renderer/input threads
    // use physical pixels. Worker crops use the same physical coordinates.
    SetThreadDpiAwarenessContext(DPI_AWARENESS_CONTEXT_PER_MONITOR_AWARE_V2);
    SetThreadPriority(GetCurrentThread(),THREAD_PRIORITY_BELOW_NORMAL);
}
}
