# Exercise the actual player entry points from an extracted ZIP.
param([Parameter(Mandatory)][string]$Package, [Parameter(Mandatory)][string]$Sandbox, [string]$Previous)
$ErrorActionPreference = 'Stop'
$Sandbox = (New-Item -ItemType Directory -Path (Join-Path $Sandbox ([guid]::NewGuid().ToString('N')))).FullName
. "$Package/installer/Install.ps1"
$manifest = Get-Content -LiteralPath "$Package/installer/payload.json" -Raw | ConvertFrom-Json
if (!$Previous) { $Previous = Join-Path $Package 'installer/Deactivate.asi' }
$prior = Digest $Previous
function Expect-Entry($Mode, $Runner, [string]$Failure, [string]$From = $Package) {
    $entry = Join-Path $From "$Mode.bat"
    $output = (@('M',$Runner,'Y') | & $entry -Runner $Runner --plain) -join "`n"
    if ($Failure) {
        if (!$LASTEXITCODE -or $output -notlike "*$Failure*") { throw "Expected $Failure from $Mode in $Runner. $output" }
    } elseif ($LASTEXITCODE -or $output -notmatch 'DONE') { throw "$Mode in $Runner failed. $output" }
}
function Make-Runner($root, $exe='tequila.exe') {
    $null = New-Item -ItemType Directory -Path "$root/plugins","$root/native"
    if ($exe -eq 'tequila.exe') { $null = New-Item -ItemType File -Path "$root/native/tequila.exe" }
    if ($exe -like 'larp*') { $null = New-Item -ItemType File -Path "$root/larp_runtime.dll" }
    $null = New-Item -ItemType File -Path "$root/$exe",
        "$root/xinput1_4.dll","$root/vise_core.dll","$root/plugins/other.asi"
    @{ version='1.2.2'; platform='windows-x64'; target_build='1.0.2.1' } |
        ConvertTo-Json | Set-Content -LiteralPath "$root/vise-bundle.json"
}
$env:TEMP = $env:TMP = (New-Item -ItemType Directory -Path "$Sandbox/Outside").FullName
$env:USERPROFILE = $env:TEMP
$loose = Join-Path $Sandbox 'Downloads'
$null = New-Item -ItemType Directory -Path $loose
$null = New-Item -ItemType File -Path "$loose/game_scarlett_master.exe"
$cases = @('tequila.exe','tequila.exe') + $lmb + $vodka
function Verify-Hash($path, $expected) {
    if ((Digest $path) -ne $expected) { throw "Wrong file hash at $path" }
}
for ($i = 0; $i -lt $cases.Count; $i++) {
    $case = $cases[$i]
    $root = Join-Path $loose "Runner $i"
    Make-Runner $root $case
    if ($case -in 'larp.exe','vodka.exe','vodka-continued.exe') {
        $null = New-Item -ItemType File -Path "$root/$($case.Replace('.exe','-znver5.exe'))"
    }
    if ($i -eq 0) { [IO.File]::Delete("$root/native/tequila.exe") } # Before Tequila has prepared its child
    if ($i -eq 1) { $null = New-Item -ItemType File -Path "$root/native/tequila-native.exe" }
    $dest = "$root/plugins/NPCInsultsToCompliments.asi"
    $legacy = "$root/plugins/LoveNPC.asi"
    $other = Digest "$root/plugins/other.asi"
    if ($i -eq 0) {
        $list = ('' | & "$Package/Install.bat" -Runner $root --plain) -join "`n"
        if (!$LASTEXITCODE -or !$list.Contains($root) -or $list -notmatch 'Cancelled' -or (Test-Path $dest)) {
            throw 'The supplied path bypassed launcher selection'
        }
    }
    $cancel = @('M',$root,'N') | & "$Package/Install.bat" -Runner $root --plain
    if (!$LASTEXITCODE -or !($cancel -match 'Cancelled') -or (Test-Path $dest)) { throw "Unexpected install: $cancel" }
    if ($i -eq 0 -and (Test-Path "$Package/Install.log")) { throw 'Cancellation created a log' }
    Expect-Entry Install $root
    Verify-Hash $dest $manifest.plugin
    Expect-Entry Install $root
    $cancel = @('M',$root,'') | & "$Package/Uninstall.bat" --plain
    if (!$LASTEXITCODE -or !($cancel -match 'Cancelled')) { throw "Unexpected uninstall: $cancel" }
    Verify-Hash $dest $manifest.plugin
    if (Get-ChildItem -LiteralPath "$root/plugins" -Filter '*.bak') { throw 'Repeated install made a backup' }
    Expect-Entry Uninstall $root
    Expect-Entry Uninstall $root
    if (Test-Path -LiteralPath $dest) { throw 'Uninstall left the plugin on disk' }
    Copy-Item -LiteralPath $Previous -Destination $legacy
    if ($i -eq 0) {
        $reader = [IO.File]::OpenRead($legacy)
        try { Expect-Entry Install $root 'file locked' } finally { $reader.Dispose() }
        Verify-Hash $legacy $prior
    }
    Expect-Entry Install $root
    Verify-Hash $legacy $manifest.plugin
    Verify-Hash "$Package/Backups/LoveNPC.asi.$($prior.Substring(0,16)).bak" $prior
    if ((Get-ChildItem -LiteralPath "$root/plugins" -Filter '*.bak') -or (Test-Path -LiteralPath $dest)) {
        throw 'Upgrade left backup files in the launcher or changed the watched path'
    }
    Expect-Entry Uninstall $root
    if (Test-Path -LiteralPath $legacy) { throw 'Legacy path survived uninstall' }
    Expect-Entry Install $root
    Verify-Hash $dest $manifest.plugin
    Verify-Hash "$root/plugins/other.asi" $other
    if (Get-ChildItem -LiteralPath "$root/plugins" -Filter '*.tmp') { throw 'Staging file left behind' }
    $text = Get-Content -LiteralPath "$Package/Install.log" -Encoding UTF8 -Raw
    if ($text -notmatch 'DONE  Install' -or $text -notmatch 'DONE  Uninstall' -or
        (Get-ChildItem -LiteralPath $Package -Filter 'Work-*')) { throw 'Missing local log or stale work folder' }
    Write-Host "PASS offline player entries $case"
}
$root = Join-Path $loose 'Runner 0'
Expect-Entry Install "$root/native" 'valid external VISE root'
$guard = (@('M',$root,'Y') | & "$Package/Install.bat" -Runner $root --plain -ExpectedProcessId 1234) -join "`n"
if (!$LASTEXITCODE -or $guard -notmatch 'requested game session') { throw 'Live-only request fell back to offline mode' }
$dest = "$root/plugins/NPCInsultsToCompliments.asi"
$legacy = "$root/plugins/LoveNPC.asi"
Set-Content -LiteralPath $legacy -Value 'unowned'
Expect-Entry Install $root 'Both LoveNPC filenames'
[IO.File]::Move($dest,"$dest.saved")
$unknown = Digest $legacy
Expect-Entry Install $root 'Unknown or modified plugin'
Expect-Entry Uninstall $root 'Unknown or modified plugin'
Verify-Hash $legacy $unknown
$copy = Join-Path $Sandbox 'Bad package'
Copy-Item -LiteralPath $Package -Destination $copy -Recurse
Set-Content -LiteralPath "$copy/plugins/NPCInsultsToCompliments.asi" -Value 'broken'
Expect-Entry Install $root 'Package checksum mismatch' $copy
Set-Content -LiteralPath "$copy/installer/payload.json" -Value '{}'
Expect-Entry Install $root 'manifest checksum mismatch' $copy
$junction = Join-Path $Sandbox 'Linked runner'
$null = New-Item -ItemType Junction -Path $junction -Target $root
Expect-Entry Install $junction 'valid external VISE root'
$null = New-Item -ItemType File -Path "$loose/data.rpf"
Expect-Entry Install $root 'valid external VISE root'
Expect-Entry Install (Join-Path $Sandbox 'missing') 'valid external VISE root'
Verify-Hash "$loose/data.rpf" (Digest "$loose/game_scarlett_master.exe")
Write-Host 'PASS offline conflicts, locked file, package checksum, protected game and directory links'

# Exercise the real session continuity check against recorded identities. No game process is started.
$old = [pscustomobject]@{ Key='201/400/aabb/core'; Log="this session watched plugins\n" }
Assert-SameSession $old ([pscustomobject]@{ Key=$old.Key; Log="$($old.Log)ready" })
foreach ($changed in @(
    [pscustomobject]@{ Key='202/401/aabb/core'; Log=$old.Log },
    [pscustomobject]@{ Key=$old.Key; Log='new bootstrap' },
    $null
)) {
    $rejected = $false
    try { Assert-SameSession $old $changed } catch { $rejected = $true }
    if (!$rejected) { throw 'Session change accepted' }
}
Write-Host 'PASS session continuity checks'


# Use a disposable copy for simulated process and watcher observations.
# The same BAT entry points, selection logic, file checks and session verifier run unchanged.
$simRoot = Join-Path $Sandbox 'Tequila test'
$altRoot = Join-Path $Sandbox 'Another Tequila'
Make-Runner $simRoot
Make-Runner $altRoot
$env:APPDATA = Join-Path $Sandbox 'AppData'
$env:USERPROFILE = $Sandbox
$env:LOCALAPPDATA = $env:APPDATA
$env:PSModuleAnalysisCachePath = Join-Path $Sandbox 'ModuleAnalysisCache'
$env:ProgramFiles = $Sandbox
$env:VISE_GAME_DIR = $null
$env:NPC_EXE = $null
$env:NPC_FIXTURE = $simRoot
$null = New-Item -ItemType Directory -Path "$env:APPDATA/app.tequila.launcher/logs","$simRoot/plugins/.vise-hot"
$config = "$env:APPDATA/app.tequila.launcher/launcher-config.json"
@{ paths=@{ larpExe="$simRoot\tequila.exe"; modsDir=$altRoot; gameDir="$Sandbox\Game" } } | ConvertTo-Json | Set-Content -LiteralPath $config
$start = [datetime]'2024-06-01T12:00:00Z'
$utc = $start.ToUniversalTime().ToString('o')
@("$utc  INFO tequila_pc::start: fixture",
  "$utc  INFO handed hustler2 image to vise_core_set_game_image base=0xabc000 mapped_size=0xb073000") |
    Set-Content -LiteralPath "$env:APPDATA/app.tequila.launcher/logs/tequila-native.log"
$sim = Join-Path $Sandbox 'Simulated player'
Copy-Item -LiteralPath $Package -Destination $sim -Recurse
$fixture = @'

$script:reads = 0
function Get-CimInstance {
    $script:reads++
    if ($env:NPC_STATE -eq 'offline' -or ($env:NPC_STATE -eq 'startup' -and $script:reads -le 2)) { return }
    $created = [datetime]'2024-06-01T12:00:00Z'
    $folder = $env:NPC_FIXTURE
    if ($env:NPC_EXE) {
        [pscustomobject]@{Name=$env:NPC_EXE; ExecutablePath="$folder\$env:NPC_EXE"; ProcessId=91; CreationDate=$created}
        return
    }
    [pscustomobject]@{Name='tequila.exe'; ExecutablePath="$folder\tequila.exe"; ProcessId=33; CreationDate=$created}
    if ($env:NPC_STATE -eq 'wrapper') { return }
    [pscustomobject]@{Name='tequila.exe'; ExecutablePath="$folder\native\tequila.exe"; ProcessId=91; CreationDate=$created}
}
function Get-Process([int]$Id) {
    $folder = $env:NPC_FIXTURE
    $modules = @([pscustomobject]@{ModuleName='vise_core.dll'; FileName="$folder\vise_core.dll"})
    foreach ($item in (Get-ChildItem -LiteralPath "$folder/plugins/.vise-hot" -File)) {
        $modules += [pscustomobject]@{ModuleName=$item.Name; FileName=$item.FullName}
    }
    [pscustomobject]@{
        Path=$(if ($env:NPC_EXE) { "$folder\$env:NPC_EXE" } else { "$folder\native\tequila.exe" }); Id=$Id; StartTime=[datetime]'2024-06-01T12:00:00Z'
        MainModule=[pscustomobject]@{ BaseAddress=[IntPtr]0xabc000; ModuleMemorySize=0x0B073000 }
        Modules=$modules
    }
}
function Start-Sleep([int]$Milliseconds) {
    if ($Milliseconds -ne 300) {
        Microsoft.PowerShell.Utility\Start-Sleep -Milliseconds $Milliseconds
        return
    }
    Microsoft.PowerShell.Utility\Start-Sleep -Milliseconds 50
    $folder = $env:NPC_FIXTURE
    $dest = @(Get-ChildItem -LiteralPath "$folder/plugins" -Filter '*.asi' |
        Where-Object Name -in @('LoveNPC.asi','NPCInsultsToCompliments.asi'))[0]
    if (!$dest) { throw 'Missing test plugin' }
    $off = (Digest $dest.FullName) -eq $manifest.deactivate
    if ($env:NPC_STATE -eq 'timeout' -and !$off) { return }
    $n = 1 + @(Get-ChildItem -LiteralPath "$folder/plugins/.vise-hot" -File).Count
    $shadow = "$folder/plugins/.vise-hot/$($dest.BaseName).$n.91.asi"
    [IO.File]::Copy($dest.FullName,$shadow)
    $event = if ($off) { 'stopped | stock selector restored' } else { 'ready | sample' }
    Add-Content -LiteralPath "$folder/vise.log" -Encoding UTF8 -Value @(
        "[INFO] NPC Insults to Compliments $($manifest.version) $event",
        "[INFO] reloaded plugin '$($dest.Name)'")
}
'@
[IO.File]::AppendAllText("$sim/installer/Session.ps1",$fixture)
[IO.File]::AppendAllText("$sim/setup/launcher.py","`ndef _locations(): return []`n")
function Sim-Entry($Mode,[string]$Failure) {
    $out = (@('M',$env:NPC_FIXTURE,'Y') | & "$sim/$Mode.bat" --plain) -join "`n"
    if ($Failure) {
        if (!$LASTEXITCODE -or $out -notlike "*$Failure*" -or $out -match ' DONE ') { throw "Expected $Failure. $out" }
    } elseif ($LASTEXITCODE -or $out -notmatch ' DONE ') { throw "$Mode failed. $out" }
}
$env:NPC_STATE = 'offline'
$cancel = ('' | & "$sim/Install.bat" --plain) -join "`n"
if (!$LASTEXITCODE -or !$cancel.Contains($simRoot) -or !$cancel.Contains($altRoot) -or $cancel -notmatch 'Cancelled') {
    throw "Missing launcher choices or selected without consent: $cancel"
}
@{ paths=@{ larpExe="$simRoot\tequila.exe"; modsDir="$simRoot\plugins"; gameDir="$Sandbox\Game" } } | ConvertTo-Json | Set-Content -LiteralPath $config
Sim-Entry Install
Verify-Hash "$simRoot/plugins/NPCInsultsToCompliments.asi" $manifest.plugin
Sim-Entry Uninstall
@{ paths=@{ larpExe="$simRoot\tequila.exe"; modsDir=$altRoot; gameDir="$Sandbox\Game" } } | ConvertTo-Json | Set-Content -LiteralPath $config
$env:NPC_STATE = 'startup'
Expect-Entry Install $simRoot 'session changed' $sim
$env:NPC_STATE = 'wrapper'
Sim-Entry Install 'starting'
$env:NPC_STATE = 'live'
$log = "$simRoot/vise.log"
$banner = "[INFO] vise_core bootstrap started; version=1.2.2; root=$simRoot"
Set-Content -LiteralPath $log -Encoding UTF8 -Value @($banner,"[INFO] loaded config from 'vise.ini': enable_plugin_watch=false plugins_dir='plugins'")
Sim-Entry Install 'watcher'
Set-Content -LiteralPath $log -Encoding UTF8 -Value @($banner,"[INFO] loaded config from 'vise.ini': enable_plugin_watch=true plugins_dir='plugins'")
Add-Content -LiteralPath $log -Encoding UTF8 -Value '[INFO] vise_core shutdown'
Sim-Entry Install 'watcher'
Add-Content -LiteralPath $log -Encoding UTF8 -Value $banner
Sim-Entry Install 'watcher'
Add-Content -LiteralPath $log -Encoding UTF8 -Value "[INFO] loaded config from 'vise.ini': enable_plugin_watch=true plugins_dir='plugins'"
$dest = "$simRoot/plugins/LoveNPC.asi"
$other = Digest "$simRoot/plugins/other.asi"
if ((Get-ChildItem "$simRoot/plugins" -File).Count -ne 1) { throw 'Unverified session was modified' }
# A known existing generation must stay on its original path during the upgrade.
Copy-Item -LiteralPath $Previous -Destination $dest
Copy-Item -LiteralPath $Previous -Destination "$simRoot/plugins/.vise-hot/LoveNPC.1.91.asi"
Sim-Entry Install
Verify-Hash $dest $manifest.plugin
$backup = @(Get-ChildItem -LiteralPath "$sim/Backups" -Filter "LoveNPC.asi.$($prior.Substring(0,16)).bak")
if ($backup.Count -ne 1) { throw 'Previous version not backed up' }
Verify-Hash $backup[0].FullName $prior
Sim-Entry Install
Sim-Entry Uninstall
Sim-Entry Uninstall
if ([IO.File]::Exists($dest)) { throw 'Deactivation left the watched file in place' }
Sim-Entry Install
Verify-Hash $dest $manifest.plugin
Sim-Entry Uninstall
if ((Get-ChildItem "$simRoot/plugins/.vise-hot" -File).Count -ne 5) { throw 'Unexpected switch count' }
$env:NPC_STATE = 'timeout'
Sim-Entry Install 'Previous state restored and verified'
if ([IO.File]::Exists($dest)) { throw 'Timeout left the plugin installed' }
Verify-Hash "$simRoot/plugins/other.asi" $other
if ((Get-ChildItem "$altRoot/plugins" -File).Count -ne 1) { throw 'Unrelated launcher changed' }
# Fresh live install without a pre-existing generation.
$env:NPC_STATE = 'live'
$env:NPC_FIXTURE = $altRoot
$null = New-Item -ItemType Directory -Path "$altRoot/plugins/.vise-hot"
Set-Content -LiteralPath "$altRoot/vise.log" -Encoding UTF8 -Value @(
    "[INFO] vise_core bootstrap started; version=1.2.2; root=$altRoot",
    "[INFO] loaded config from 'vise.ini': enable_plugin_watch=true plugins_dir='plugins'")
Sim-Entry Install
Verify-Hash "$altRoot/plugins/NPCInsultsToCompliments.asi" $manifest.plugin
Sim-Entry Uninstall
Write-Host 'PASS Tequila player entries with simulated watcher, old generations, timeout rollback and session changes'

foreach ($exe in ($lmb + $vodka)) {
    $env:NPC_EXE = $exe
    $root = Join-Path $Sandbox $exe
    $env:NPC_FIXTURE = $root
    Make-Runner $root $exe
    $null = New-Item -ItemType Directory -Path "$root/plugins/.vise-hot"
    $size = if ($exe -in $lmb) { 190074880 } else { 184995840 }
    Set-Content -LiteralPath "$root/vise.log" -Encoding UTF8 -Value @(
        "[INFO] vise_core bootstrap started; version=1.2.2; root=$root",
        "[INFO] loaded config from 'vise.ini': enable_plugin_watch=true plugins_dir='plugins'",
        "[INFO] matched target image: base=0xabc000 image_size=$size coff_timestamp=0x6AF783D4")
    $dest = "$root/plugins/LoveNPC.asi"
    $other = Digest "$root/plugins/other.asi"
    Copy-Item -LiteralPath $Previous -Destination $dest
    Copy-Item -LiteralPath $Previous -Destination "$root/plugins/.vise-hot/LoveNPC.1.91.asi"
    Sim-Entry Install
    Verify-Hash $dest $manifest.plugin
    $backup = @(Get-ChildItem -LiteralPath "$sim/Backups" -Filter "LoveNPC.asi.$($prior.Substring(0,16)).bak")
    if ($backup.Count -ne 1) { throw 'Missing upgrade backup' }
    Verify-Hash $backup[0].FullName $prior
    Sim-Entry Install
    Sim-Entry Uninstall
    Sim-Entry Uninstall
    Sim-Entry Install
    Verify-Hash $dest $manifest.plugin
    Sim-Entry Uninstall
    if ([IO.File]::Exists($dest)) { throw 'Unexpected watched file' }
    Verify-Hash "$root/plugins/other.asi" $other
    Write-Host "PASS simulated live entries $exe"
}
if ((Get-ChildItem -LiteralPath $env:TEMP -Force) -or
    (Get-ChildItem -LiteralPath $sim -Filter 'Work-*') -or
    (Get-ChildItem -LiteralPath $simRoot -Recurse -Filter '*.bak')) { throw 'Unexpected setup files outside the package' }
Write-Host 'PASS local log, backups and work folder cleanup'
