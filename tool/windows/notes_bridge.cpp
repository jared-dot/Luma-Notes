#include "notes_bridge.h"
#include <flutter/method_channel.h>
#include <flutter/standard_method_codec.h>
#include <commctrl.h>
#include <dxgi1_2.h>
#include <dwmapi.h>
#include <psapi.h>
#include <shellapi.h>
#include <wlanapi.h>
#include <winrt/Windows.Foundation.h>
#include <winrt/Windows.Data.Pdf.h>
#include <winrt/Windows.Graphics.Imaging.h>
#include <winrt/Windows.Storage.h>
#include <winrt/Windows.Storage.FileProperties.h>
#include <winrt/Windows.Storage.Streams.h>
#include <winrt/Windows.Media.Core.h>
#include <winrt/Windows.Media.Playback.h>
#include <algorithm>
#include <cmath>
#include <chrono>
#include <condition_variable>
#include <cstdio>
#include <cstring>
#include <deque>
#include <filesystem>
#include <functional>
#include <limits>
#include <map>
#include <mutex>
#include <set>
#include <stdexcept>
#include <thread>
#include <vector>

namespace {
using V=flutter::EncodableValue;
using M=flutter::EncodableMap;
using L=flutter::EncodableList;
using Channel=flutter::MethodChannel<V>;
using Result=flutter::MethodResult<V>;
constexpr UINT kComplete=WM_APP+91;
constexpr size_t kClipboardLimit=2*1024*1024;
const V& field(const M& m,const char* name){auto i=m.find(V(name));if(i==m.end())throw std::runtime_error(std::string("Missing ")+name);return i->second;}
std::string str(const M& m,const char* name){return std::get<std::string>(field(m,name));}
double number(const V& value){if(auto n=std::get_if<int32_t>(&value))return *n;if(auto n=std::get_if<int64_t>(&value))return static_cast<double>(*n);if(auto n=std::get_if<double>(&value))return *n;throw std::runtime_error("Expected number");}
double num(const M& m,const char* key){return number(field(m,key));}
std::wstring wide(const std::string& value){return winrt::to_hstring(value).c_str();}
std::string utf8(const std::wstring& value){return winrt::to_string(winrt::hstring(value));}
std::wstring absolute(const std::string& s){return std::filesystem::absolute(wide(s)).wstring();}
int64_t ms(winrt::Windows::Foundation::TimeSpan value){return std::chrono::duration_cast<std::chrono::milliseconds>(value).count();}
winrt::Windows::Data::Pdf::PdfDocument open_pdf(const std::string& path){using namespace winrt::Windows;const auto file=Storage::StorageFile::GetFileFromPathAsync(absolute(path)).get();auto pdf=Data::Pdf::PdfDocument::LoadFromFileAsync(file).get();if(pdf.PageCount()==0||pdf.PageCount()>5000)throw std::runtime_error("PDF must have 1–5000 pages");return pdf;}
V pdf_job(const std::string& method,const M& m){using namespace winrt::Windows;auto pdf=open_pdf(str(m,"path"));if(method=="inspect"){L pages;for(uint32_t i=0;i<pdf.PageCount();++i){auto page=pdf.GetPage(i);auto size=page.Size();if(!(size.Width>0&&size.Height>0&&std::isfinite(size.Width)&&std::isfinite(size.Height)))throw std::runtime_error("Invalid PDF page geometry");pages.emplace_back(std::to_string(size.Width)+":"+std::to_string(size.Height));page.Close();}return V(pages);}
 const auto index=num(m,"page"),edge=num(m,"edge");if(index<0||index>=pdf.PageCount()||edge<128||edge>4096)throw std::runtime_error("PDF page or resolution out of range");auto page=pdf.GetPage(static_cast<uint32_t>(index));auto size=page.Size();if(!(size.Width>0&&size.Height>0&&std::isfinite(size.Width)&&std::isfinite(size.Height)))throw std::runtime_error("Invalid PDF dimensions");Data::Pdf::PdfPageRenderOptions options;const double scale=edge/(std::max)(size.Width,size.Height);options.DestinationWidth(static_cast<uint32_t>((std::max)(1.0,std::round(size.Width*scale))));options.DestinationHeight(static_cast<uint32_t>((std::max)(1.0,std::round(size.Height*scale))));options.BitmapEncoderId(Graphics::Imaging::BitmapEncoder::PngEncoderId());Storage::Streams::InMemoryRandomAccessStream stream;page.RenderToStreamAsync(stream,options).get();const auto length=stream.Size();if(length==0||length>80ull*1024*1024)throw std::runtime_error("PDF raster exceeds cache limit");Storage::Streams::DataReader reader(stream.GetInputStreamAt(0));if(reader.LoadAsync(static_cast<uint32_t>(length)).get()!=length)throw std::runtime_error("Short PDF raster");std::vector<uint8_t> data(static_cast<size_t>(length));reader.ReadBytes(data);reader.Close();stream.Close();page.Close();auto output=absolute(str(m,"output"));auto temp=output+L".pending";{FILE* f=nullptr;if(_wfopen_s(&f,temp.c_str(),L"wb")||!f)throw std::runtime_error("Cannot create PDF cache");const auto written=fwrite(data.data(),1,data.size(),f);const int closed=fclose(f);if(written!=data.size()||closed!=0){DeleteFileW(temp.c_str());throw std::runtime_error("Cannot write PDF cache");}}if(!MoveFileExW(temp.c_str(),output.c_str(),MOVEFILE_REPLACE_EXISTING|MOVEFILE_WRITE_THROUGH)){DeleteFileW(temp.c_str());throw std::runtime_error("Cannot commit PDF cache");}return V(utf8(output));}

struct ClipboardGuard { explicit ClipboardGuard(HWND hwnd){if(!OpenClipboard(hwnd))throw std::runtime_error("Clipboard is busy");}~ClipboardGuard(){CloseClipboard();} };
void clip_put(UINT format,const void* data,size_t size){HGLOBAL memory=GlobalAlloc(GMEM_MOVEABLE,size);if(!memory)throw std::runtime_error("Clipboard allocation failed");auto ptr=GlobalLock(memory);if(!ptr){GlobalFree(memory);throw std::runtime_error("Clipboard lock failed");}std::memcpy(ptr,data,size);GlobalUnlock(memory);if(!SetClipboardData(format,memory)){GlobalFree(memory);throw std::runtime_error("Clipboard write failed");}}
std::string html_clip(const std::string& html){const std::string prefix="<html><body><!--StartFragment-->",suffix="<!--EndFragment--></body></html>";const char* pattern="Version:1.0\r\nStartHTML:%010llu\r\nEndHTML:%010llu\r\nStartFragment:%010llu\r\nEndFragment:%010llu\r\n";char header[160];int n=std::snprintf(header,sizeof(header),pattern,0ull,0ull,0ull,0ull);const auto start=static_cast<unsigned long long>(n),fragment=start+prefix.size(),end=fragment+html.size();std::snprintf(header,sizeof(header),pattern,start,end+suffix.size(),fragment,end);return std::string(header)+prefix+html+suffix;}
std::string read_html_fragment(std::string data){auto offset=[&](const char* field_name)->size_t{auto p=data.find(field_name);if(p==std::string::npos||p>1024)return std::string::npos;try{return static_cast<size_t>(std::stoull(data.substr(p+strlen(field_name))));}catch(...){return std::string::npos;}};auto a=offset("StartFragment:"),b=offset("EndFragment:");if(a<=b&&b<=data.size())return data.substr(a,b-a);auto start=data.find("<!--StartFragment-->");auto end=data.find("<!--EndFragment-->");if(start!=std::string::npos&&end>=start+20&&end<=data.size())return data.substr(start+20,end-start-20);return data;}
// Clipboard-owned memory is copied while the clipboard is open. Never use
// the handle after CloseClipboard; cap encoded and decoded dimensions.
std::vector<uint8_t> clipboard_image(){
 constexpr size_t limit=64u*1024u*1024u;
 const UINT png=RegisterClipboardFormatW(L"PNG");
 if(png){if(auto h=GetClipboardData(png)){const size_t n=GlobalSize(h);if(n>0&&n<=limit){if(auto p=GlobalLock(h)){const auto* b=static_cast<const uint8_t*>(p);std::vector<uint8_t> bytes;
       auto be32=[&](size_t i){return (static_cast<uint32_t>(b[i])<<24)|(static_cast<uint32_t>(b[i+1])<<16)|(static_cast<uint32_t>(b[i+2])<<8)|b[i+3];};
       if(n>=24&&b[0]==137&&b[1]==80&&b[2]==78&&b[3]==71&&be32(16)>0&&be32(20)>0&&static_cast<uint64_t>(be32(16))*be32(20)<=16000000)bytes.assign(b,b+n);
       GlobalUnlock(h);if(!bytes.empty())return bytes;}}}}
 if(auto h=GetClipboardData(CF_DIB)){
   const size_t n=GlobalSize(h);if(n<sizeof(BITMAPINFOHEADER)||n>limit)return {};
   auto p=GlobalLock(h);if(!p)return {};
   BITMAPINFOHEADER info{};std::memcpy(&info,p,sizeof(info));
   std::vector<uint8_t> bytes;
   const int64_t height=info.biHeight<0?-static_cast<int64_t>(info.biHeight):info.biHeight;
   if(info.biSize==sizeof(BITMAPINFOHEADER)&&info.biWidth>0&&height>0&&info.biPlanes==1&&info.biCompression==BI_RGB&&(info.biBitCount==24||info.biBitCount==32)&&info.biClrUsed==0&&static_cast<int64_t>(info.biWidth)*height<=16000000){
     const size_t stride=(static_cast<size_t>(info.biWidth)*info.biBitCount+31)/32*4;
     if(stride*static_cast<size_t>(height)<=n-info.biSize){
       BITMAPFILEHEADER file{};file.bfType=0x4d42;file.bfSize=static_cast<DWORD>(sizeof(file)+n);file.bfOffBits=static_cast<DWORD>(sizeof(file)+info.biSize);
       bytes.resize(sizeof(file)+n);std::memcpy(bytes.data(),&file,sizeof(file));std::memcpy(bytes.data()+sizeof(file),p,n);
     }
   }GlobalUnlock(h);return bytes;
 }return {};
}
V clipboard(HWND hwnd,const std::string& method,const M& m){ClipboardGuard guard(hwnd);const UINT html=RegisterClipboardFormatW(L"HTML Format");if(method=="write"){auto text=wide(str(m,"text"));auto markup=str(m,"html");if(text.size()>kClipboardLimit||markup.size()>kClipboardLimit)return V(false);auto content=html_clip(markup);if(!EmptyClipboard())throw std::runtime_error("Cannot clear clipboard");clip_put(CF_UNICODETEXT,text.c_str(),(text.size()+1)*sizeof(wchar_t));clip_put(html,content.c_str(),content.size()+1);return V(true);}M data;for(auto format:{static_cast<UINT>(CF_UNICODETEXT),html}){auto handle=GetClipboardData(format);if(!handle)continue;auto length=GlobalSize(handle);if(length>kClipboardLimit*2+256)return V(M{{V("tooLarge"),V(true)}});auto ptr=GlobalLock(handle);if(!ptr)continue;if(format==CF_UNICODETEXT){auto chars=static_cast<const wchar_t*>(ptr);size_t count=0;while(count<length/sizeof(wchar_t)&&chars[count])++count;auto text=std::wstring(chars,count);GlobalUnlock(handle);data[V("text")]=V(utf8(text));}else{auto chars=static_cast<const char*>(ptr);size_t count=0;while(count<length&&chars[count])++count;auto text=std::string(chars,count);GlobalUnlock(handle);data[V("html")]=V(read_html_fragment(text));}}if(data.empty()){auto image=clipboard_image();if(!image.empty())data[V("image")]=V(std::move(image));}return V(data);}
V wifi(){HANDLE client=nullptr;DWORD version=0;if(WlanOpenHandle(2,nullptr,&version,&client)!=ERROR_SUCCESS)throw std::runtime_error("Wi-Fi status unavailable");PWLAN_INTERFACE_INFO_LIST interfaces=nullptr;auto status=WlanEnumInterfaces(client,nullptr,&interfaces);bool connected=false;if(status==ERROR_SUCCESS&&interfaces){for(DWORD i=0;i<interfaces->dwNumberOfItems;++i)if(interfaces->InterfaceInfo[i].isState==wlan_interface_state_connected)connected=true;}if(interfaces)WlanFreeMemory(interfaces);WlanCloseHandle(client,nullptr);if(status!=ERROR_SUCCESS)throw std::runtime_error("Wi-Fi status unavailable");return V(connected);}
}

struct NotesBridge::State {
 HWND window,view;flutter::FlutterView* flutter_view;std::vector<std::unique_ptr<Channel>> channels;Channel* pen=nullptr;Channel* desktop=nullptr;
 std::mutex mutex;std::condition_variable cv;bool stopping=false;std::deque<std::function<void()>> jobs,completed;std::thread worker;
 using Player=winrt::Windows::Media::Playback::MediaPlayer;std::map<std::string,Player> players;
 std::set<UINT32> active,palms;std::map<UINT32,UINT64> last_time;
 bool fullscreen=false;WINDOWPLACEMENT placement{sizeof(WINDOWPLACEMENT)};LONG_PTR style=0;HICON icon=nullptr;
 State(flutter::BinaryMessenger* messenger,HWND w,HWND v,flutter::FlutterView* fv):window(w),view(v),flutter_view(fv){
   worker=std::thread([this]{winrt::init_apartment(winrt::apartment_type::multi_threaded);for(;;){std::function<void()> job;{std::unique_lock<std::mutex> lock(mutex);cv.wait(lock,[&]{return stopping||!jobs.empty();});if(stopping)break;job=std::move(jobs.front());jobs.pop_front();}job();}for(auto& p:players){try{p.second.Close();}catch(...){}}players.clear();winrt::uninit_apartment();});
   auto add=[&](const char* name,auto handler){auto ch=std::make_unique<Channel>(messenger,name,&flutter::StandardMethodCodec::GetInstance());auto ptr=ch.get();ch->SetMethodCallHandler(handler);channels.push_back(std::move(ch));return ptr;};
   pen=add("luna/windows-pen",[](const auto&,auto r){r->NotImplemented();});
   desktop=add("luna/window",[this](const auto& call,auto r){if(call.method_name()=="toggleFullscreen"){toggle();r->Success();}else if(call.method_name()=="appearance"&&call.arguments()&&std::holds_alternative<M>(*call.arguments())){title_bar(std::get<M>(*call.arguments()));r->Success();}else r->NotImplemented();});
   add("luna/graphics",[this](const auto& call,auto r){if(call.method_name()=="read")r->Success(graphics());
     else if(call.method_name()=="wheelNotch"){
       UINT lines=0;
       if(SystemParametersInfoW(SPI_GETWHEELSCROLLLINES,0,&lines,0)&&lines>0&&lines!=WHEEL_PAGESCROLL&&lines<=1000){
         // Match the pinned Flutter Windows multiplier; the Dart router
         // normalizes by the actual event view's device-pixel ratio.
         const int multiplier=static_cast<int>(static_cast<float>(lines)*100.0/3.0);
         r->Success(V(static_cast<double>(multiplier)));
       }else{r->Success(V());}
     }else r->NotImplemented();});
   add("luna/pdf",[this](const auto& call,auto r){const auto method=call.method_name();if(method!="inspect"&&method!="renderPage"){r->NotImplemented();return;}try{auto args=std::get<M>(*call.arguments());async(std::move(r),[method,args]{return pdf_job(method,args);});}catch(const std::exception& e){r->Error("PDF",e.what());}});
   add("luna/audio",[this](const auto& call,auto r){try{auto args=std::get<M>(*call.arguments());auto method=call.method_name();async(std::move(r),[this,args,method]{return audio(method,args);});}catch(const std::exception& e){r->Error("AUDIO",e.what());}});
   add("luna/clipboard",[this](const auto& call,auto r){try{if(call.method_name()!="read"&&call.method_name()!="write"){r->NotImplemented();return;}r->Success(clipboard(window,call.method_name(),call.arguments()&&std::holds_alternative<M>(*call.arguments())?std::get<M>(*call.arguments()):M{}));}catch(const std::exception& e){r->Error("CLIPBOARD",e.what());}});
   add("luna/network",[this](const auto& call,auto r){if(call.method_name()=="wifi")async(std::move(r),[]{return wifi();});else r->NotImplemented();});
   add("luna/icon",[this](const auto& call,auto r){try{if(call.method_name()!="setIcon"){r->NotImplemented();return;}set_icon(static_cast<int>(number(*call.arguments())));r->Success();}catch(const std::exception& e){r->Error("ICON",e.what());}});
   SetWindowSubclass(view,Subclass,1,reinterpret_cast<DWORD_PTR>(this));DragAcceptFiles(view,TRUE);DragAcceptFiles(window,TRUE);
 }
 ~State(){DragAcceptFiles(view,FALSE);DragAcceptFiles(window,FALSE);RemoveWindowSubclass(view,Subclass,1);{std::lock_guard<std::mutex> lock(mutex);stopping=true;jobs.clear();}cv.notify_one();if(worker.joinable())worker.join();if(icon)DestroyIcon(icon);}
 void async(std::unique_ptr<Result> result,std::function<V()> fn){auto r=std::shared_ptr<Result>(std::move(result));{std::lock_guard<std::mutex> lock(mutex);if(jobs.size()>=32){r->Error("BUSY","Native worker queue is full");return;}jobs.emplace_back([this,r,fn=std::move(fn)]{std::function<void()> done;try{auto v=fn();done=[r,v]{r->Success(v);};}catch(const winrt::hresult_error& e){auto msg=winrt::to_string(e.message());done=[r,msg]{r->Error("WINDOWS",msg);};}catch(const std::exception& e){auto msg=std::string(e.what());done=[r,msg]{r->Error("WINDOWS",msg);};}catch(...){done=[r]{r->Error("WINDOWS","Native operation failed");};}{std::lock_guard<std::mutex> guard(mutex);if(stopping)return;completed.emplace_back(std::move(done));}PostMessageW(window,kComplete,0,0);});}cv.notify_one();}
 void drain(){std::deque<std::function<void()>> ready;{std::lock_guard<std::mutex> lock(mutex);ready.swap(completed);}for(auto& fn:ready)fn();}
 V audio(const std::string& method,const M& m){using namespace winrt::Windows;const auto id=str(m,"id");if(method=="metadata"||method=="prepare"){auto file=Storage::StorageFile::GetFileFromPathAsync(absolute(str(m,"path"))).get();auto props=file.Properties().GetMusicPropertiesAsync().get();auto duration=ms(props.Duration());if(method=="metadata")return V(duration);if(auto it=players.find(id);it!=players.end()){it->second.Close();players.erase(it);}Player player;player.AutoPlay(false);player.Source(Media::Core::MediaSource::CreateFromStorageFile(file));players.emplace(id,player);return V(duration);}auto it=players.find(id);if(method=="release"){if(it!=players.end()){it->second.Close();players.erase(it);}return V();}if(it==players.end())throw std::runtime_error("Audio is not prepared");auto& player=it->second;auto session=player.PlaybackSession();if(method=="play"){session.PlaybackRate((std::max)(.5,(std::min)(2.,num(m,"speed"))));player.Play();}else if(method=="pause")player.Pause();else if(method=="seek")session.Position(std::chrono::milliseconds(static_cast<int64_t>((std::max)(0.,num(m,"position")))));else if(method=="status")return V(M{{V("position"),V(ms(session.Position()))},{V("duration"),V(ms(session.NaturalDuration()))},{V("playing"),V(session.PlaybackState()==Media::Playback::MediaPlaybackState::Playing||session.PlaybackState()==Media::Playback::MediaPlaybackState::Buffering||session.PlaybackState()==Media::Playback::MediaPlaybackState::Opening)}});else throw std::runtime_error("Unknown audio operation");return V();}
 void title_bar(const M& m){
   HIGHCONTRASTW hc{};hc.cbSize=sizeof(hc);
   if(SystemParametersInfoW(SPI_GETHIGHCONTRAST,sizeof(hc),&hc,0)&&(hc.dwFlags&HCF_HIGHCONTRASTON)){
     const BOOL dark=FALSE;DwmSetWindowAttribute(window,20,&dark,sizeof(dark));const COLORREF reset=0xffffffff;DwmSetWindowAttribute(window,35,&reset,sizeof(reset));DwmSetWindowAttribute(window,36,&reset,sizeof(reset));return;
   }
   const auto dark=field(m,"dark");const BOOL enabled=std::holds_alternative<bool>(dark)&&std::get<bool>(dark)?TRUE:FALSE;
   if(FAILED(DwmSetWindowAttribute(window,20,&enabled,sizeof(enabled))))DwmSetWindowAttribute(window,19,&enabled,sizeof(enabled));
   const auto argb=static_cast<uint32_t>(num(m,"argb"));const COLORREF caption=RGB((argb>>16)&255,(argb>>8)&255,argb&255);
   const COLORREF text=enabled?RGB(238,238,239):RGB(32,33,36);
   DwmSetWindowAttribute(window,35,&caption,sizeof(caption));DwmSetWindowAttribute(window,36,&text,sizeof(text));
 }
 V graphics(){
   M result;
   // The embedder returns the adapter actually used by its view, not the
   // first enumerated GPU. Null does not prove software rendering.
   if(flutter_view){if(auto* adapter=flutter_view->GetGraphicsAdapter()){
     DXGI_ADAPTER_DESC desc{};
     if(SUCCEEDED(adapter->GetDesc(&desc))){result[V("adapter")]=V(utf8(desc.Description));result[V("dedicatedMiB")]=V(static_cast<int64_t>(desc.DedicatedVideoMemory/1048576));}
     IDXGIAdapter1* a1=nullptr;
     if(SUCCEEDED(adapter->QueryInterface(__uuidof(IDXGIAdapter1),reinterpret_cast<void**>(&a1)))){
       DXGI_ADAPTER_DESC1 d{};if(SUCCEEDED(a1->GetDesc1(&d)))result[V("softwareAdapter")]=V((d.Flags&DXGI_ADAPTER_FLAG_SOFTWARE)!=0);a1->Release();
     }adapter->Release();
   }}
   MONITORINFOEXW monitor{};monitor.cbSize=sizeof(monitor);
   if(GetMonitorInfoW(MonitorFromWindow(window,MONITOR_DEFAULTTONEAREST),reinterpret_cast<MONITORINFO*>(&monitor))){
     DEVMODEW mode{};mode.dmSize=sizeof(mode);
     if(EnumDisplaySettingsW(monitor.szDevice,ENUM_CURRENT_SETTINGS,&mode)&&mode.dmDisplayFrequency>1){result[V("refreshHz")]=V(static_cast<double>(mode.dmDisplayFrequency));result[V("monitor")]=V(utf8(monitor.szDevice));}
   }
   PROCESS_MEMORY_COUNTERS_EX memory{};memory.cb=sizeof(memory);
   if(GetProcessMemoryInfo(GetCurrentProcess(),reinterpret_cast<PROCESS_MEMORY_COUNTERS*>(&memory),sizeof(memory))){result[V("workingSetMiB")]=V(static_cast<double>(memory.WorkingSetSize)/1048576.);result[V("privateMiB")]=V(static_cast<double>(memory.PrivateUsage)/1048576.);}
   result[V("dpi")]=V(static_cast<int32_t>(GetDpiForWindow(window)));
   return V(result);
 }
 void toggle(){if(!fullscreen){style=GetWindowLongPtrW(window,GWL_STYLE);GetWindowPlacement(window,&placement);MONITORINFO info{sizeof(info)};GetMonitorInfoW(MonitorFromWindow(window,MONITOR_DEFAULTTONEAREST),&info);SetWindowLongPtrW(window,GWL_STYLE,style&~WS_OVERLAPPEDWINDOW);auto r=info.rcMonitor;SetWindowPos(window,HWND_TOP,r.left,r.top,r.right-r.left,r.bottom-r.top,SWP_FRAMECHANGED|SWP_NOOWNERZORDER);fullscreen=true;}else{SetWindowLongPtrW(window,GWL_STYLE,style);SetWindowPlacement(window,&placement);SetWindowPos(window,nullptr,0,0,0,0,SWP_FRAMECHANGED|SWP_NOMOVE|SWP_NOSIZE|SWP_NOZORDER|SWP_NOOWNERZORDER);fullscreen=false;}}
 void set_icon(int index){if(index<0||index>9)throw std::runtime_error("Invalid icon index");wchar_t path[32768];DWORD n=GetModuleFileNameW(nullptr,path,32768);if(n==0||n>=32768)throw std::runtime_error("Executable path unavailable");auto f=std::filesystem::path(path).parent_path()/L"icons"/(L"notes_"+std::to_wstring(index)+L".ico");auto next=static_cast<HICON>(LoadImageW(nullptr,f.c_str(),IMAGE_ICON,0,0,LR_LOADFROMFILE|LR_DEFAULTSIZE));if(!next)throw std::runtime_error("Icon could not load");SendMessageW(window,WM_SETICON,ICON_BIG,reinterpret_cast<LPARAM>(next));SendMessageW(window,WM_SETICON,ICON_SMALL,reinterpret_cast<LPARAM>(next));if(icon)DestroyIcon(icon);icon=next;}
 void drops(HDROP drop){L files;const auto count=(std::min)(DragQueryFileW(drop,0xffffffff,nullptr,0),32u);for(UINT i=0;i<count;++i){auto len=DragQueryFileW(drop,i,nullptr,0);std::wstring path(len+1,L'\0');DragQueryFileW(drop,i,path.data(),len+1);path.resize(len);files.emplace_back(utf8(path));}DragFinish(drop);if(!files.empty())desktop->InvokeMethod("filesDropped",std::make_unique<V>(files));}
 M sample(const POINTER_PEN_INFO& p,const char* phase){POINT pt=p.pointerInfo.ptPixelLocation;ScreenToClient(view,&pt);constexpr double radians=3.141592653589793/180.;const double tx=p.tiltX*radians,ty=p.tiltY*radians;return M{{V("id"),V(static_cast<int32_t>(p.pointerInfo.pointerId))},{V("phase"),V(phase)},{V("x"),V(static_cast<double>(pt.x))},{V("y"),V(static_cast<double>(pt.y))},{V("pressure"),V(static_cast<int32_t>((p.penMask&PEN_MASK_PRESSURE)?p.pressure:512))},{V("tilt"),V((std::min)(1.57079632679,std::hypot(tx,ty)))},{V("orientation"),V(std::atan2(ty,tx))},{V("inverted"),V((p.penFlags&(PEN_FLAG_INVERTED|PEN_FLAG_ERASER))!=0)}};}
 void emit(L list){if(!list.empty())pen->InvokeMethod("samples",std::make_unique<V>(std::move(list)));}
 void cancel(UINT32 id){if(active.erase(id)){last_time.erase(id);emit(L{V(M{{V("id"),V(static_cast<int32_t>(id))},{V("phase"),V("cancel")},{V("x"),V(0.)},{V("y"),V(0.)}})});}}
 void cancel_all(){auto ids=active;for(auto id:ids)cancel(id);palms.clear();}
 static LRESULT CALLBACK Subclass(HWND hwnd,UINT msg,WPARAM wp,LPARAM lp,UINT_PTR,DWORD_PTR ref){auto self=reinterpret_cast<State*>(ref);if(msg==WM_DROPFILES){self->drops(reinterpret_cast<HDROP>(wp));return 0;}if(msg==WM_KILLFOCUS||msg==WM_CANCELMODE)self->cancel_all();if(msg==WM_POINTERCAPTURECHANGED){self->cancel(GET_POINTERID_WPARAM(wp));self->palms.erase(GET_POINTERID_WPARAM(wp));}
   if(msg==WM_POINTERDOWN||msg==WM_POINTERUPDATE||msg==WM_POINTERUP){auto id=GET_POINTERID_WPARAM(wp);POINTER_INPUT_TYPE type;if(GetPointerType(id,&type)){if(type==PT_TOUCH){if(msg==WM_POINTERDOWN&&!self->active.empty())self->palms.insert(id);if(self->palms.count(id)){if(msg==WM_POINTERUP)self->palms.erase(id);return 0;}}if(type==PT_PEN){POINTER_PEN_INFO info{};if(GetPointerPenInfo(id,&info)){if(msg==WM_POINTERDOWN){self->active.insert(id);self->last_time[id]=info.pointerInfo.PerformanceCount;self->emit(L{V(self->sample(info,"down"))});return 0;}if(self->active.count(id)){if(info.pointerInfo.pointerFlags&POINTER_FLAG_CANCELED){self->cancel(id);return 0;}L list;UINT32 count=info.pointerInfo.historyCount;if(count>0&&count<=256){std::vector<POINTER_PEN_INFO> history(count);if(GetPointerPenInfoHistory(id,&count,history.data())){for(auto it=history.rbegin();it!=history.rend();++it){auto time=it->pointerInfo.PerformanceCount;if(time>self->last_time[id]&&(it->pointerInfo.pointerFlags&POINTER_FLAG_INCONTACT)){list.emplace_back(self->sample(*it,"move"));self->last_time[id]=time;}}}}if(msg==WM_POINTERUP){list.emplace_back(self->sample(info,"up"));self->active.erase(id);self->last_time.erase(id);}else if(list.empty()){list.emplace_back(self->sample(info,"move"));self->last_time[id]=info.pointerInfo.PerformanceCount;}self->emit(std::move(list));return 0;}}}}}
   // WM_POINTER consumed above is the sole ink source. Suppress promoted pen
   // mouse messages, but never suppress actual mouse input.
   if(msg>=WM_MOUSEFIRST&&msg<=WM_MOUSELAST){auto extra=static_cast<ULONG_PTR>(GetMessageExtraInfo());if((extra&0xFFFFFF80u)==0xFF515700u&&((extra&0x80u)==0||!self->active.empty()||!self->palms.empty()))return 0;}
   return DefSubclassProc(hwnd,msg,wp,lp);
 }
};
NotesBridge::NotesBridge(flutter::BinaryMessenger* messenger,HWND window,HWND view,flutter::FlutterView* fv):state_(std::make_unique<State>(messenger,window,view,fv)){}
NotesBridge::~NotesBridge()=default;
std::optional<LRESULT> NotesBridge::HandleMessage(UINT message,WPARAM wparam,LPARAM){if(message==kComplete){state_->drain();return 0;}if(message==WM_DROPFILES){state_->drops(reinterpret_cast<HDROP>(wparam));return 0;}if(message==WM_ACTIVATE&&LOWORD(wparam)==WA_INACTIVE)state_->cancel_all();return std::nullopt;}
