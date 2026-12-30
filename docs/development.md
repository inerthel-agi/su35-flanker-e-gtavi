# Working with the Su-35S source

Run commands from the repository root. The offline tests use simulated VISE events and vehicle handles. They do not start a game or write to a runner.

## Run the Luau tests

Use Python 3 and the standalone Luau interpreter on your PATH. The test environment used Luau 0.751.

```powershell
python -B tools/test.py
```

The [runner](../tools/test.py) inserts each client into its test fixture and executes a temporary Luau file. A failed assertion stops the run.

| Fixture | What it exercises |
|---|---|
| [Burner](../tests/test_burner.luau) | Afterburner effects and cleanup |
| [Cobra](../tests/test_cobra.luau) | Maneuver entry, timing and recovery at different frame rates |
| [HUD](../tests/test_hud.luau) | Manufacturer text without a sprite API |
| [Paint](../tests/test_paint.luau) | Five paint selections, invalid targets and rapid switches |
| [Payloads](../tests/test_payloads.luau) | Station visibility, reloads, vehicle changes and late object requests |

## Inspect the rack layout

Run `python -B tools/stations.py` to generate `out/su35_payloads.luau`. The generator expands [stations.json](../config/stations.json) into the marker inside [payloads.luau](../scripts/payloads.luau). A nonzero lateral offset produces left and right stations. A zero offset produces one center station.

Keep the four profiles in the same order as the labels in [menu.hpp](../plugins/menu.hpp). Profile 2 is the default. Run the tests after changing the configuration.

## Build and test the plugins

Use an x64 Native Tools Command Prompt for Visual Studio 2022 with MSVC, the Windows SDK and a VISE SDK header compatible with the 1.2.2 host. Enter the directory containing `vise.h` when prompted.

```bat
set /p "VISE_INCLUDE=VISE include directory: "
tools\plugins.cmd
```

The build produces `out/package/menyooStuff/plugins/Su35Loadouts.dll` and `out/package/plugins/su35-stores.asi`. It loads both into the [test host](../tests/test_bridge.cpp) to check menu actions, deferred delivery, retries and cleanup. The [model identifiers](../plugins/models.hpp) match the private store assets.

## Check the installer source

On Windows with the .NET Framework 4.x compiler and WPF assemblies, run the following in PowerShell.

```powershell
.\tests\check-installer.ps1
```

This parses the PowerShell script and XAML document and compiles the C# source as a library with a test hash. The default C# build selects the Su-35S. Other conditional branches belong to the shared installer interface.

The release build embeds a private package ZIP, its SHA-256 constant, a preview, credits, license text and notes. The package also provides the file manifest, compatible catalog blocks and model data required by the installation script. The public source check cannot produce an installable aircraft or verify in-game rendering.
