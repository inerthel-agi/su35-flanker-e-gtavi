#pragma once
#define WIN32_LEAN_AND_MEAN
#define NOMINMAX
#include <windows.h>
#include <cstdint>
#include <cstdio>
#include <cstddef>

// Prefix of the Menyoo DX12 4.3.2 C API documented in menyooStuff/plugins/README.txt.
// Only menu registration and notification are used.
using Action = void (*)(uintptr_t);
struct MenuInfo {
    uint32_t version;
    const char *name, *build, *author, *description;
};
struct MenuApi {
    uint32_t version, size;
    void (*log)(uint32_t, const char*);
    void (*notify)(const char*, const char*, const char*);
    void (*reserved[8])();
    uint32_t (*submenu)(const char*,const char*);
    uint32_t (*action)(uint32_t,const char*,const char*,Action,uintptr_t);
};
static_assert(sizeof(void*)==8 && offsetof(MenuApi,submenu)==88 && sizeof(MenuApi)==104);
constexpr const char* labels[] = {"Clean","Air Superiority","Interceptor","Full Loadout",
    "902 Original 4K", "902 Original 2K", "01 Red | Gray", "22nd IAP | Blue 25", "EASA Sol-01"};
constexpr unsigned loadouts=4, total=9;

// Each running game owns its own four auto-reset switches. No key injection,
// game state access from the overlay or persistent preference in another mod.
inline void eventName(wchar_t (&out)[96], unsigned n) {
    swprintf_s(out,L"Local\\Su35Stores.%lu.%u",GetCurrentProcessId(),n);
}
