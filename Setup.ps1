#requires -Version 7.2
[CmdletBinding()]
param([string]$Zig, [switch]$BuildOnly)
$ErrorActionPreference = 'Stop'
& "$PSScriptRoot/build.ps1" -Zig $Zig
