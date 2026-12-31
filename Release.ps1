#requires -Version 7.2
[CmdletBinding()]
param([string]$Zig, [switch]$Draft)
$ErrorActionPreference = 'Stop'
$zigExe = & "$PSScriptRoot/tools/Zig.ps1" -Zig $Zig
$options = @()
if ($Draft) { $options += '--draft' }
& python -B -X utf8 "$PSScriptRoot/tools/release.py" --zig $zigExe @options
if ($LASTEXITCODE) { throw 'Release failed. No new package was promoted.' }
