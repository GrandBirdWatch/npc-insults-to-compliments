# NPC Insults to Compliments

GTA VI Story Mode · [简体中文](README.zh-CN.md) · [Releases](https://github.com/GrandBirdWatch/npc-insults-to-compliments/releases) · [Release notes](docs/releases/v0.2.4.md)

> **“Nice car. You’ve got great taste.”**
>
> — The guy you just pulled out of it

In GTA VI free roam, pedestrians and drivers who’d normally curse you out might compliment you, thank you or tell you they love you. They keep their original voices. They can still chase you down and kick your ass.

<img src="thankyou!.jpg" alt="A player kicks the front of a convertible. The tourist replies, “Wait, really? Thank you!”" width="560">

## Install

Requires Windows x64, GTA VI **1.0.2.1** story mode, [VODKA](https://github.com/skuza-oss/vodka) outside the game folder and a matching [VISE Windows runner bundle](https://github.com/letilav0/VISE/releases) **0.9.5 or later**.

1. Download **NPC-Insults-to-Compliments-0.2.4-Windows-x64.zip** from [Releases](https://github.com/GrandBirdWatch/npc-insults-to-compliments/releases) or find it inside the latest successful [Actions build](https://github.com/GrandBirdWatch/npc-insults-to-compliments/actions/workflows/checks.yml). Extract the full Windows ZIP outside both the game and runner folders.
2. With the game running, open **Install NPC Insults to Compliments.cmd**. Enter the folder containing `vodka.exe` and confirm the backup if prompted. Updates keep the current plugin filename, including `LoveNPC.asi` for older installations.
3. When other mods are idle, use **F4 → Extensions & Custom Menus → Reload Eligible Plugins**. This reloads all eligible plugins and resets the switches and recent replies.
4. Check the new entries in `vise.log` for `NPC Insults to Compliments 0.2.4 ready` and `scope=free-roam`. The installer checks only the file on disk.

Keep one active ASI. To roll back, rename the current file with a .bak suffix, restore the previous backup under the original filename, hot reload and check the log.

## Controls

| Shortcut | Function | Default |
| --- | --- | --- |
| Ctrl + F7 | Switch between friendly and original speech | Friendly |
| Ctrl + F8 | Log speech selections in `vise.log` | Off |

## How replies are selected

The original reaction category determines which families of replies get priority. Subtitle review applies only to replacement recordings from the same voice.

| Reaction | Preferred replies |
| --- | --- |
| Road rage and traffic | Car compliments, praise, thanks |
| Insults and retorts | Affection, praise, thanks |
| Refusals and protests | Affection, greetings, offers of help |
| Street complaints | Praise, greetings, encouragement |
| Fear, pain and pleading | Thanks, reassurance, encouragement |
| Taunts and threats | Affection, praise, agreement |

Replies follow the character you control. You’ll hear “mami” only when playing a woman and “papi” only when playing a man. “Sweetie” works for both. While the player character is unavailable, only neutral replies can play.

Each voice has at least four neutral replies outside traffic compliments. Selection skips its last three replies and prefers wording other speakers haven't just used. A driver never gets two car compliments in a row. If preferred families run out of fresh lines, another friendly reply from that voice fills in.

## What changes

- [677 reaction categories](Coverage.tsv) across 402 civilian voices cover road rage, insults, refusals, threats, panic, pain and pleas for mercy. Entire categories change, including milder variations.
- Replacement pauses during missions and cutscenes. Population types and voice-bank checks identify civilians. Shared voices can lead to mistakes.
- Everyday greetings and conversations generally stay intact. Unclassified lines, direct audio and rejected substitutions may still play unchanged. AI behavior, animations and facial expressions stay the same.

## Build from source

Extract **NPC-Insults-to-Compliments-0.2.4-source.zip** and run `.\Setup.ps1 -BuildOnly` in PowerShell 7.2+ with Python 3.11+ and pip. The script downloads and verifies Zig 0.14.1, builds the plugin and runs the DLL tests. Supply `-Zig 'D:\Tools\zig.exe'` for an offline build with your own Zig 0.14.1. See `docs/Development.md` in the source ZIP for packaging and diagnostics.

Unofficial single-player mod. Project code uses [GPL-3.0-only](LICENSE). See [third-party notices](THIRD_PARTY.md).
