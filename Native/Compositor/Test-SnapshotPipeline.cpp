#include "SnapshotPipeline.h"
#include "SnapshotScenePolicy.h"
#include <cassert>
#include <iostream>
using namespace deskpages;
static uint64_t Clock(){return uint64_t(std::chrono::duration_cast<std::chrono::milliseconds>(std::chrono::steady_clock::now().time_since_epoch()).count());}
template<class F>void Wait(F ready){auto end=Clock()+5000;while(!ready() && Clock()<end)std::this_thread::sleep_for(std::chrono::milliseconds(2));assert(ready());}
int main(){
 // Protected neighbours must not trap obsolete versions of the current page.
 {
  SnapshotCache small(32,99);small.Protect({1,2});std::atomic<uint64_t> generation{1};
  SnapshotArea a{0,0,2,2};
  SnapshotPipeline warming(small,generation,Clock,[](std::wstring,std::wstring){},[](int){return L"";},
   [](const std::wstring&,SnapshotArea)->SnapshotPipeline::Image{return {};},
   [](const std::wstring&,SnapshotArea,const std::vector<unsigned char>&){},
   [](SnapshotArea)->SnapshotPipeline::Image{return std::make_shared<const std::vector<unsigned char>>(16,42);});
  warming.Configure(L"fixture",L"scope");Wait([&]{return !warming.Planning();});
  assert(warming.Keep(L"2:neighbour",a,std::make_shared<const std::vector<unsigned char>>(16,91),1));
  for(int revision=0;revision<200;revision++){
   auto key=L"1:revision-"+std::to_wstring(revision);warming.warmResult=0;assert(warming.Warm(key,a));
   Wait([&]{return warming.warmResult.load()!=1;});assert(warming.warmResult==2);
   assert(small.GetShared(ResidentKey(key,a),1,Clock()));assert(small.Count()==2 && small.Bytes()==32);
   assert(small.GetShared(ResidentKey(L"2:neighbour",a),1,Clock()));
  }
 }
 // Recent input must cancel captures, not starve safe disk restoration.
 {
  SnapshotCache cold(64,99);std::atomic<uint64_t> generation{1};
  SnapshotPipeline restoring(cold,generation,[]{return uint64_t(1000);},[](std::wstring,std::wstring){},
   [](int){return L"1:persisted:stamp";},
   [](const std::wstring&,SnapshotArea)->SnapshotPipeline::Image{return std::make_shared<const std::vector<unsigned char>>(16,42);},
   [](const std::wstring&,SnapshotArea,const std::vector<unsigned char>&){assert(false);},
   [](SnapshotArea)->SnapshotPipeline::Image{assert(false);return {};});
  restoring.Configure(L"fixture",L"unchanged-scope");restoring.Input();restoring.Prime({1},{0,0,2,2});
  Wait([&]{return restoring.preloads.load()==1;});assert(restoring.captures==0);
 }
 SnapshotCache cache(4096,99);std::atomic<uint64_t> epoch{1};std::atomic<int> saves{0},reads{0};std::atomic<bool> reading{false},releaseRead{false},shooting{false},releaseShot{false};auto foreground=std::this_thread::get_id();
 SnapshotArea area{0,0,2,2};
 SnapshotPipeline pipe(cache,epoch,Clock,[](std::wstring,std::wstring){},[](int page){return std::to_wstring(page)+L":layout:stamp";},
  [&](const std::wstring& key,SnapshotArea)->SnapshotPipeline::Image{assert(std::this_thread::get_id()!=foreground);++reads;if(key.find(L"8:")==0){reading=true;while(!releaseRead)std::this_thread::yield();}return std::make_shared<const std::vector<unsigned char>>(16,42);},
  [&](const std::wstring&,SnapshotArea,const std::vector<unsigned char>&){assert(std::this_thread::get_id()!=foreground);++saves;},
  [&](SnapshotArea)->SnapshotPipeline::Image{assert(std::this_thread::get_id()!=foreground);shooting=true;while(!releaseShot)std::this_thread::yield();return std::make_shared<const std::vector<unsigned char>>(16,91);});
 pipe.Configure(L"test",L"scope");pipe.Prime({1,2,3},area);
 Wait([&]{return pipe.preloads.load()==3;});
 auto key=ResidentKey(L"1:layout:stamp",area);auto original=cache.GetShared(key,1,Clock());assert(original && (*original)[0]==42);
 // Idle re-prime restores cold RAM from disk without scheduling a new capture.
 auto loaded=pipe.preloads.load();cache.Clear();pipe.Prime({1,2,3},area);
 Wait([&]{return pipe.preloads.load()==loaded+3;});assert(pipe.captures==0 && !shooting);
 original=cache.GetShared(key,1,Clock());assert(original && (*original)[0]==42);
 assert(cache.GetShared(key,1,Clock()+366ull*24*60*60*1000)==original);
 pipe.Prime({1,2,3,8},area);Wait([&]{return reading.load();});
 // Deliberately stalled disk decoder must not hold the navigation RAM lock.
 int before=reads;auto start=Clock();for(int i=0;i<20000;i++)assert(cache.GetShared(key,1,Clock())==original);assert(Clock()-start<2000 && reads==before);
 assert(pipe.Warm(L"1:queued-old:stamp",area));pipe.Input();releaseRead=true;
 Wait([&]{return pipe.warmResult.load()==-1;});assert(!shooting);pipe.warmResult=0;
 assert(pipe.Warm(L"1:new:stamp",area));Wait([&]{return shooting.load();});
 pipe.Input();releaseShot=true;Wait([&]{return pipe.warmResult.load()==-1;});assert(cache.GetShared(key,1,Clock())==original);
 pipe.Invalidate(2);assert(pipe.Known(2).empty());assert(cache.GetShared(key,1,Clock())==original);
 assert(cache.GetShared(ResidentKey(L"3:layout:stamp",area),1,Clock()));
 auto fresh=std::make_shared<const std::vector<unsigned char>>(16,77);
 for(int i=0;i<1000;i++)assert(pipe.Keep(L"2:new:stamp",area,fresh,1));
 pipe.Suspend();cache.Clear();pipe.Prime({1,2,3},area);assert(!pipe.Warm(L"1:disabled:stamp",area));
 pipe.Stop();assert(cache.Count()==0 && saves>0);assert(pipe.deferredWrites==0);
 // Epochs must not rewind when an old background result arrives late.
 assert(cache.Put(L"fresh",{1,2},2,Clock()));assert(!cache.Put(L"late",{3,4},1,Clock()));assert(cache.GetShared(L"fresh",2,Clock()));
 SnapshotCache pinned(64,99);pinned.Protect({1,2,3});for(int p=1;p<=3;p++)assert(pinned.Put(std::to_wstring(p)+L":hot",std::vector<unsigned char>(16),1,0));
 for(int p=4;p<1000;p++)assert(pinned.Put(std::to_wstring(p)+L":cold",std::vector<unsigned char>(16),1,0));
 for(int p=1;p<=3;p++)assert(pinned.GetShared(std::to_wstring(p)+L":hot",1,3600000));
 assert(pinned.Bytes()<=64);
 // An accepted write must survive RAM eviction while the disk worker is slow.
 {
  SnapshotCache small(32,99);std::atomic<uint64_t> gen{1};std::atomic<int> saved{0};
  std::atomic<bool> writing{false},release{false};int accepted=0;
  SnapshotPipeline durable(small,gen,Clock,[](std::wstring,std::wstring){},[](int){return L"";},
   [](const std::wstring&,SnapshotArea)->SnapshotPipeline::Image{return {};},
   [&](const std::wstring&,SnapshotArea,const std::vector<unsigned char>&){writing=true;while(!release)std::this_thread::yield();++saved;},
   [](SnapshotArea)->SnapshotPipeline::Image{return {};});
  durable.Configure(L"fixture",L"scope");Wait([&]{return !durable.Planning();});
  if(durable.Keep(L"1:durable",area,std::make_shared<const std::vector<unsigned char>>(16,1),1))++accepted;
  Wait([&]{return writing.load();});
  for(int page=2;page<=4;page++)if(durable.Keep(std::to_wstring(page)+L":durable",area,std::make_shared<const std::vector<unsigned char>>(16,static_cast<unsigned char>(page)),1))++accepted;
  small.Clear();release=true;durable.Stop();
  std::cout<<"Persistence after RAM eviction: accepted="<<accepted<<" saved="<<saved.load()<<std::endl;
  assert(saved==accepted);
 }
 // A rejected RAM admission must not prevent independent disk persistence.
 {
  SnapshotCache small(16,99);small.Protect({1});assert(small.Put(L"1:pinned",std::vector<unsigned char>(16),1,Clock()));
  std::atomic<uint64_t> gen{1};std::atomic<int> saved{0};
  SnapshotPipeline durable(small,gen,Clock,[](std::wstring,std::wstring){},[](int){return L"";},
   [](const std::wstring&,SnapshotArea)->SnapshotPipeline::Image{return {};},
   [&](const std::wstring&,SnapshotArea,const std::vector<unsigned char>&){++saved;},
   [](SnapshotArea)->SnapshotPipeline::Image{return {};});
  durable.Configure(L"fixture",L"scope");Wait([&]{return !durable.Planning();});
  assert(durable.Keep(L"2:disk-only",area,std::make_shared<const std::vector<unsigned char>>(16,2),1));
  durable.Stop();assert(saved==1);assert(small.GetShared(L"1:pinned",1,Clock()));
 }
 for(int i=0;i<100000;i++){assert(!ScenePowerEvent(0xa));assert(!ScenePowerEvent(0x8013));}assert(ScenePowerEvent(4)&&ScenePowerEvent(7)&&ScenePowerEvent(0x12));
 std::cout<<"PASS: background-only disk/capture callbacks, 20,000 RAM hits during a stalled read, input-cancelled capture, 1,000 coalesced persistence requests, selective invalidation, stale epoch rejection, protected neighbours under eviction pressure, and 100,000 ordinary power broadcasts preserving cache.\n";
}
