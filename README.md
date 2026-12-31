# Sukhoi Su-35S Flanker-E for GTA VI

**[Download Su35-Original-Setup.exe](https://github.com/inerthel-agi/su35-flanker-e-gtavi/releases/download/original-v1.0.0/Su35-Original-Setup.exe)** · Windows x64 · 81.2 MiB · [Release notes](https://github.com/inerthel-agi/su35-flanker-e-gtavi/releases/tag/original-v1.0.0)

The Original edition installs the Su-35S for GTA VI with a revised cockpit, the 902 paint in 4K and 2K, and four visual loadouts. You can start with a clean VISE runner. No previous Su-35 installation is required.

![Su-35S carrying external stores above the coastline](screenshots/flanker.png)

Some screenshots show additional paint schemes from the five-slot edition. The Original installer includes only 902.

## Requirements

- Windows x64 with Windows PowerShell and .NET Framework 4.x with WPF.
- GTA VI build `1.0.2.1` with the original `data.rpf`, `packs.rpf` and `levels.rpf` in the same folder.
- A separate VISE runner with `vise_core.dll` and `vise-bundle.json`. Setup was tested offline with VISE `1.2.2` and `1.2.5` with Luau, VFS and Textures enabled.
- Menyoo DX12 `4.3.2` with plugins enabled.
- A clean Workshop vehicle catalog. If you already have Workshop vehicles or a different Su-35 edition, use a separate clean runner to preserve them.

## Install

1. Close GTA VI and the runner. Save [Su35-Original-Setup.exe](https://github.com/inerthel-agi/su35-flanker-e-gtavi/releases/download/original-v1.0.0/Su35-Original-Setup.exe) outside both folders. The EXE contains the required plugins and scripts.
2. Run the EXE. In **Su-35S Original Setup**, under **VISE installation folder**, click **Browse** and choose the folder containing `vise_core.dll`.
3. Under **GTA VI 1.0.2.1 game folder**, click **Select** and choose the folder containing the three RPF archives. Setup can also use a complete Vehicle Workshop export with the original catalogs and LAZER files.
4. Click **Install Su-35S** and wait for confirmation. Setup reads the archives without modifying them, builds two catalogs and four aircraft resources locally, then checks their hashes before installation.
5. Start the runner manually. In Menyoo, spawn by model name `su35`. Enter the aircraft to select a loadout or paint.

If you already installed Original 1.0.0, you can keep flying without reinstalling. The refreshed installer also recognizes the previous installation receipt.

Keep the EXE and the runner's `.su35-original-backups` folder. Setup uses the receipt and backups to restore the prior files.

### If the button says Check Su-35S

Setup found a Su-35 in the selected runner without an Original edition receipt. **Check Su-35S** checks the aircraft files, flight profile and catalog hashes against the existing installation. This check is read-only and needs no GTA VI folder. It does not install Original or change your fleet.

For a fresh test, select a separate runner with a clean Workshop catalog. Removing only the existing aircraft folder would leave its catalog entries behind. With VODKA Continued, an empty `vodka-portable.txt` beside the test launcher keeps launcher settings separate. Confirm that the launcher points to the test runner before starting.

### Verify before installing

From the download folder, run these commands in PowerShell. Enter the game directory without quotes when prompted.

```powershell
$expected = '33d95a28ef5e7b1947cdd08157ccadc1c753cf2efbe7de69e1852584f74229df'
if ((Get-FileHash .\Su35-Original-Setup.exe -Algorithm SHA256).Hash -ne $expected) {
    throw 'Installer checksum mismatch'
}
$game = Read-Host 'GTA VI 1.0.2.1 folder'
.\Su35-Original-Setup.exe --verify $game | Out-String
if ($LASTEXITCODE -ne 0) { throw 'Verification failed' }
```

This checks the download, embedded package and all six reconstructions without installing anything.

### Uninstall

Close the game and runner. Open the same EXE, select the same VISE folder and click **Uninstall Su-35S**. Removal does not require the game archives. If setup reports changed files, keep the receipt and backups intact.

### Existing five-slot installations

The [runtime ZIP](https://github.com/inerthel-agi/su35-flanker-e-gtavi/releases/tag/runtime-v1.0.0) is for existing five-slot installations only. **Do not install that ZIP over the Original edition.** It contains different menu bindings. See the [runtime guide](docs/runtime.md) for details.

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

## Source and tests

The repository documents the five-slot runtime and shared installer design. The Original EXE uses two paint bindings and generates its game-dependent files locally. The source archives do not install the aircraft.

| What you want to understand | Start here |
|---|---|
| How a menu selection changes the aircraft | [Follow a request from Menyoo to Luau](docs/how-it-works.md) |
| How the aircraft flies | [Flight settings](config/handling_su35.json) and [maneuver controller](scripts/su35_cobra_tvc.luau) |
| Which stations carry each loadout | [Rack definitions](config/stations.json) and [reload logic](scripts/payloads.luau) |
| How the menu and game communicate | [Menyoo plugin](plugins/menyoo.cpp) and [VISE bridge](plugins/bridge.cpp) |
| What setup changes and restores | [Windows interface](installer/Setup.cs) and [installation script](installer/Install-Su35.ps1) |
| How to run the [tests](tests) or compile the plugins | [Developer guide](docs/development.md) |

## Limitations

- Installation and removal were tested offline. In-game behavior of this release has not been independently verified.
- The loadouts change visible stores only. The game controls ammunition, damage and guidance. Empty racks do not prevent firing.
- The cockpit instrument artwork includes a static map and illustrative flight values.
- The [public HUD script](scripts/su35_hud.luau) displays the text “Sukhoi” because the private logo artwork is omitted.
- Setup stops if it encounters an unknown Workshop catalog or incompatible vehicle files. Keep the existing files in place and check the selected folder.

## License

The aircraft uses [CC BY-NC-SA 4.0](https://creativecommons.org/licenses/by-nc-sa/4.0/) and the weapon models use [CC BY 4.0](https://creativecommons.org/licenses/by/4.0/). See [credits and modifications](CREDITS.md) and [license scope](LICENSE.md) for asset-specific terms.
