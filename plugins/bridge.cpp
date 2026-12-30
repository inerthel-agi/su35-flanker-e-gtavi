#include "menu.hpp"
#include <vise.h>
#include <array>
#include <charconv>
#include <string_view>
#include <algorithm>
#include <iterator>
#include "models.hpp"

namespace {
const vise_host_api_v1* host=nullptr;
vise_handle_t step{},retire{},ready{};
HANDLE switches[total]{};
std::array<uint32_t,128> retiring{};
unsigned pending[2]{};
double alive=0;
vise_str_view_t view(std::string_view s) { return {s.data(),s.size()}; }

void VISE_CALL onReady(void*,vise_str_view_t,vise_str_view_t payload) {
    alive=payload.data && std::string_view(payload.data,payload.len)=="true" ? 4.0 : 0.0;
}
void VISE_CALL onRetire(void*,vise_str_view_t,vise_str_view_t payload) {
    if (!payload.data || !payload.len) return;
    double d=0;
    auto end=payload.data+payload.len;
    auto parsed=std::from_chars(payload.data,end,d);
    if (parsed.ec!=std::errc{} || parsed.ptr!=end || !(d>=1 && d<=UINT32_MAX)) return;
    const auto id=static_cast<uint32_t>(d);
    if (id!=d || std::find(retiring.begin(),retiring.end(),id)!=retiring.end()) return;
    for (auto& item:retiring) if (!item) { item=id; return; }
    if (host->log) host->log(host->ctx,VISE_LOG_WARN,view("[SU35Stores] cleanup queue full"));
}

bool invoke(uint64_t hash,vise_native_ctx_v1& ctx,uint64_t a,uint64_t b=0,uint32_t count=1) {
    ctx={};
    ctx.size=sizeof(ctx);
    ctx.arg_count=count;
    ctx.args[0]=a;
    ctx.args[1]=b;
    return host->invoke_native(host->ctx,hash,&ctx)==VISE_OK;
}

// VISE tracked creation ABI used by the local prop client in mg42/src/isolation.cpp.
// Resolve the exact ticket on the script thread even if the Luau VM was reloaded.
void collect(uint32_t& id) {
    constexpr uint64_t Result=0x5649534554525231ull, Release=0x5649534554525831ull;
    vise_native_ctx_v1 ctx{};
    if (!invoke(Result,ctx,id) || !ctx.return_count) return;
    const auto state=ctx.returns[0];
    if (!state) { id=0; return; }
    if (state==1) return;
    if (state==2) {
        if (ctx.return_count<3) return;
        alignas(16) uint64_t entity[]={ctx.returns[1],ctx.returns[2]};
        if (!invoke(Exists,ctx,entity[0],entity[1],2) || !ctx.return_count) return;
        if (ctx.returns[0]) {
            if (!invoke(GetModel,ctx,entity[0],entity[1],2) || !ctx.return_count || !ctx.returns[0]) return;
            if (std::find(std::begin(storeModels),std::end(storeModels),ctx.returns[0])==std::end(storeModels)) {
                id=0; // A foreign object is never detached, hidden or deleted.
                return;
            }
            invoke(Delete,ctx,reinterpret_cast<uintptr_t>(entity));
            return;
        }
    }
    if (invoke(Release,ctx,id) && ctx.return_count && ctx.returns[0]) id=0;
}
void VISE_CALL tick(void*,double dt) {
    for (auto& id:retiring) if (id) collect(id);
    for (unsigned group=0;group<2;group++) {
        unsigned offset=group?loadouts:0;
        unsigned count=group?total-loadouts:loadouts;
        auto result=WaitForMultipleObjects(count,switches+offset,FALSE,0);
        if (result<count) pending[group]=result+1;
        if (pending[group] && alive>0) {
            const char digit=static_cast<char>('0'+pending[group]);
            auto topic=view(group?"su35_stores:paint":"su35_stores:select");
            if (host->emit_event(host->ctx,topic,{&digit,1},VISE_EVENT_EMIT_DEFERRED)==VISE_OK)
                pending[group]=0;
        }
    }
    if (dt>0) alive=std::max(0.,alive-dt);
}
void closeBridge() {
    if (step.id) host->unregister_tick(host->ctx,step);
    if (retire.id) host->unsubscribe_event(host->ctx,retire);
    if (ready.id) host->unsubscribe_event(host->ctx,ready);
    for (auto& h:switches) if (h) { CloseHandle(h); h=nullptr; }
    step=retire=ready={};
    host=nullptr;
    pending[0]=pending[1]=0;
    alive=0;
}
}

VISE_PLUGIN_ENTRY(const vise_host_api_v1* api,vise_plugin_info_v1* info) {
    if (!info || !api || api->abi_major!=1 || api->abi_minor<3 ||
        api->size<offsetof(vise_host_api_v1,register_script) || !api->register_tick ||
        !api->unregister_tick || !api->subscribe_event || !api->unsubscribe_event ||
        !api->emit_event || !api->invoke_native) return VISE_ERR_ABI_MISMATCH;
    if (host) return VISE_ERR_ALREADY_REGISTERED;
    host=api;
    *info={sizeof(*info),1,3,view("Su-35S stores"),view("1.0.0"),view("inerthel")};
    for (unsigned i=0;i<total;i++) {
        wchar_t name[96];
        eventName(name,i+1);
        switches[i]=CreateEventW(nullptr,FALSE,FALSE,name);
        if (!switches[i]) { closeBridge(); return VISE_ERR_UNAVAILABLE; }
    }
    auto rc=host->subscribe_event(host->ctx,view("su35_stores:retire"),onRetire,nullptr,&retire);
    if (rc==VISE_OK) rc=host->subscribe_event(host->ctx,view("su35_stores:ready"),onReady,nullptr,&ready);
    if (rc==VISE_OK) rc=host->register_tick(host->ctx,tick,nullptr,&step);
    if (rc!=VISE_OK) closeBridge();
    return rc;
}
VISE_PLUGIN_SHUTDOWN(const vise_host_api_v1* api) {
    if (host && api==host) closeBridge();
}
