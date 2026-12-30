# Su-35S runtime 1.0.0 for Windows x64

This package restores the flight scripts and Menyoo plugins for an existing Su-35S installation. The six files in `package` match the full 1.0.0 installer byte for byte. Skip this package if those files already work.

## Check compatibility

Use GTA VI 1.0.2.1, VISE 1.2.2 with Luau, VFS and Textures, and Menyoo DX12 4.3.2 with plugins enabled. The runner must already have the matching `su35` model, Workshop catalog, five paint slots and external stores. Check for these paths before continuing.

- `mods/stream/vehicles/su35/`
- `mods/textures/su35/` with all five paint textures
- `mods/stream/addon/` with the seven `it_su35_*.zdr` models and their support files
- `mods/textures/su35_stores/`

If any assets are missing, stop. The ZIP cannot add the aircraft, register a new vehicle or convert another Su-35 mod.

## Install

Close the game and runner. Extract the archive to a separate folder. Open the runner folder containing `vise_core.dll`.

Back up every existing file listed below to a separate folder, preserving the paths. Record which files were absent. Leave the installer's `.su35-backups` folder untouched.

| File relative to the runner | Purpose |
|---|---|
| `scripts/su35_afterburner.luau` | Engine effects |
| `scripts/su35_cobra_tvc.luau` | Flight maneuvers |
| `scripts/su35_menyoo_liveries.luau` | Five paint selections |
| `scripts/su35_payloads.luau` | Visual loadouts and three-second rack reloads |
| `plugins/su35-stores.asi` | VISE event bridge |
| `menyooStuff/plugins/Su35Loadouts.dll` | Menyoo menus |

Merge the three folders inside `package` into the runner root. Replace only the listed files. Keep unrelated files and directories intact. Do not copy the parent `package` folder.

The separate `optional/su35_hud.luau` shows the manufacturer as text. Use it only if `scripts/su35_hud.luau` is missing and you want a text fallback. Replacing the original logo script can interfere with installer checks.

## Check and remove

Start the game yourself. Enter `su35`, open **Menyoo → Plugins** and check **Su-35S Liveries** and **Su-35S Loadouts**. Air Superiority is the default. The stores are visual and do not change ammunition or damage.

To undo the manual installation, close the game and runner. Restore the files you backed up. Remove only files that were absent before you installed this ZIP, including the optional text HUD if you added it.
