#requires -Version 7.2
[CmdletBinding()]
param([string]$Zig)
$ErrorActionPreference = 'Stop'
$zigExe = & "$PSScriptRoot/tools/Zig.ps1" -Zig $Zig
$version = (Get-Content -LiteralPath "$PSScriptRoot/VERSION" -Raw).Trim()
if ($version -cnotmatch '^\d+\.\d+\.\d+(-[a-z0-9.-]+)?$') { throw 'Invalid VERSION' }
$out = Join-Path $PSScriptRoot 'build'
New-Item -ItemType Directory -Force -Path $out | Out-Null
Set-Content -LiteralPath "$out/Version.h" -Value ('#define MOD_VERSION "' + $version + '"') -Encoding ascii
$flags = @('c++','-std=c++17','-fno-rtti','-fno-exceptions','-Wall','-Wextra','-I',"$PSScriptRoot/vendor/vise",'-I',"$PSScriptRoot/src",'-I',$out)
& $zigExe @flags -O2 -shared "$PSScriptRoot/src/NPCInsultsToCompliments.cpp" -luser32 -s -o "$out/NPCInsultsToCompliments.dll"
if ($LASTEXITCODE) { throw 'NPC Insults to Compliments compilation failed' }
& $zigExe @flags -O2 -shared "$PSScriptRoot/src/Deactivate.cpp" -s -o "$out/Deactivate.asi"
if ($LASTEXITCODE) { throw 'NPC Insults to Compliments deactivation build failed' }
& $zigExe @flags -O1 -municode "$PSScriptRoot/tests/test.cpp" -o "$out/test.exe"
if ($LASTEXITCODE) { throw 'Test compilation failed' }
& "$out/test.exe" "$out/NPCInsultsToCompliments.dll" "$out/Deactivate.asi"
if ($LASTEXITCODE) { throw 'NPC Insults to Compliments tests failed' }
Copy-Item -LiteralPath "$out/NPCInsultsToCompliments.dll" -Destination "$out/NPCInsultsToCompliments.asi" -Force
Get-FileHash -LiteralPath "$out/NPCInsultsToCompliments.asi"
