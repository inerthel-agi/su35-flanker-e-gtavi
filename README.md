# Sukhoi Su-35S Flanker-E for GTA VI

This Windows add-on brings the single-seat Su-35S to GTA VI with a revised cockpit, five livery slots and four visual loadouts. Spawn it as `su35` in Menyoo.

![Su-35S carrying external stores above the coastline](screenshots/flanker.png)

**[Download the scripts and compiled plugins](https://github.com/inerthel-agi/su35-flanker-e-gtavi/releases/tag/runtime-v1.0.0)** · For existing Su-35S installations only. The runtime ZIP requires the aircraft, five livery slots and external store assets. The full installer remains private.

| What you want to understand | Start here |
|---|---|
| How a menu selection changes the aircraft | [Follow a request from Menyoo to Luau](docs/how-it-works.md) |
| How the aircraft flies | [Flight settings](config/handling_su35.json) and [maneuver controller](scripts/su35_cobra_tvc.luau) |
| Which stations carry each loadout | [Rack definitions](config/stations.json) and [reload logic](scripts/payloads.luau) |
| How the menu and game communicate | [Menyoo plugin](plugins/menyoo.cpp) and [VISE bridge](plugins/bridge.cpp) |
| What setup changes and restores | [Windows interface](installer/Setup.cs) and [installation script](installer/Install-Su35.ps1) |
| How to run the [tests](tests) or compile the plugins | [Developer guide](docs/development.md) |

## Requirements

- Windows x64 with Windows PowerShell
- GTA VI build `1.0.2.1`
- VISE with Luau, VFS and Textures enabled. The tested bundle is `1.2.2`.
- Menyoo DX12 `4.3.2` with plugins enabled

## Install

### Public runtime ZIP

1. Close the game and runner. Download `Su35-Runtime-v1.0.0.zip` from the release assets and extract it outside the game folder.
2. Read [the compatibility and backup instructions](docs/runtime.md) before copying files. If you already have the complete 1.0.0 setup, the six main files are identical.
3. Merge the **contents** of `package` into the runner folder containing `vise_core.dll`. Keep your existing HUD script.

### Full installer (private)

If you have a copy of `Su35-Setup.exe`, close the game and runner first.

1. Start `Su35-Setup.exe` and click **Browse**.
2. Select the VISE runner folder containing `vise_core.dll`.
3. Click **Install Su-35S**. Wait for confirmation, then start the runner manually.

Setup adds only the Su-35S. It saves replaced files and the installation receipt in `.su35-backups` inside the runner folder. Keep that folder and the EXE for removal.

To uninstall, close the game, select the same folder and click **Uninstall Su-35S**. If other packages have since updated the shared catalog, remove them in reverse installation order first.

To verify the embedded package without installing, run this from the folder containing the EXE in PowerShell.

```powershell
.\Su35-Setup.exe --verify | Out-String
```

## Usage

Enter the aircraft and open **Menyoo → Plugins → Su-35S Loadouts**. A new aircraft starts with **Air Superiority**. Select the current profile again to refill the racks immediately.

| Profile | R-73 | R-77-1 | R-37M | Kh-31P | Wingtip pods |
|---|---:|---:|---:|---:|---:|
| Clean | 0 | 0 | 0 | 0 | 0 |
| Air Superiority | 2 | 4 | 0 | 0 | 2 |
| Interceptor | 2 | 2 | 2 | 0 | 2 |
| Full Loadout | 2 | 4 | 2 | 2 | 2 |

Each launch hides a missile on the firing side when one is available. It reappears after three seconds of simulation time. Each station has its own timer.

| Forward view | Banking over the coast |
|:---:|:---:|
| [![Front view of the Su-35S and its wing stores](screenshots/head-on.png)](screenshots/head-on.png) | [![Banking Su-35S with orange wing markings](screenshots/banking.png)](screenshots/banking.png) |

### Liveries

Open **Menyoo → Plugins → Su-35S Liveries** while seated. Changing paint preserves the selected loadout and active reload timers.

| Slot | Menu label | Texture |
|---:|---|---|
| 1 | 902 Original 4K (default) | 4K |
| 2 | 902 Original 2K | 2K |
| 3 | 01 Red \| Gray | 4K |
| 4 | 22nd IAP \| Blue 25 | 4K |
| 5 | EASA Sol-01 | 4K |

### Flight controls

Fly level with the engine running. Use the keyboard shortcut or tap Right on the D-pad.

| Maneuver | Keyboard | D-pad Right | Speed | Height above ground |
|---|---|---|---|---|
| Pugachev Cobra | Ctrl+J | Once | 45–320 m/s | Above 30 m |
| Kulbit | Ctrl+K | Twice | 35–200 m/s | At least 100 m |
| Kvochur bell | Ctrl+L | Three times | 45–200 m/s | At least 120 m |

Allow six seconds between commands. The controller checks the aircraft, speed and height before starting a maneuver.

| Above the clouds | Night flight |
|:---:|:---:|
| [![Rear view with the sun above the clouds](screenshots/sunset.png)](screenshots/sunset.png) | [![Twin afterburners above the city at night](screenshots/night-flight.png)](screenshots/night-flight.png) |

## Limitations

- The loadouts change visible stores only. The game controls ammunition, damage and guidance. Empty racks do not prevent firing.
- The cockpit instrument artwork includes a static map and illustrative flight values.
- The [public HUD script](scripts/su35_hud.luau) displays the text “Sukhoi” because the private logo artwork is omitted.
- Setup stops if it encounters an unknown Workshop catalog or incompatible vehicle files. Keep the existing files in place and check the selected folder.

## License

The aircraft uses [CC BY-NC-SA 4.0](https://creativecommons.org/licenses/by-nc-sa/4.0/) and the weapon models use [CC BY 4.0](https://creativecommons.org/licenses/by/4.0/). See [credits and modifications](CREDITS.md) and [license scope](LICENSE.md) for asset-specific terms.
