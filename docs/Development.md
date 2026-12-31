# Building and releasing NPC Insults to Compliments

## Quick build

Use Windows x64 and PowerShell 7.2+. For automatic compiler setup use Python 3.11+ x64 with pip. The public VISE 0.9.5 C header and a generated speech lookup are checked in. Compilation and the offline tests need no GTA VI installation.

```powershell
.\Setup.ps1 -BuildOnly
.\Setup.ps1 -BuildOnly -Zig 'D:\Tools\zig.exe'
```

The first command caches a SHA-256 pinned Zig 0.14.1 wheel under `build/`. The second uses an existing compiler. Both build the active and deactivation modules and exercise them in a mock VISE host.

## Launcher selection and VISE

The 0.2.7 player installer targets GTA VI 1.0.2.1 with external VISE 1.1.0+ for Tequila Native PC and LMB, or VISE 0.9.5+ for VODKA and VODKA Continued. The expected image timestamp is `0x6AF783D4` and the mapped sizes are `0x0B073000` for Tequila, `0x0B545000` for LMB and `0x0B06D000` for VODKA. VISE checks the speech selector prologue before installing the hook.

- `setup/launcher.py` is synchronized from `gta6mod/installer/launcher.py`. Both buttons list all detected launchers and request an explicit choice and confirmation. A supplied path is only a scan hint.
- `installer/Install.ps1` checks the package, validates the chosen root, checks ownership and stages a replacement. The release tool embeds the manifest checksum. Run diagnostics from an extracted player ZIP with Windows PowerShell 5.1 and `.\installer\Install.ps1 -Action Check -Runner 'D:\Tequila'`. Both player buttons append to `Install.log` beside the BAT files. A checked `Backups` folder in that same directory holds verified previous ASIs. Scratch files stay in a per-run `Work-` directory. When the launcher is on another volume, the final atomic replacement uses a short-lived file beside the target.
- `installer/previous.sha256` includes the verified 0.2.6 binary (`f217f5f21e92632e0ca0fafdddd88f6875b0b30bd5d1d6f724d4a0545ad9fc9f`). Upgrading an existing `LoveNPC.asi` preserves its filename. A fresh install uses `NPCInsultsToCompliments.asi`. Two files, an unknown hash or a linked destination stop the operation.
- `installer/Session.ps1` distinguishes the launcher UI, the root wrapper and the actual `native\tequila.exe` process. Offline setup needs no session log. Live setup checks the image, process start, core path, bootstrap and watcher before writing. To restrict a run to an already verified game process, pass `-ExpectedProcessId` with that PID to `Install.bat`.
- A live switch needs a newer mapped generation with the packaged hash and fresh plugin and VISE receipts in the same session. On failure the installer attempts recovery from the verified backup while that session is unchanged. Retain the transcript and backup if recovery cannot be verified. Never force a global reload.
- VISE 1.2.2 can keep a plugin active after its watched file disappears. Live uninstall first switches to `src/Deactivate.cpp`, which checks the original selector bytes. The installer removes the watched file only after confirmation. Previous shadow copies may remain mapped.

## Release workflow

1. Update `VERSION`, `CHANGELOG.md` and `docs/releases/v<version>.md`. Check the source allowlist in `tools/release.py`. Both player READMEs link to the latest release. The release notes link directly to that version's Windows archive.
2. Run `.\Release.ps1 -Draft` to verify the working tree. Inspect `dist/drafts/v<version>-<source hash prefix>/`. For the official build, run `.\Release.ps1` from a clean commit and inspect `dist/releases/v<version>/`. Both commands accept `-Zig`. A different output at the same destination stops the build.
3. The script builds from the extracted source archive, runs the catalog and DLL tests, checks both packaged modules, then exercises the extracted BAT files with Windows PowerShell 5.1. Local builds use the verified 0.2.6 archive when available. Without it, tests use the known deactivation module as a stand-in for a previous file.
4. Review the actual ZIP contents and `SHA256SUMS.txt`. Use `Release-Notes.md` as the release body. Attach the Windows x64 ZIP, source ZIP and checksums to the matching tag. GitHub Actions uploads the build artifacts for review. Neither build command publishes to GitHub.

## Verification scope

`tests/installer.ps1` covers offline installs in temporary layouts for each launcher, upgrades, repeat actions, uninstall, reinstall and failure paths. A separate copy substitutes process observations and watcher timing for session tests. These fixtures cannot establish a live binding or audible playback.

The previous 0.2.6 Tequila upgrade on VISE 1.2.2 recorded a matching mapped hash, ready and reload receipts and free-roam scope. For each new build, record the current PID, original and backup hashes, new mapped path and hash, fresh receipts and other plugin hashes separately. Check speech during free roam and suppression during missions and cutscenes independently. Keep live uninstall separate from an authorized upgrade.

## Editing the catalog

- `data/Contexts.tsv` groups whole reaction IDs. Only the road group prefers car compliments. Incoming text and take numbers never decide whether a reaction is eligible.
- `data/Targets.tsv` assigns each target context to one family. `PREFERRED` in `tools/catalog.py` maps each source group to three preferred families. The generator compiles these preferences into bit masks.
- `data/Picks.tsv` holds the subtitle-reviewed allowlist for those target contexts by voice, context, one-based take, subtitle key and form of address. The generator checks each selection against the speaker’s dictionary. Review the English and Simplified Chinese replacement subtitles for each recording. Set address to `male` or `female` for an explicit form of address to the player. Use `any` for neutral speech, including “sweetie” even when localized more specifically. Check who a word refers to, especially in car compliments. Every eligible voice needs at least five distinct general responses, including at least four usable by anyone so the three-reply history cannot exhaust the pool.
- The DLL filters incompatible addresses before ranking candidates and remembers accepted selections. It skips the last three phrase IDs per voice, prefers globally fresh replies, then the mapped families and then car compliments for eligible drivers. A car compliment always has a general reply between it and the next one for that voice. Reloading clears both histories.
- `src/Catalog.inc` and `Coverage.tsv` are generated together. To change the inputs, use a local 1.0.2.1 Ped index, the matching decoded Simplified Chinese dictionaries and a folder containing your local NPC-Voices.tsv and NPC-Named.tsv. The first column of each table is a hexadecimal ID. The name table also supplies the English context name and Chinese description. Keep game data outside the repo.

```powershell
python -B -X utf8 tools/catalog.py 'D:\Local\zh' --core 'D:\Local\ped-index.bin' --named 'D:\Local\Ped-Only'
python -B -X utf8 -m unittest discover -s tests -v
.\Setup.ps1 -BuildOnly
```

Review any changed counts in both test suites against the source inputs. The catalog fixtures cover 704 banks, 402 eligible voices, 677 contexts and 113,524 valid combinations. The tests simulate selection and state transitions. They cannot check the final game mix.

## Diagnostics

Search `vise.log` for `NPC Insults to Compliments`. Only `scope=free-roam` permits substitution. The script samples the mission and cutscene flags each frame. A missing result gives `scope=unavailable`. Internal population types 3–5 and a civilian bank are both required. Unknown or scripted entity types pass through.

In free roam, the script samples the current player ped on each frame. The log reports `player=male`, `player=female` or `player=unknown` when the state changes. An unavailable, invalid or nonhuman player limits the selector to neutral replies.

With Ctrl + F8 enabled, `selected` means the engine accepted the new request. `unmatched` includes normal dialogue, `special` covers direct audio or mismatched voice requests, `off` means Ctrl + F7 disabled replacement, `no-line` means no candidate, and `rejected` restores the source context and take. The version and selector guards disable the plugin for an unsupported game image or occupied hook.
