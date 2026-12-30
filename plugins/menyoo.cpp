#include "menu.hpp"

namespace {
decltype(MenuApi::notify) toast;
void choose(uintptr_t id) {
    if (id<1 || id>total) return;
    const unsigned begin=id<=loadouts?0:loadouts;
    const unsigned end=id<=loadouts?loadouts:total;
    HANDLE events[total]{};
    bool ok=true;
    for (unsigned i=begin;i<end;i++) {
        wchar_t name[96];
        eventName(name,i+1);
        events[i]=OpenEventW(EVENT_MODIFY_STATE,FALSE,name);
        if (!events[i]) ok=false;
    }
    if (ok) {
        for (auto h:events) if (h) ResetEvent(h);
        ok=SetEvent(events[id-1])!=0;
    }
    for (auto h:events) if (h) CloseHandle(h);
    if (toast) toast("Su-35S",labels[id-1],ok ? "Requested for your Su-35S." : "VISE loadout bridge unavailable.");
}
}
extern "C" __declspec(dllexport) int32_t menyoo_plugin_init(const MenuApi* api, MenuInfo* info) {
    if (!api || api->version<1 || api->size<sizeof(MenuApi) || !api->submenu || !api->action) return -1;
    if (info) *info={3,"Su-35S Loadouts","1.0.0","inerthel","Su-35S external stores and rearming"};
    toast=api->notify;
    auto page=api->submenu("Su-35S Loadouts","Choose a profile. Choose it again to rearm the visible racks.");
    constexpr const char* descriptions[]={
        "Remove all missiles and wingtip pods.",
        "Default | 2 R-73, 4 R-77-1 and 2 Khibiny-M pods.",
        "2 R-73, 2 R-77-1, 2 R-37M and 2 Khibiny-M pods.",
        "2 R-73, 4 R-77-1, 2 R-37M, 2 Kh-31P and 2 Khibiny-M pods."};
    for (uintptr_t i=0;i<4;i++) api->action(page,labels[i],descriptions[i],choose,i+1);
    auto paint=api->submenu("Su-35S Liveries","Choose a paint while seated in the Su-35S. Loadouts are independent.");
    for (uintptr_t i=loadouts;i<total;i++)
        api->action(paint,labels[i],"Apply this livery to the current Su-35S.",choose,i+1);
    return 0;
}
