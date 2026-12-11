// Compile as a separate EXE, never as the distributed compositor DLL.
#define DESKPAGES_GRAPHICS_FIXTURE
#include "Compositor.cpp"
#include <commctrl.h>
#include <iostream>
#include <thread>

namespace {
struct GraphicsFixture {
 struct PaintCounts {int paint=0,erase=0;};
 static LRESULT CALLBACK PaintObserver(HWND w,UINT m,WPARAM a,LPARAM b,UINT_PTR,DWORD_PTR data){
  auto counts=reinterpret_cast<PaintCounts*>(data);if(m==WM_PAINT)++counts->paint;if(m==WM_ERASEBKGND)++counts->erase;
  return DefSubclassProc(w,m,a,b);
 }
 static void Pump(){MSG m;while(PeekMessageW(&m,nullptr,0,0,PM_REMOVE)){TranslateMessage(&m);DispatchMessageW(&m);}}
 static void Run(){
  INITCOMMONCONTROLSEX controls{sizeof(controls),ICC_LISTVIEW_CLASSES};InitCommonControlsEx(&controls);
  // All windows belong to this fixture. No Explorer visibility, membership,
  // registry, files, positions, or shell refresh operations are changed.
  HWND backdrop=CreateWindowExW(0,L"STATIC",L"DeskPages isolated graphics fixture",WS_POPUP|WS_VISIBLE,30,30,480,260,nullptr,nullptr,GetModuleHandleW(nullptr),nullptr);
  WinCheck(backdrop!=nullptr,"Fixture backdrop");
  HWND list=CreateWindowExW(0,WC_LISTVIEWW,L"",WS_CHILD|WS_VISIBLE,0,0,1,1,backdrop,nullptr,GetModuleHandleW(nullptr),nullptr);
  WinCheck(list!=nullptr,"Fixture empty icon list");
  std::atomic<bool> running{true};
  std::thread load([&]{while(running){for(volatile int i=0;i<40000;i++){}Sleep(1);}});
  int transitions=0,samples=0;
  try{
   {
    Renderer cold;Job miss;miss.op=Op::BeginPreview;miss.width=480;miss.height=260;
    miss.sourceKey=L"91:fixture-missing-source";miss.targetKey=L"92:fixture-missing-target";
    auto captures=captureCalls.load();
    WinCheck(!cold.BeginPreview(miss),"Missing preview was accepted");
    WinCheck(cold.hwnd==nullptr && !cold.composition.p && captureCalls.load()==captures,"Cache miss initialized GPU/desktop resources or captured pixels");
   }
   Renderer renderer;renderer.Prepare();
   WinCheck(GetClassLongPtrW(renderer.hwnd,GCLP_HCURSOR)==reinterpret_cast<LONG_PTR>(LoadCursorW(nullptr,MAKEINTRESOURCEW(32512))),"Cover class must use normal arrow cursor");
   WinCheck(SendMessageW(renderer.hwnd,WM_SETCURSOR,reinterpret_cast<WPARAM>(renderer.hwnd),MAKELPARAM(HTCLIENT,WM_MOUSEMOVE))==TRUE,"Cover must handle client cursor without inheriting busy cursor");
   PaintCounts counts;WinCheck(SetWindowSubclass(list,PaintObserver,1,reinterpret_cast<DWORD_PTR>(&counts))!=FALSE,"Observe owned icon-list paints");
   RedrawWindow(list,nullptr,nullptr,RDW_INVALIDATE|RDW_ERASE|RDW_UPDATENOW);counts={};
   renderer.iconWindow=list;renderer.expectedIcons=0;renderer.PaintTarget();
   WinCheck(counts.paint==0 && counts.erase==0,"Clean handoff unnecessarily invalidated icon view");
   InvalidateRect(list,nullptr,FALSE);renderer.PaintTarget();
   WinCheck(counts.paint>0 && counts.erase==0,"Pending icon repaint was lost or forced to erase its background");
   RemoveWindowSubclass(list,PaintObserver,1);renderer.expectedIcons=-1;renderer.iconWindow=nullptr;
   // Rebuild GPU resources while retaining an independent resident CPU image.
   auto retained=std::make_shared<const std::vector<unsigned char>>(16,42);auto generation=snapshotEpoch.load();
   residentSnapshots.PutShared(L"1:gpu-reset-fixture",retained,generation,GetTickCount64());
   renderer.root.reset();renderer.Prepare();
   WinCheck(snapshotEpoch.load()==generation && residentSnapshots.GetShared(L"1:gpu-reset-fixture",generation,GetTickCount64())==retained,"GPU rebuild discarded resident CPU snapshots");
   auto signals=sceneSignals.load();
   for(UINT message:{WM_POWERBROADCAST,WM_QUERYENDSESSION,WM_DISPLAYCHANGE,WM_THEMECHANGED,WM_DWMCOLORIZATIONCOLORCHANGED}){
    SendMessageW(renderer.hwnd,message,message==WM_POWERBROADCAST?PBT_APMRESUMEAUTOMATIC:0,0);
    WinCheck(snapshotEpoch.load()==generation && residentSnapshots.GetShared(L"1:gpu-reset-fixture",generation,GetTickCount64())==retained,"Unvalidated scene notification discarded unchanged screenshots");
   }
   WinCheck(sceneSignals.load()==signals+5,"Scene notifications did not request fingerprint validation");
   const auto handles=GetGuiResources(GetCurrentProcess(),GR_GDIOBJECTS);
   for(int repeat=0;repeat<2;repeat++)for(int direction:{-1,1})for(int delay:{0,100,650})for(bool changed:{false,true}){
    Job begin;begin.op=Op::Begin;begin.left=30;begin.top=30;begin.width=480;begin.height=260;
    begin.pixels.resize(480*260*4);
    for(size_t i=0;i<begin.pixels.size();i+=4){begin.pixels[i]=130;begin.pixels[i+1]=50;begin.pixels[i+2]=20;begin.pixels[i+3]=255;}
    renderer.Begin(begin);
    // Use the production cached Play/CompletePreview/Tick path with an owned
    // zero-item list view instead of Explorer's desktop view.
    renderer.preview.Begin(snapshotRevision.load());renderer.iconWindow=list;renderer.expectedIcons=0;
    Job play;play.op=Op::Play;play.direction=direction;play.targetPixels=begin.pixels;
    for(size_t i=0;i<play.targetPixels.size();i+=4){play.targetPixels[i]=20;play.targetPixels[i+1]=110;play.targetPixels[i+2]=170;}
    renderer.preparedFrame=std::make_shared<const std::vector<unsigned char>>(play.targetPixels);renderer.preparedDirection=direction;
    auto start=GetTickCount64();bool complete=false;int targetSamples=0;
    while(visible && GetTickCount64()-start<2400){
     auto elapsed=GetTickCount64()-start;
     if(!complete && elapsed>=static_cast<ULONGLONG>(delay)){
      if(changed)renderer.preview.Confirm(snapshotRevision.load()+1,false);
      renderer.CompletePreview();complete=true;
      WinCheck(visible!=0 || elapsed>=380,"Cached handoff cut the animation before its motion fence");
     }
     Pump();renderer.Tick();
     if(elapsed<360)WinCheck(visible!=0,"Animation retired before curve completed");
     if(!complete){WinCheck(visible!=0 && playing==0,"Motion began before target preparation");}
     if(visible){
      HDC screen=GetDC(nullptr);COLORREF c=GetPixel(screen,270,160);ReleaseDC(nullptr,screen);
      bool old=abs(int(GetRValue(c))-20)<=4 && abs(int(GetGValue(c))-50)<=4 && abs(int(GetBValue(c))-130)<=4;
      bool next=abs(int(GetRValue(c))-170)<=4 && abs(int(GetGValue(c))-110)<=4 && abs(int(GetBValue(c))-20)<=4;
      WinCheck(old||next,"Synthetic cover contained blank or unrelated window pixels");
      if(next)targetSamples++;samples++;
     }
     Sleep(8);
    }
    WinCheck(!visible && complete && targetSamples>0,"Cached animation failed to complete/present target");transitions++;
   }
   renderer.Abort();Pump();
   WinCheck(GetGuiResources(GetCurrentProcess(),GR_GDIOBJECTS)<=handles+8,"Repeated transitions leaked GDI objects");
  }catch(...){running=false;load.join();DestroyWindow(backdrop);throw;}
  running=false;load.join();DestroyWindow(backdrop);
  std::cout<<"PASS: production D3D11/DWM cached handoff under CPU contention; "<<transitions<<" transitions, "<<samples<<" actual synthetic-window pixel samples; both directions, immediate/delayed/slow confirmation, key changes and GDI bound. Not a physical touchpad/display certification.\n";
 }
};
}
int main(){
 SetThreadDpiAwarenessContext(DPI_AWARENESS_CONTEXT_PER_MONITOR_AWARE_V2);
 auto hr=CoInitializeEx(nullptr,COINIT_APARTMENTTHREADED);
 try{GraphicsFixture::Run();if(SUCCEEDED(hr))CoUninitialize();return 0;}
 catch(const std::exception& ex){std::cerr<<ex.what()<<"\n";if(SUCCEEDED(hr))CoUninitialize();return 1;}
}
