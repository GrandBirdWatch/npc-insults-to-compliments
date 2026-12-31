#requires -Version 5.1
[CmdletBinding()]
param(
    [ValidateSet('Install','Uninstall','Check')][string]$Action = 'Install',
    [string]$Runner,
    [string]$Work,
    [int]$ExpectedProcessId = 0
)
$ErrorActionPreference = 'Stop'
. "$PSScriptRoot/Console.ps1"
. "$PSScriptRoot/Session.ps1"
$package = Split-Path -Parent $PSScriptRoot
$initial = $null
$tequila = 'tequila.exe'
$lmb = @('larp.exe','larp-znver5.exe')
$vodka = @('vodka.exe','vodka-znver5.exe','vodka-continued.exe','vodka-continued-znver5.exe')
$executables = @($tequila) + $lmb + $vodka
$images = $executables + @('tequila-native.exe','vodka-native.exe','game_scarlett_master.exe','GTA6.exe')
$names = @('NPCInsultsToCompliments.asi','LoveNPC.asi')

function Get-PlainItem([string]$Path, [switch]$Directory, [switch]$Optional) {
    try { $item = Get-Item -LiteralPath $Path -Force -ErrorAction Stop }
    catch [System.Management.Automation.ItemNotFoundException] { if ($Optional) { return }; throw }
    if ($item.PSIsContainer -ne $Directory.IsPresent -or
        ($item.Attributes -band [IO.FileAttributes]::ReparsePoint) -or $item.LinkType) {
        throw "Expected a regular, unlinked path at $Path."
    }
    $item
}
function Get-Directory([string]$Path) {
    $item = Get-PlainItem ([IO.Path]::GetFullPath($Path)) -Directory
    for ($d = $item; $d; $d = $d.Parent) {
        if ($d.Attributes -band [IO.FileAttributes]::ReparsePoint) { throw "Refusing linked directory $d." }
    }
    $item
}
function Digest([string]$Path) {
    $file = Get-PlainItem $Path
    $stream = [IO.File]::OpenRead($file.FullName)
    try {
        $sha = [Security.Cryptography.SHA256]::Create()
        try { [BitConverter]::ToString($sha.ComputeHash($stream)).Replace('-','') }
        finally { $sha.Dispose() }
    } finally { $stream.Dispose() }
}
function SameOrBelow([string]$Path, [string]$BasePath) {
    $base = $BasePath.TrimEnd('\','/')
    $Path.TrimEnd('\','/') -ieq $base -or $Path.StartsWith("$base\", [StringComparison]::OrdinalIgnoreCase)
}
function Read-Config([string]$File) {
    if (!(Test-Path -LiteralPath $File -PathType Leaf)) { return }
    (Get-Content -LiteralPath $File -Raw -Encoding UTF8 | ConvertFrom-Json).paths
}
function Get-LauncherConfig {
    foreach ($folder in 'app.tequila.launcher','app.skuza.vodka','app.skuza.vodka-continued','app.larp.launcher') {
        try { Read-Config (Join-Path $env:APPDATA "$folder/launcher-config.json") }
        catch { throw "Cannot read $folder configuration. Check launcher settings and permissions." }
    }
}
function Protect-Game([string]$Path) {
    $folder = Get-Directory $Path
    foreach ($config in (Get-LauncherConfig)) {
        if ($config.gameDir -and [IO.Path]::IsPathRooted($config.gameDir) -and
            (SameOrBelow $folder.FullName ([IO.Path]::GetFullPath($config.gameDir)))) {
            throw 'The configured original game directory is read-only. Choose an external VISE folder.'
        }
    }
    foreach ($variable in @('VISE_GAME_DIR','LARP_GAME_DIR')) {
        $game = [Environment]::GetEnvironmentVariable($variable)
        if ($game -and [IO.Path]::IsPathRooted($game) -and
            (SameOrBelow $folder.FullName ([IO.Path]::GetFullPath($game)))) {
            throw 'The configured original game directory is read-only. Choose an external VISE folder.'
        }
    }
    for ($d = $folder; $d; $d = $d.Parent) {
        $title = [IO.File]::Exists((Join-Path $d.FullName 'game_scarlett_master.exe'))
        $common = [IO.File]::Exists((Join-Path $d.FullName 'common.rpf'))
        $data = [IO.File]::Exists((Join-Path $d.FullName 'data.rpf'))
        $audio = [IO.File]::Exists((Join-Path $d.FullName 'audio.rpf'))
        if (($title -and ($d.FullName -eq $folder.FullName -or $common -or $data -or $audio)) -or
            ($common -and $data) -or $audio -or ($data -and [IO.Directory]::Exists((Join-Path $d.FullName 'data/ttdb')))) {
            throw 'The original game directory is read-only. Choose an external VISE folder.'
        }
    }
}
function Get-Runner([string]$Path) {
    $folder = Get-Directory $Path
    $root = $folder.FullName
    Protect-Game $root
    if ($folder.Name -in @('bin','native') -and $folder.Parent -and
        @($executables | Where-Object { [IO.File]::Exists((Join-Path $folder.Parent.FullName $_)) }).Count) {
        throw 'Choose the external VISE root above bin or native.'
    }
    $variants = @($executables | Where-Object { Get-PlainItem (Join-Path $root $_) -Optional })
    $families = @($variants | ForEach-Object {
        if ($_ -eq $tequila) { 'Tequila' } elseif ($_ -in $lmb) { 'LMB' } else { 'VODKA' }
    } | Select-Object -Unique)
    if ($families.Count -ne 1) { throw "Expected one supported runner family at $root." }
    if ($families[0] -eq 'Tequila') {
        $native = Get-PlainItem (Join-Path $root 'native') -Directory -Optional
        if ($native) { $null = Get-PlainItem (Join-Path $root 'native\tequila.exe') -Optional }
    }
    $required = @('vise_core.dll','vise-bundle.json')
    if ($families[0] -ne 'VODKA') { $required += 'xinput1_4.dll' }
    if ($families[0] -eq 'LMB') { $required += 'larp_runtime.dll' }
    foreach ($file in $required) { $null = Get-PlainItem (Join-Path $root $file) }
    $bundle = Get-Content -LiteralPath (Join-Path $root 'vise-bundle.json') -Raw -Encoding UTF8 | ConvertFrom-Json
    $min = if ($families[0] -eq 'VODKA') { [version]'0.9.5' } else { [version]'1.1.0' }
    if ($bundle.target_build -ne '1.0.2.1' -or $bundle.platform -ne 'windows-x64' -or
        [version]$bundle.version -lt $min) {
        throw "Expected VISE $min or later for Windows x64 and GTA VI 1.0.2.1."
    }
    $plugins = Get-PlainItem (Join-Path $root 'plugins') -Directory -Optional
    if ($plugins) { $null = Get-PlainItem (Join-Path $plugins.FullName '.vise-hot') -Directory -Optional }
    [pscustomobject]@{
        Label = if ($families[0] -eq 'Tequila') { 'Tequila Native PC' }
                elseif ($variants -like 'vodka-continued*') { 'VODKA Continued' } else { $families[0] }
        Root = $root; Family = $families[0]; Version = [string]$bundle.version
        Plugins = Join-Path $root 'plugins'; PluginsPresent = $null -ne $plugins
    }
}
function Get-OwnedFiles($Target) {
    foreach ($name in $names) {
        $file = Get-PlainItem (Join-Path $Target.Plugins $name) -Optional
        if ($file) { $file }
    }
}
function Put-Plugin($Target, [string]$Path, [string]$Source, [string]$Hash, [string]$OldHash, $Before,
                    [string]$Backup) {
    # A replacement must be on the same volume as the watched ASI.
    $stageRoot = if ([IO.Path]::GetPathRoot($Work) -eq [IO.Path]::GetPathRoot($Path)) { $Work } else { $Target.Plugins }
    $null = Get-Directory $stageRoot
    $stage = Join-Path $stageRoot "LoveNPC-$([guid]::NewGuid().ToString('N')).tmp"
    try {
        $null = Get-Directory $Target.Plugins
        $null = Get-PlainItem (Join-Path $Target.Plugins '.vise-hot') -Directory -Optional
        Assert-SameSession $Before (Get-Binding $Target)
        [IO.File]::Copy($Source, $stage)
        [IO.File]::SetLastWriteTimeUtc($stage, [DateTime]::UtcNow)
        if ((Digest $stage) -ne $Hash) { throw 'Staged plugin checksum mismatch. Extract a fresh ZIP.' }
        $present = Get-PlainItem $Path -Optional
        if ($OldHash -and $present -and (Digest $Path) -eq $OldHash) {
            $folder = Join-Path $package 'Backups'
            $null = Get-Directory $package
            if (!(Get-PlainItem $folder -Directory -Optional)) { $null = [IO.Directory]::CreateDirectory($folder) }
            $null = Get-Directory $folder
            if (!(Get-PlainItem $Backup -Optional)) { [IO.File]::Copy($Path, $Backup) }
            if ((Digest $Backup) -ne $OldHash) { throw "The previous file could not be verified at $Backup." }
            Write-Host "Previous plugin backed up to $Backup"
        }
        foreach ($delay in @(200, 500, 1000, 0)) {
            $current = Get-Binding $Target
            Assert-SameSession $Before $current
            if ($current.Generation.Path -ne $Before.Generation.Path) { throw 'The mapped plugin changed before replacement.' }
            $present = Get-PlainItem $Path -Optional
            if (($OldHash -and (!$present -or (Digest $Path) -ne $OldHash)) -or (!$OldHash -and $present) -or
                @(Get-OwnedFiles $Target | Where-Object FullName -ne $Path).Count) {
                throw 'The destination changed during preparation. Existing files were preserved.'
            }
            $null = Get-Runner $Target.Root
            $null = Get-Directory $Target.Plugins
            $null = Get-PlainItem (Join-Path $Target.Plugins '.vise-hot') -Directory -Optional
            try {
                if ($OldHash) { [IO.File]::Replace($stage, $Path, [NullString]::Value) }
                else { [IO.File]::Move($stage, $Path) }
                break
            } catch {
                $cause = $_.Exception.InnerException
                if (!$cause -or ($cause.HResult -band 0xffff) -notin @(32, 33, 1175) -or
                    !(Get-PlainItem $stage -Optional) -or (Digest $stage) -ne $Hash) { throw }
                if (!$delay) { throw "Windows still has the plugin file locked. Release any file viewer or antivirus scan and retry. $($cause.Message)" }
                Start-Sleep -Milliseconds $delay
            }
        }
        if ((Digest $Path) -ne $Hash) { throw 'Installed plugin checksum mismatch.' }
    } finally {
        $pending = Get-PlainItem $stage -Optional
        if ($pending -and (Digest $stage) -eq $Hash) { [IO.File]::Delete($stage) }
    }
}
function Remove-Plugin($Target, [string]$Path, [string]$Hash, $Before) {
    $null = Get-Directory $Target.Plugins
    $current = Get-Binding $Target
    Assert-SameSession $Before $current
    if ($current.Generation.Path -ne $Before.Generation.Path -or (Digest $Path) -ne $Hash) {
        throw 'The plugin changed before removal. Existing files were preserved.'
    }
    $null = Get-Runner $Target.Root
    # Transfer the verified file out of the watched extension before cleanup.
    $retired = "$Path.$([guid]::NewGuid().ToString('N')).removed"
    [IO.File]::Move($Path,$retired)
    try {
        if ((Digest $retired) -ne $Hash -or (Get-PlainItem $Path -Optional)) {
            throw 'Removal could not be verified.'
        }
        Assert-SameSession $Before (Get-Binding $Target)
        [IO.File]::Delete($retired)
    } catch {
        throw "Removal interrupted. File retained at $retired. Check the session before retrying. $($_.Exception.Message)"
    }
}
function Invoke-Setup($Target, $Manifest) {
    $root = $Target.Root
    $before = Get-Binding $Target
    if ($ExpectedProcessId -and (!$before -or $before.Pid -ne $ExpectedProcessId)) {
        throw 'The requested game session is no longer active. No plugin was changed.'
    }
    $files = @(Get-OwnedFiles $Target)
    if ($files.Count -gt 1) { throw 'Both LoveNPC filenames are present. Contact support with the installer log.' }
    $file = $files | Select-Object -First 1
    $name = if ($file) { $file.Name } elseif ($before.Generation) { $before.Generation.Name } else { $names[0] }
    $path = Join-Path $Target.Plugins $name
    $old = if ($file) { Digest $path }
    $owned = @($Manifest.previous) + @($Manifest.plugin,$Manifest.deactivate)
    if ($old -and $old -notin $owned) { throw "Unknown or modified plugin at $path. Existing files were preserved." }
    if ($before.Generation -and ($before.Generation.Name -ine $name -or
        ($old -and $old -ne $before.Generation.Hash) -or
        (!$old -and $before.Generation.Hash -ne $Manifest.deactivate))) {
        throw 'The mapped plugin and disk version differ. Contact support with the installer log.'
    }
    if ($before -and $old -and !$before.Generation) {
        throw 'The installed LoveNPC file has no confirmed mapping in the current game session.'
    }
    Write-Host "  $root  (VISE $($Target.Version))"
    if ($Action -eq 'Check' -or ($Action -eq 'Install' -and $old -eq $Manifest.plugin)) {
        if ($old -ne $Manifest.plugin) { throw 'LoveNPC is missing or differs from this package.' }
        if ($before -and $before.Log -notmatch "NPC Insults to Compliments $([regex]::Escape($Manifest.version)) ready") {
            throw 'Plugin hash is correct but VISE has no ready confirmation.'
        }
        if ($before) { Write-Host "LoveNPC $($Manifest.version) verified in PID $($before.Pid)." }
        else { Write-Host "LoveNPC $($Manifest.version) verified on disk." }
        return
    }
    if ($Action -eq 'Uninstall' -and !$old -and $before.Generation -and
        $before.Log -notmatch 'NPC Insults to Compliments [0-9.]+ stopped [|] stock selector restored') {
        throw 'No deactivation receipt for the mapped plugin. Check the current VISE session.'
    }
    if ($Action -eq 'Uninstall' -and !$old) { Write-Host 'LoveNPC is already uninstalled.'; return }
    if (!$Target.PluginsPresent) {
        if ($before) { throw 'The active VISE plugins directory could not be verified.' }
        Assert-SameSession $before (Get-Binding $Target)
        Protect-Game $root
        $null = [IO.Directory]::CreateDirectory($Target.Plugins)
    }
    if ($Action -eq 'Uninstall' -and !$before) {
        Remove-Plugin $Target $path $old $null
        Write-Host 'LoveNPC uninstalled and its plugin file verified absent.'
        return
    }
    $deactivate = $Action -eq 'Uninstall'
    $hash = if ($deactivate) { $Manifest.deactivate } else { $Manifest.plugin }
    $source = if ($deactivate) { Join-Path $PSScriptRoot 'Deactivate.asi' } else { Join-Path $package 'plugins/NPCInsultsToCompliments.asi' }
    $version = [regex]::Escape($Manifest.version)
    $marker = if ($deactivate) { "NPC Insults to Compliments $version stopped \| stock selector restored" }
              else { "NPC Insults to Compliments $version ready \|" }
    $backup = if ($old) { Join-Path $package "Backups/$name.$($old.Substring(0,16)).bak" }
    $failedCopy = Join-Path $package "Backups/$name.$($hash.Substring(0,16)).bak"
    try {
        $current = $before
        if ($old -ne $hash) {
            Put-Plugin $Target $path $source $hash $old $before $backup
            if ($before) {
                $current = Wait-Binding $Target $before $name $hash $marker
                if ((Digest $path) -ne $hash) { throw 'The plugin changed while waiting for VISE.' }
            }
            else { Assert-SameSession $before (Get-Binding $Target) }
        }
        if ($deactivate) {
            if ($current.Log -notmatch $marker -or $current.Generation.Hash -ne $hash) {
                throw 'The stock speech selector was not confirmed before removal.'
            }
            Remove-Plugin $Target $path $hash $current
            Write-Host "LoveNPC deactivated in PID $($current.Pid) and its plugin file removed."
        } elseif ($current) {
            Write-Host "LoveNPC $($Manifest.version) registered in PID $($current.Pid)."
        } else { Write-Host "LoveNPC $($Manifest.version) installed and verified on disk." }
    } catch {
        $failure = $_.Exception.Message
        $remaining = Get-PlainItem $path -Optional
        if (!$remaining -and !$old -or $remaining -and (Digest $path) -eq $old -or $old -eq $hash) { throw }
        if (!$remaining -or (Digest $path) -ne $hash) {
            throw "$failure The on-disk state could not be confirmed. Keep the installer log and any backup at $backup."
        }
        try {
            $current = Get-Binding $Target
            Assert-SameSession $before $current
            if ($old) {
                if ((Digest $backup) -ne $old) { throw 'Previous plugin backup failed verification.' }
                Put-Plugin $Target $path $backup $old $hash $current $failedCopy
                if ($before) {
                    $null = Wait-Binding $Target $current $name $old '(?:NPC Insults to Compliments|LoveNPC).*\b(?:ready|stopped)\b'
                }
            } elseif ($before) {
                Put-Plugin $Target $path (Join-Path $PSScriptRoot 'Deactivate.asi') $Manifest.deactivate $hash $current $failedCopy
                $stopped = Wait-Binding $Target $current $name $Manifest.deactivate "NPC Insults to Compliments $version stopped \|"
                Remove-Plugin $Target $path $Manifest.deactivate $stopped
            } else { Remove-Plugin $Target $path $hash $null }
        } catch {
            throw "$failure Recovery could not be confirmed. Keep the installer log and any backup at $backup. $($_.Exception.Message)"
        }
        throw "$failure Previous state restored and verified. Check VISE and try again."
    }
}

if ($MyInvocation.InvocationName -ne '.') {
    [Console]::OutputEncoding = [Text.UTF8Encoding]::new($false)
    Write-Host '  NPC INSULTS TO COMPLIMENTS   /   GTA VI' -ForegroundColor Yellow
    Show-Step 1 'Checking the player package'
    $mutex = $null
    $locked = $false
    $failed = $false
    try {
        $null = Get-Directory $package
        Protect-Game $package
        $null = Get-Directory (Join-Path $package 'plugins')
        $null = Get-Directory $PSScriptRoot
        if ($Work) {
            $scratch = Get-Directory $Work
            if ($scratch.Parent.FullName -ne $package -or $scratch.Name -notmatch '^Work-[a-z0-9_]+$') {
                throw 'Invalid package work folder.'
            }
        } else { $Work = $package }
        if ((Digest (Join-Path $PSScriptRoot 'payload.json')) -ne '@MANIFEST_SHA256@') {
            throw 'Package manifest checksum mismatch. Extract a fresh ZIP.'
        }
        $manifest = Get-Content -LiteralPath (Get-PlainItem (Join-Path $PSScriptRoot 'payload.json')).FullName -Raw | ConvertFrom-Json
        if ($manifest.version -ne (Get-Content -LiteralPath (Join-Path $package 'VERSION') -Raw).Trim() -or
            $manifest.version -notmatch '^\d+\.\d+\.\d+$' -or $manifest.plugin -notmatch '^[a-f0-9]{64}$' -or
            $manifest.deactivate -notmatch '^[a-f0-9]{64}$' -or
            (Digest (Join-Path $package 'plugins/NPCInsultsToCompliments.asi')) -ne $manifest.plugin -or
            (Digest (Join-Path $PSScriptRoot 'Deactivate.asi')) -ne $manifest.deactivate) {
            throw 'Package checksum mismatch. Extract a fresh ZIP elsewhere and run its installer.'
        }
        Show-Step 2 'Finding the launcher'
        $initial = [string](Get-SessionIdentity)
        if (!$Runner) { throw 'Select and confirm a launcher using Install.bat or Uninstall.bat.' }
        $target = Get-Runner $Runner
        if (SameOrBelow $package $target.Root) { throw 'Extract the player package outside the launcher folder.' }
        $mutex = New-Object Threading.Mutex($false, 'Local\NPCInsultsToComplimentsInstaller')
        try { $locked = $mutex.WaitOne(0) } catch [Threading.AbandonedMutexException] { $locked = $true }
        if (!$locked) { throw 'Another LoveNPC installer is running. Wait for it to finish.' }
        $target = Get-Runner $target.Root
        Show-Step 3 "$Action for $($target.Label)"
        if ($initial -ne [string](Get-SessionIdentity)) { throw 'Game session changed during setup. Check the active launcher and retry.' }
        Invoke-Setup $target $manifest
        Write-Host "  DONE  $Action  /  $($target.Label)" -ForegroundColor Green
    } catch {
        Show-Recovery $_.Exception.Message
        $failed = $true
    } finally {
        if ($locked) { $mutex.ReleaseMutex() }
        if ($mutex) { $mutex.Dispose() }
    }
    if ($failed) { exit 1 }
    exit 0
}
