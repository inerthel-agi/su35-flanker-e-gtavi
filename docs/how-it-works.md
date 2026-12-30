# How the Su-35S works

## From a menu click to the aircraft

Suppose you are flying with **Air Superiority** and select **Interceptor**. Four parts of the mod handle that change.

```mermaid
flowchart TD
    A["Menyoo · Interceptor"] --> B["Su35Loadouts.dll · button 3"]
    B --> C["Windows event for this game process"]
    C --> D["su35-stores.asi · VISE bridge"]
    D -->|su35_stores:select| E["Loadout script"]
    D -->|su35_stores:paint| F["Livery script"]
    E --> G["External stores on the occupied Su-35S"]
    F --> H["Selected paint on the same aircraft"]
```

1. [menyoo.cpp](../plugins/menyoo.cpp) registers four loadout buttons and five paint buttons. The third loadout button signals a Windows event named using the current process ID.
2. [bridge.cpp](../plugins/bridge.cpp) checks the switches on each tick. It holds the latest request for each group until the client signals readiness. It then sends the profile number through VISE.
3. [payloads.luau](../scripts/payloads.luau) checks the occupied vehicle and resolves profile 3 against the [station configuration](../config/stations.json). The two mid-wing R-77-1 positions drop out and two R-37M positions under the fuselage become active.
4. The client tracks requests for each visible object. If a request finishes after the pilot changes aircraft, the cleanup path retires the obsolete prop.

### What happens after a launch?

The client observes missile launches in the game. A launch hides an available store on the firing side. The three-second timer belongs to that station, so a second shot one second later also returns one second later. Selecting the profile again restores the racks immediately.

The [paint client](../scripts/su35_menyoo_liveries.luau) handles both the dedicated paint menu and the standard livery aliases. It checks the vehicle and mod kit before applying a paint. A paint request leaves the loadout timers alone.

## Flight and display

The [handling configuration](../config/handling_su35.json) supplies values for the aircraft export. Editing this JSON does not change an installed aircraft. The [maneuver controller](../scripts/su35_cobra_tvc.luau) runs during flight and handles keyboard and controller input, entry conditions and recovery. The [afterburner client](../scripts/su35_afterburner.luau) handles the engine effect separately.

The [HUD client](../scripts/su35_hud.luau) sets the manufacturer label. The private build can replace it with four sprite tiles. The source version keeps the text fallback and omits the encoded artwork.

## Installation and removal

The [WPF window](../installer/Setup.xaml) calls [Setup.cs](../installer/Setup.cs). The executable verifies the embedded archive, extracts it into a temporary directory and runs [Install-Su35.ps1](../installer/Install-Su35.ps1).

The script checks file hashes and matches the four shared Workshop files against known catalogs. For a supported combination it reconstructs the matching catalog, checks its hash, preserves existing vehicle files and adds missing Menyoo entries. Unknown or modified catalogs stop the operation.

The installation receipt records what changed. Setup checks the installed hashes before restoring previous files. If a later package owns the current shared catalog, uninstall that package first. Deleting the receipt or manually replacing a shared file breaks this recovery path.
