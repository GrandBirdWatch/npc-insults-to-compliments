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
if (!$Runner) { $Runner = (Read-Host 'VODKA folder containing vodka.exe').Trim().Trim('"') }
if ([string]::IsNullOrWhiteSpace($Runner)) { throw 'Choose your VODKA folder.' }
$root = (Get-Item -LiteralPath $Runner -ErrorAction Stop).FullName
foreach ($file in 'vodka.exe','vise_core.dll','vise-bundle.json') {
    if (!(Test-Path -LiteralPath (Join-Path $root $file) -PathType Leaf)) { throw "Missing $file in $root" }
}
$bundle = Get-Content -LiteralPath (Join-Path $root 'vise-bundle.json') -Raw -Encoding UTF8 | ConvertFrom-Json
if ($bundle.target_build -ne '1.0.2.1' -or $bundle.platform -ne 'windows-x64' -or
    [version]$bundle.version -lt [version]'0.9.5') { throw 'Expected VISE 0.9.5+ for Windows x64 and GTA VI 1.0.2.1.' }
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
        [IO.File]::Move($dest,$backup)
        try { [IO.File]::Move($stage,$dest) }
        catch { [IO.File]::Move($backup,$dest); throw }
        Write-Host "Previous plugin saved to $backup"
    } else {
        [IO.File]::Move($stage,$dest)
    }
    if ((Get-NpcPluginDigest $dest) -ne $expected) { throw "Verify the installed file at $dest" }
    Write-Host "Staged $dest"
    Write-Host 'Use F4 > Extensions & Custom Menus > Reload Eligible Plugins when idle. Check the new ready line in vise.log.'
} finally {
    if (Test-Path -LiteralPath $stage -PathType Leaf) { Remove-Item -LiteralPath $stage }
}
