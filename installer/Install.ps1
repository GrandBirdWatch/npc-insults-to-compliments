#requires -Version 5.1
[CmdletBinding()]
param([string]$Runner, [switch]$Update, [switch]$Check)
$ErrorActionPreference = 'Stop'
function Get-LoveNpcDigest([string]$Path) {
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
$dest = Join-Path $plugins.FullName 'LoveNPC.asi'
$package = Split-Path -Parent $PSScriptRoot
$src = Join-Path $package 'plugins/LoveNPC.asi'
if (Test-Path -LiteralPath (Join-Path $package 'src/LoveNPC.cpp') -PathType Leaf) {
    $src = Join-Path $package 'build/LoveNPC.asi'
    $expected = (Get-LoveNpcDigest $src)
} else {
    $expected = (Get-Content -LiteralPath "$src.sha256" -Raw).Trim()
    if ($expected -notmatch '^[a-f0-9]{64}$' -or (Get-LoveNpcDigest $src) -ne $expected) {
        throw 'Package checksum mismatch. Extract a fresh ZIP.'
    }
}
$exists = Test-Path -LiteralPath $dest
if ($exists) {
    $file = Get-Item -LiteralPath $dest -Force
    if ($file.PSIsContainer -or ($file.Attributes -band [IO.FileAttributes]::ReparsePoint)) {
        throw 'Expected a regular LoveNPC.asi file.'
    }
    if ((Get-LoveNpcDigest $dest) -eq $expected) { Write-Host 'LoveNPC matches this package.'; return }
}
if ($Check) { throw 'LoveNPC is missing or differs from this package.' }
if ($exists -and !$Update) {
    if (!$PSBoundParameters.ContainsKey('Runner')) {
        $Update = (Read-Host 'Back up and replace the existing LoveNPC.asi? [y/N]') -eq 'y'
    }
    if (!$Update) { throw 'Existing file preserved. Use -Update to keep a backup and replace it.' }
}
$id = [guid]::NewGuid().ToString('N')
$stage = "$dest.$id.tmp"
$backup = "$dest.$id.bak"
try {
    [IO.File]::Copy($src,$stage)
    if ((Get-LoveNpcDigest $stage) -ne $expected) { throw 'Copy failed verification.' }
    if ($exists) {
        [IO.File]::Replace($stage,$dest,$backup)
        Write-Host "Backup saved to $backup"
    } else {
        [IO.File]::Move($stage,$dest)
    }
    if ((Get-LoveNpcDigest $dest) -ne $expected) { throw "Verify the installed file at $dest" }
    Write-Host "Installed $dest"
} finally {
    if (Test-Path -LiteralPath $stage -PathType Leaf) { Remove-Item -LiteralPath $stage }
}
