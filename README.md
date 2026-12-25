# NPC Insults to Compliments

GTA VI Story Mode · [简体中文](README.zh-CN.md) · [Releases](https://github.com/GrandBirdWatch/npc-insults-to-compliments/releases) · [Release notes](docs/releases/v0.2.1.md)

> **“Nice car. You’ve got great taste.”**
>
> — The guy you just pulled out of it

In GTA VI free roam, pedestrians and drivers who’d normally curse you out might compliment you, thank you or tell you they love you. They keep their original voices. They can still chase you down and kick your ass.

<img src="thankyou!.jpg" alt="A player kicks the front of a convertible. The tourist replies, “Wait, really? Thank you!”" width="560">

## Install

Requires Windows x64, GTA VI **1.0.2.1** story mode, [VODKA](https://github.com/skuza-oss/vodka) outside the game folder and a matching [VISE Windows runner bundle](https://github.com/letilav0/VISE/releases) **0.9.5 or later**.

1. Download **NPC-Insults-to-Compliments-0.2.1-Windows-x64.zip** from [Releases](https://github.com/GrandBirdWatch/npc-insults-to-compliments/releases) or find it inside the latest successful [Actions build](https://github.com/GrandBirdWatch/npc-insults-to-compliments/actions/workflows/checks.yml). Extract the full Windows ZIP outside both the game and runner folders.
2. Close GTA VI and VODKA. Run **Install NPC Insults to Compliments.cmd** and enter the folder containing `vodka.exe`.
3. Start story mode and enter free roam. Look for `NPC Insults to Compliments 0.2.1 ready` and `scope=free-roam` in the runner’s `vise.log`.

**Upgrading from LoveNPC?** Confirm the backup when prompted. The installer retires the old ASI and saves a copy. If both plugin names are present, move `LoveNPC.asi` out of `plugins` before continuing.

For manual installation, move any older version aside and copy `plugins/NPCInsultsToCompliments.asi` into VODKA’s `plugins` folder. To uninstall, close the game and runner and remove that ASI. To roll back, restore the chosen backup by removing everything after `.asi` in its filename.

## Controls

| Shortcut | Function | Default |
| --- | --- | --- |
| Ctrl + F7 | Switch between friendly and original speech | Friendly |
| Ctrl + F8 | Log speech selections in `vise.log` | Off |

For updates using the same filename, **F4 → Extensions & Custom Menus → Reload Eligible Plugins** reloads all eligible plugins and resets the switches. Wait for other mods to finish what they’re doing.

## What changes

- [677 reaction categories](Coverage.tsv) across 402 civilian voices cover road rage, insults, refusals, threats, panic, pain and pleas for mercy. Entire categories change, including milder variations.
- Replacement pauses during missions and cutscenes. Population types and voice-bank checks identify civilians. Shared voices can lead to mistakes.
- Everyday greetings and conversations generally stay intact. Unclassified lines, direct audio and rejected substitutions may still play unchanged. AI behavior, animations and facial expressions stay the same.

## Build from source

Extract **NPC-Insults-to-Compliments-0.2.1-source.zip** and run `.\Setup.ps1 -BuildOnly` in PowerShell 7.2+ with Python 3.11+ and pip. The script downloads and verifies Zig 0.14.1, builds the plugin and runs the DLL tests. Supply `-Zig 'D:\Tools\zig.exe'` for an offline build with your own Zig 0.14.1. See `docs/Development.md` in the source ZIP for packaging and diagnostics.

Unofficial single-player mod. Project code uses [GPL-3.0-only](LICENSE). See [third-party notices](THIRD_PARTY.md).
