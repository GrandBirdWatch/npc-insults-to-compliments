# LoveNPC

[简体中文](README.zh-CN.md) · [Release notes](docs/releases/v0.2.0.md) · [Reaction list](Coverage.tsv)

Climb onto a stranger’s car and the driver might compliment your ride. LoveNPC swaps angry, frightened and hostile reactions for friendly lines in GTA VI story mode. Each pedestrian or driver keeps their own voice. They can still run away, fight or call the police.

## Install on Windows x64

Use GTA VI **1.0.2.1** in story mode with [VODKA](https://github.com/skuza-oss/vodka) installed outside the game and the [VISE Windows runner bundle](https://github.com/letilav0/VISE/releases) **0.9.5 or later** for that build.

1. Download **LoveNPC-0.2.0-Windows-x64.zip** from Releases. Extract the entire folder outside the game and runner.
2. Close GTA VI and VODKA. Run **Install LoveNPC.cmd** and enter the folder containing `vodka.exe`. If updating, confirm the backup when prompted.
3. Start story mode and enter free roam. Check `vise.log` for `LoveNPC 0.2.0 ready` and `LoveNPC scope=free-roam`.

For manual installation, copy only `plugins/LoveNPC.asi` into VODKA’s `plugins` folder. Save the old file first. To uninstall, close the game and runner and remove that ASI. To roll back, rename a saved `LoveNPC.asi.*.bak` to `LoveNPC.asi` after removing the new version.

## Controls

| Shortcut | Function | Default |
| --- | --- | --- |
| Ctrl + F7 | Toggle voice replacement | On |
| Ctrl + F8 | Toggle logging in `vise.log` | Off |

After an update, **F4 → Extensions & Custom Menus → Reload Eligible Plugins** reloads all eligible plugins and resets the switches. Use it when other mods are idle.

## Scope and limitations

The catalog covers **677 reaction categories** across **402 civilian voices**. It includes road rage, insults, refusals, threats, panic, pain and pleas for mercy. Traffic reactions can draw from car compliments. The game supplies all recordings.

Mission and cutscene flags pause replacement. Population type and voice-bank checks filter speakers. These checks can miss shared voices or unusual encounters. Entire categories are changed, so a mild reply can also change. Ordinary greetings and routine conversations generally remain intact. Unclassified lines, directly bound audio and rejected selections can still play unchanged. Timing, facial expressions and AI behavior stay under game control.

## Build from source

Extract **LoveNPC-0.2.0-source.zip**. Use PowerShell 7.2+ on Windows x64 with Python 3.11+ and pip. Run `.\Setup.ps1 -BuildOnly` from the extracted folder. This installs a hash-checked Zig 0.14.1 under `build/`, compiles the plugin and runs the DLL tests. Supply `-Zig 'D:\Tools\zig.exe'` for an offline build with your own Zig 0.14.1. The checked-in catalog is sufficient. For packaging and diagnostics see `docs/Development.md` in the source ZIP.

Unofficial single-player mod. Project code uses [GPL-3.0-only](LICENSE). See [third-party notices](THIRD_PARTY.md).
