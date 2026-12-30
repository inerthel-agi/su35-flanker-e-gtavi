#include "menu.hpp"
#include <vise.h>
#include <cassert>
#include <map>
#include <string>
#include <vector>
#include <cstring>
#include "models.hpp"

namespace {
std::vector<std::pair<Action,uintptr_t>> buttons;
std::map<std::string,vise_event_fn> events;
std::string choices,paints,notice;
vise_tick_fn run;
unsigned calls=0,deleted=0,released=0;
uint64_t state=1,model=0;
bool exists=true,fail=false;
vise_str_view_t view(const char* s) {return {s,strlen(s)};}
void send(const char* event,const char* payload) {events.at(event)(nullptr,view(event),view(payload));}
uint32_t submenu(const char* title,const char*) {
    if (!strcmp(title,"Su-35S Liveries")) return 18;
    assert(!strcmp(title,"Su-35S Loadouts"));
    return 17;
}
uint32_t action(uint32_t sub,const char* title,const char* desc,Action cb,uintptr_t data) {
    assert(sub==(data<=loadouts?17u:18u) && data==buttons.size()+1 && data<=total && cb && strlen(desc)>10);
    assert(!strcmp(title,labels[data-1]));
    buttons.emplace_back(cb,data);
    return static_cast<uint32_t>(buttons.size());
}
void click(size_t i) {buttons.at(i-1).first(buttons.at(i-1).second);}
vise_status_t VISE_CALL native(void*,uint64_t hash,vise_native_ctx_v1* ctx) {
    calls++;
    assert(ctx->size==sizeof(*ctx));
    ctx->return_count=1;
    if (hash==0x5649534554525231ull) {
        assert(ctx->args[0]==71);
        ctx->return_count=3;
        ctx->returns[0]=state;
        ctx->returns[1]=100;
        ctx->returns[2]=200;
    } else if (hash==0x5649534554525831ull) {
        assert(ctx->args[0]==71 && !exists);
        ctx->returns[0]=1;
        released++;
    } else if (hash==GetModel || hash==Exists) {
        assert(ctx->arg_count==2 && ctx->args[0]==100 && ctx->args[1]==200);
        ctx->returns[0]=hash==GetModel?model:uint64_t(exists);
    } else {
        assert(hash==Delete && exists && model==storeModels[0]);
        auto h=reinterpret_cast<uint64_t*>(ctx->args[0]);
        assert(h[0]==100 && h[1]==200);
        deleted++;
        exists=false;
    }
    return VISE_OK;
}
template<class F> F symbol(HMODULE module,const char* name) {
    auto entry=GetProcAddress(module,name);
    assert(entry);
    F f;
    static_assert(sizeof(f)==sizeof(entry));
    memcpy(&f,&entry,sizeof(f));
    return f;
}
}

int main() {
    HMODULE bridge=LoadLibraryW(L"package\\plugins\\su35-stores.asi");
    HMODULE menu=LoadLibraryW(L"package\\menyooStuff\\plugins\\Su35Loadouts.dll");
    assert(bridge && menu);
    auto init=symbol<vise_plugin_entry_fn>(bridge,"vise_plugin_init");
    auto stop=symbol<vise_plugin_shutdown_fn>(bridge,"vise_plugin_shutdown");
    auto open=symbol<int32_t(*)(const MenuApi*,MenuInfo*)>(menu,"menyoo_plugin_init");
    MenuApi a{};
    MenuInfo m{};
    a.version=5;
    a.size=sizeof(a);
    a.submenu=submenu;
    a.action=action;
    a.notify=[](const char*,const char*,const char* body){notice=body;};
    assert(open(nullptr,&m)!=0);
    assert(open(&a,&m)==0 && m.version==3 && buttons.size()==total);
    click(2);
    assert(notice.find("unavailable")!=std::string::npos);
    vise_host_api_v1 h{};
    vise_plugin_info_v1 info{};
    assert(init(&h,&info)==VISE_ERR_ABI_MISMATCH);
    h.size=sizeof(h);
    h.abi_major=1;
    h.abi_minor=3;
    h.invoke_native=native;
    h.subscribe_event=[](void*,vise_str_view_t n,vise_event_fn fn,void*,vise_handle_t* id){
        events[std::string(n.data,n.len)]=fn;
        *id={static_cast<uint32_t>(events.size()),1};
        return VISE_OK;
    };
    h.unsubscribe_event=[](void*,vise_handle_t){return VISE_OK;};
    h.register_tick=[](void*,vise_tick_fn fn,void*,vise_handle_t* id){
        run=fn; *id={3,1};return VISE_OK;
    };
    h.unregister_tick=[](void*,vise_handle_t){run=nullptr;return VISE_OK;};
    h.emit_event=[](void*,vise_str_view_t name,vise_str_view_t payload,uint32_t flags){
        std::string topic(name.data,name.len);
        assert((topic=="su35_stores:select" || topic=="su35_stores:paint") && flags==VISE_EVENT_EMIT_DEFERRED);
        assert(payload.len==1);
        if (fail) return VISE_ERR_UNAVAILABLE;
        (topic=="su35_stores:paint"?paints:choices)+=payload.data[0];
        return VISE_OK;
    };
    assert(init(&h,&info)==VISE_OK);
    click(1);run(nullptr,.016);
    assert(choices.empty());
    send("su35_stores:ready","true");
    run(nullptr,.016);
    for (unsigned i=2;i<=4;i++) {click(i);run(nullptr,.016);}
    assert(choices=="1234");
    click(2);click(3);click(2);run(nullptr,.016);
    assert(choices=="12342");
    fail=true;click(4);run(nullptr,.016);fail=false;
    run(nullptr,.016);
    assert(choices=="123424" && notice.find("Requested")!=std::string::npos);
    for (size_t i=5;i<=9;i++) {click(i);run(nullptr,.016);}
    click(9);click(7);click(4);run(nullptr,.016);
    assert(paints=="123453" && choices=="1234244");
    send("su35_stores:retire","0");
    send("su35_stores:retire","71.2");
    run(nullptr,.01);
    assert(!calls);
    send("su35_stores:retire","71.0");
    send("su35_stores:retire","71");
    run(nullptr,.01);assert(calls==1 && !deleted);
    state=2;model=123;run(nullptr,.01);
    assert(!deleted && !released);
    send("su35_stores:retire","71");
    model=storeModels[0];run(nullptr,.01);
    assert(deleted==1 && !released);
    run(nullptr,.01);
    assert(released==1);
    stop(&h);
    assert(!run);
    click(1);
    assert(notice.find("unavailable")!=std::string::npos);
    FreeLibrary(menu);
    FreeLibrary(bridge);
    puts("PASS native plugins, four profiles and five paints, deferred handoff, retry, late prop deletion, ownership and unload");
}
