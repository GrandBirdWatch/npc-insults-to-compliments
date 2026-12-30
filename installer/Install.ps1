#requires -Version 5.1
[CmdletBinding()]
param([string]$Runner, [switch]$Update, [switch]$Check)
$ErrorActionPreference = 'Stop'
function Get-NpcPluginDigest([string]$Path) {
    $sha = [Security.Cryptography.SHA256]::Create()
    try {
        return [BitConverter]::ToString($sha.ComputeHash([IO.File]::ReadAllBytes($Path))).Replace('-','')
    } finally { $sha.Dispose() }
}
if (!$Runner) { $Runner = (Read-Host 'External VISE root containing vodka.exe, larp.exe or tequila.exe').Trim().Trim('"') }
if ([string]::IsNullOrWhiteSpace($Runner)) { throw 'Choose the external VISE runner folder.' }
$folder = Get-Item -LiteralPath $Runner -Force
if (!$folder.PSIsContainer) { throw 'Choose the external VISE runner folder.' }
$root = $folder.FullName
for ($dir = $folder; $null -ne $dir; $dir = $dir.Parent) {
    if ($dir.Attributes -band [IO.FileAttributes]::ReparsePoint) { throw "Refusing a linked runner path at $dir" }
    # A standalone title executable may sit several levels above a runner
    # in Downloads. Check nearby files for a real game tree in that case.
    $title = [IO.File]::Exists((Join-Path $dir.FullName 'game_scarlett_master.exe'))
    $common = [IO.File]::Exists((Join-Path $dir.FullName 'common.rpf'))
    $data = [IO.File]::Exists((Join-Path $dir.FullName 'data.rpf'))
    if (($title -and ($dir.FullName -eq $root -or $dir.FullName -eq $folder.Parent.FullName -or
        $common -or $data -or [IO.Directory]::Exists((Join-Path $dir.FullName 'data/ttdb')))) -or ($common -and $data)) {
        throw 'The original game directory is read-only. Choose an external runner.'
    }
}
if ($folder.Name -ieq 'bin' -and $folder.Parent -and [IO.File]::Exists((Join-Path $folder.Parent.FullName 'larp.exe'))) {
    throw 'Use the native LMB root next to larp.exe. VISE files in bin are inactive.'
}
if ($folder.Name -ieq 'native' -and $folder.Parent -and [IO.File]::Exists((Join-Path $folder.Parent.FullName 'tequila.exe'))) {
    throw 'Use the Tequila root next to vise_core.dll. Do not install into native.'
}
$tequila = [IO.File]::Exists((Join-Path $root 'tequila.exe'))
$lmb = [IO.File]::Exists((Join-Path $root 'larp.exe'))
$vodka = [IO.File]::Exists((Join-Path $root 'vodka.exe'))
if ([int]$tequila + [int]$lmb + [int]$vodka -gt 1) { throw 'Ambiguous runner. Choose a separate VISE root for each runner.' }
$required = @('vise_core.dll','vise-bundle.json')
if ($tequila) {
    $required += 'tequila.exe','xinput1_4.dll'
} elseif ($lmb) {
    $required += 'larp.exe','larp_runtime.dll','xinput1_4.dll'
} elseif ($vodka) {
    $required += 'vodka.exe'
} else { throw "Missing vodka.exe, larp.exe or tequila.exe in $root" }
foreach ($file in $required) {
    $path = Join-Path $root $file
    if (![IO.File]::Exists($path)) { throw "Missing $file in $root" }
    if ([IO.File]::GetAttributes($path) -band [IO.FileAttributes]::ReparsePoint) { throw "Linked file $path" }
}
$bundle = Get-Content -LiteralPath (Join-Path $root 'vise-bundle.json') -Raw -Encoding UTF8 | ConvertFrom-Json
$minimum = if ($vodka) { '0.9.5' } else { '1.1.0' }
if ($bundle.target_build -ne '1.0.2.1' -or $bundle.platform -ne 'windows-x64' -or
    [version]$bundle.version -lt [version]$minimum) { throw "Expected VISE $minimum+ for Windows x64 and GTA VI 1.0.2.1." }
$plugins = Get-Item -LiteralPath (Join-Path $root 'plugins') -Force
if (!$plugins.PSIsContainer -or ($plugins.Attributes -band [IO.FileAttributes]::ReparsePoint)) {
    throw 'Expected a regular plugins directory.'
}
$dest = Join-Path $plugins.FullName 'NPCInsultsToCompliments.asi'
$package = Split-Path -Parent $PSScriptRoot
$src = Join-Path $package 'plugins/NPCInsultsToCompliments.asi'
if (Test-Path -LiteralPath (Join-Path $package 'src/NPCInsultsToCompliments.cpp') -PathType Leaf) {
    $src = Join-Path $package 'build/NPCInsultsToCompliments.asi'
    $expected = (Get-NpcPluginDigest $src)
} else {
    $expected = (Get-Content -LiteralPath "$src.sha256" -Raw).Trim()
    if ($expected -notmatch '^[a-f0-9]{64}$' -or (Get-NpcPluginDigest $src) -ne $expected) {
        throw 'Package checksum mismatch. Extract a fresh ZIP.'
    }
}
$legacy = Join-Path $plugins.FullName 'LoveNPC.asi'
$hasLegacy = Test-Path -LiteralPath $legacy
if ($hasLegacy -and (Test-Path -LiteralPath $dest)) {
    throw 'Both plugin names are present. Check vise.log and retain only the active plugin path before updating.'
}
# VISE hot reload identifies the loaded plugin by its original path.
if ($hasLegacy) { $dest = $legacy }
$exists = Test-Path -LiteralPath $dest
if ($exists) {
    $file = Get-Item -LiteralPath $dest -Force
    if ($file.PSIsContainer -or ($file.Attributes -band [IO.FileAttributes]::ReparsePoint)) {
        throw "Expected a regular file at $dest"
    }
    if ((Get-NpcPluginDigest $dest) -eq $expected) { Write-Host 'File verified on disk. Check the active version in vise.log.'; return }
}
if ($Check) { throw 'NPC Insults to Compliments is missing or differs from this package.' }
if ($exists -and !$Update) {
    if (!$PSBoundParameters.ContainsKey('Runner')) {
        $Update = (Read-Host "Back up and replace $dest with NPC Insults to Compliments? [y/N]") -eq 'y'
    }
    if (!$Update) { throw 'Existing file preserved. Use -Update to keep a backup and replace it.' }
}
$id = [guid]::NewGuid().ToString('N')
$stage = "$dest.$id.tmp"
$backup = "$dest.$id.bak"
try {
    [IO.File]::Copy($src,$stage)
    if ((Get-NpcPluginDigest $stage) -ne $expected) { throw 'Copy failed verification.' }
    if ($exists) {
        # Keep the watched filename present throughout the update.
        [IO.File]::Replace($stage,$dest,$backup)
        Write-Host "Previous plugin saved to $backup"
    } else {
        [IO.File]::Move($stage,$dest)
    }
    if ((Get-NpcPluginDigest $dest) -ne $expected) { throw "Verify the installed file at $dest" }
    Write-Host "Staged $dest"
    Write-Host "Only the file was staged. With VISE plugin watch enabled, confirm the new ready line for $([IO.Path]::GetFileName($dest)) in this session's vise.log. Otherwise use only a targeted reload of this plugin."
} finally {
    if (Test-Path -LiteralPath $stage -PathType Leaf) { Remove-Item -LiteralPath $stage }
}
