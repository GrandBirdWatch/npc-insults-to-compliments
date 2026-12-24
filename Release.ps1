#requires -Version 7.2
[CmdletBinding()]
param([string]$Zig)
$ErrorActionPreference = 'Stop'
$zigExe = & "$PSScriptRoot/tools/Zig.ps1" -Zig $Zig
& python -B -X utf8 "$PSScriptRoot/tools/release.py" --zig $zigExe
if ($LASTEXITCODE) { throw 'Release failed. No new package was promoted.' }
