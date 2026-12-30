# Building and releasing NPC Insults to Compliments

## Quick build

Use Windows x64 and PowerShell 7.2+. For automatic compiler setup use Python 3.11+ x64 with pip. The public VISE 0.9.5 C header and a generated speech lookup are checked in. Compilation and the offline tests need no GTA VI installation.

```powershell
.\Setup.ps1 -BuildOnly
.\Setup.ps1 -BuildOnly -Zig 'D:\Tools\zig.exe'
```

The first command caches a SHA-256 pinned Zig 0.14.1 wheel under `build/`. The second is an alternative for an existing Zig 0.14.1 installation. Both produce `build/NPCInsultsToCompliments.asi` after the mock VISE host loads and tests the DLL. Keep the game running during updates.

```powershell
.\Setup.ps1 -Runner 'D:\VODKA'
.\installer\Install.ps1 -Runner 'D:\VODKA' -Check
.\Setup.ps1 -Runner 'D:\LarpMoreBetter-0.9.1'
.\installer\Install.ps1 -Runner 'D:\LarpMoreBetter-0.9.1' -Check
.\Setup.ps1 -Runner 'D:\tequila-win64'
.\installer\Install.ps1 -Runner 'D:\tequila-win64' -Check
```

Select the external root containing `vise_core.dll` and exactly one runner executable. VODKA (`vodka.exe`) needs VISE 0.9.5+. Native LMB 0.9.1 (`larp.exe`) and Tequila Native PC (`tequila.exe`) use VISE 1.1.0+. The installer excludes Tequila's `native` and LMB's `bin` subfolders.

The DLL tests use timestamp `0x6AF783D4` with mapped sizes `0x0B06D000` (VODKA), `0x0B545000` (native LMB) and `0x0B073000` (Tequila Native PC). They reject adjacent sizes and a mismatched timestamp. Installer tests simulate a locked plugin, a repeated update and a legacy `LoveNPC.asi` installation. Check that the previous copy remains intact after a failed replacement.

For an update, supply `-Update` with `-Runner`. The installer checks the runner bundle and preserves the original plugin path for hot reload, including `LoveNPC.asi`. It backs up the previous file and skips an identical installation. If both names exist it stops. The `-Check` switch verifies only the file on disk. Use VISE's per-file watcher or a targeted reload of this plugin. If neither is available keep the working version. Confirm the current PID and loaded copy, then check the new ready line and scope in `vise.log`.

## Release checklist · 发布流程

1. 在独立 NPC Insults to Compliments Git 仓库修改 `VERSION`，同步两份 README 的版本与文件名，添加 `docs/releases/v<版本>.md`。新文件需核对 `tools/release.py` 的源码清单。提交前用 `git status` 和 `git diff --cached` 核对范围。
2. 在干净的提交上运行以下命令。需要 Git、Python、PowerShell 7.2+ 和 Windows 自带的 Windows PowerShell 5.1。已有编译器可传 `-Zig`。

```powershell
.\Release.ps1
```

3. 查看 `dist/releases/v<版本>/`。将 `Release-Notes.md` 的内容用作发布正文，附件选择 Windows-x64 ZIP、source ZIP 和 `SHA256SUMS.txt`。两个包应在同一个 Release 提供。旧版本输出和本机工具都不属于附件。
4. 实机检查自由活动、任务、过场、热加载和两个快捷键。核对最终安装的版本与日志。确认发布时再将对应提交标记为 `v<版本>`。

The script reads tracked files from HEAD, checks the exact source allowlist and assembles a stable source ZIP. It extracts that ZIP, checks the coverage report and selected takes, runs the compiler and DLL tests, then builds the player ZIP. It loads the packaged ASI again and tests Windows PowerShell installation, repeated installation, backup, upgrade and rejection of a corrupt package in a temporary runner. Both archives are verified before the output directory appears. Identical re-runs are allowed. Different files for the same version are preserved and the build stops. Move an unpublished draft aside or increment VERSION.

GitHub Actions runs the same command on Windows and attaches the result to the workflow run. Download and extract the artifact before selecting the release attachments. The workflow has read-only repository permissions. It does not publish a release. A tag build verifies the tag against VERSION.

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

Review any changed counts in both test suites against the source inputs. The 0.2.5 fixtures cover 704 banks, 402 eligible voices, 677 contexts and 113,524 valid combinations. The tests simulate selection and state transitions. They cannot check the final game mix.

## Diagnostics

Search `vise.log` for `NPC Insults to Compliments`. Only `scope=free-roam` permits substitution. The script samples the mission and cutscene flags each frame. A missing result gives `scope=unavailable`. Internal population types 3–5 and a civilian bank are both required. Unknown or scripted entity types pass through.

In free roam, the script samples the current player ped on each frame. The log reports `player=male`, `player=female` or `player=unknown` when the state changes. An unavailable, invalid or nonhuman player limits the selector to neutral replies.

With Ctrl + F8 enabled, `selected` means the engine accepted the new request. `unmatched` includes normal dialogue, `special` covers direct audio or mismatched voice requests, `off` means Ctrl + F7 disabled replacement, `no-line` means no candidate, and `rejected` restores the source context and take. The version and selector guards disable the plugin for an unsupported game image or occupied hook.
