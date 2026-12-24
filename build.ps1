#requires -Version 7.2
[CmdletBinding()]
param([string]$Zig)
$ErrorActionPreference = 'Stop'
$zigExe = & "$PSScriptRoot/tools/Zig.ps1" -Zig $Zig
$version = (Get-Content -LiteralPath "$PSScriptRoot/VERSION" -Raw).Trim()
if ($version -cnotmatch '^\d+\.\d+\.\d+(-[a-z0-9.-]+)?$') { throw 'Invalid VERSION' }
$out = Join-Path $PSScriptRoot 'build'
New-Item -ItemType Directory -Force -Path $out | Out-Null
Set-Content -LiteralPath "$out/Version.h" -Value ('#define LOVENPC_VERSION "' + $version + '"') -Encoding ascii
$flags = @('c++','-std=c++17','-fno-rtti','-fno-exceptions','-Wall','-Wextra','-I',"$PSScriptRoot/vendor/vise",'-I',"$PSScriptRoot/src",'-I',$out)
& $zigExe @flags -O2 -shared "$PSScriptRoot/src/LoveNPC.cpp" -luser32 -s -o "$out/LoveNPC.dll"
if ($LASTEXITCODE) { throw 'LoveNPC compilation failed' }
& $zigExe @flags -O1 -municode "$PSScriptRoot/tests/test.cpp" -o "$out/test.exe"
if ($LASTEXITCODE) { throw 'Test compilation failed' }
& "$out/test.exe" "$out/LoveNPC.dll"
if ($LASTEXITCODE) { throw 'LoveNPC tests failed' }
Copy-Item -LiteralPath "$out/LoveNPC.dll" -Destination "$out/LoveNPC.asi" -Force
Get-FileHash -LiteralPath "$out/LoveNPC.asi"
