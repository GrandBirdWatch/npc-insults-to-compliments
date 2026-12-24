#requires -Version 7.2
[CmdletBinding()]
param([string]$Zig, [string]$Runner, [switch]$BuildOnly, [switch]$Update)
$ErrorActionPreference = 'Stop'
if ($BuildOnly -and $Runner) { throw 'Choose -BuildOnly or -Runner.' }
if ($Update -and !$Runner) { throw 'Supply -Runner to update.' }
& "$PSScriptRoot/build.ps1" -Zig $Zig
if ($Runner) {
    & "$PSScriptRoot/installer/Install.ps1" -Runner $Runner -Update:$Update
}
