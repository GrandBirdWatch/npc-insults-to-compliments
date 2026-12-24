# NPC Insults to Compliments

GTA VI Story Mode · [简体中文](README.zh-CN.md) · [Release notes](docs/releases/v0.2.1.md)

> **Vice City spent $38 million on a cure for road rage.**<br>
> The mayor’s brother-in-law got $37,990,000.<br>
> That left us just enough to fix the dialogue.

You walk up the hood of a convertible and plant both feet on the windshield. The driver takes off his sunglasses, looks you dead in the eye and draws a deep breath.

You’ve lived in Vice City long enough to know what he’s about to say about your mother.

He tells you how good you look.

**Then he turns left. You keep going straight.**

---

In GTA VI free roam, this mod swaps insults, threats and screams from everyday pedestrians and drivers for compliments, thank-yous and the occasional declaration of love. Every line comes from the same NPC’s original voice bank. Road rage gets first dibs on car compliments.

The city ordinance covers language only. People can still swing at you, call the cops or floor it.

## Install

Requires Windows x64, GTA VI **1.0.2.1** story mode, [VODKA](https://github.com/skuza-oss/vodka) outside the game folder and a matching [VISE Windows runner bundle](https://github.com/letilav0/VISE/releases) **0.9.5 or later**.

1. Download **NPC-Insults-to-Compliments-0.2.1-Windows-x64.zip** from Releases. Extract the full archive outside both the game and runner folders.
2. Close GTA VI and VODKA. Run **Install NPC Insults to Compliments.cmd** and enter the folder containing `vodka.exe`.
3. Start story mode and enter free roam. Look for `NPC Insults to Compliments 0.2.1 ready` and `scope=free-roam` in the runner’s `vise.log`.

**Upgrading from LoveNPC?** Confirm the backup when prompted. The installer retires the old ASI and saves a copy. If both plugin names are present, move `LoveNPC.asi` out of `plugins` before continuing.

For manual installation, move any older version aside and copy `plugins/NPCInsultsToCompliments.asi` into VODKA’s `plugins` folder. To uninstall, close the game and runner and remove that ASI. To roll back, restore the chosen backup by removing everything after `.asi` in its filename.

## Bring back the real Vice City

| Shortcut | Function | Default |
| --- | --- | --- |
| Ctrl + F7 | Switch between friendly and original speech | Friendly |
| Ctrl + F8 | Log speech selections in `vise.log` | Off |

For updates using the same filename, **F4 → Extensions & Custom Menus → Reload Eligible Plugins** reloads all eligible plugins and resets the switches. Wait for other mods to finish what they’re doing.

## Fine print

- [677 reaction categories](Coverage.tsv) across 402 civilian voices cover road rage, insults, refusals, threats, panic, pain and pleas for mercy. Entire categories change, including milder variations.
- Replacement pauses during missions and cutscenes. Population types and voice-bank checks identify civilians. Shared voices can lead to mistakes.
- Everyday greetings and conversations generally stay intact. Unclassified lines, direct audio and rejected substitutions may still play unchanged. AI behavior, animations and facial expressions stay the same.

## Build from source

Extract **NPC-Insults-to-Compliments-0.2.1-source.zip** and run `.\Setup.ps1 -BuildOnly` in PowerShell 7.2+ with Python 3.11+ and pip. The script downloads and verifies Zig 0.14.1, builds the plugin and runs the DLL tests. Supply `-Zig 'D:\Tools\zig.exe'` for an offline build with your own Zig 0.14.1. See `docs/Development.md` in the source ZIP for packaging and diagnostics.

Unofficial single-player mod. Project code uses [GPL-3.0-only](LICENSE). See [third-party notices](THIRD_PARTY.md).
