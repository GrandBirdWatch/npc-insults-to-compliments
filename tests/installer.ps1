# Run against an extracted player ZIP and a disposable mock runner.
param([Parameter(Mandatory)][string]$Package, [Parameter(Mandatory)][string]$Sandbox)
$ErrorActionPreference = 'Stop'
$Sandbox = (New-Item -ItemType Directory -Path (Join-Path $Sandbox ([guid]::NewGuid().ToString('N')))).FullName
$install = Join-Path $Package 'installer/Install.ps1'
$runner = Join-Path $Sandbox 'Fake Runner'
$plugins = New-Item -ItemType Directory -Path "$runner/plugins"
$dest = Join-Path $plugins.FullName 'NPCInsultsToCompliments.asi'
function Expect-Refusal([scriptblock]$Action, [string]$Message) {
    try { & $Action } catch {
        if ($_.Exception.Message -like "*$Message*") { return }
        throw
    }
    throw "Expected an error containing $Message"
}
Expect-Refusal { & $install -Runner $runner } 'Missing vodka.exe'
New-Item -ItemType File -Path "$runner/vodka.exe","$runner/vise_core.dll","$runner/plugins/other.asi" | Out-Null
$bundle = @{version='0.9.4';platform='windows-x64';target_build='1.0.2.1'}
$bundle | ConvertTo-Json | Set-Content -LiteralPath "$runner/vise-bundle.json"
Expect-Refusal { & $install -Runner $runner } 'Expected VISE'
$bundle.version='0.9.7'
$bundle | ConvertTo-Json | Set-Content -LiteralPath "$runner/vise-bundle.json"
Expect-Refusal { & $install -Runner $runner -Check } 'missing or differs'
& $install -Runner $runner
& $install -Runner $runner -Check
$tequila = Join-Path $Sandbox 'Tequila Native PC'
New-Item -ItemType Directory -Path "$tequila/plugins","$tequila/native/plugins" | Out-Null
New-Item -ItemType File -Path "$tequila/tequila.exe","$tequila/native/tequila.exe","$tequila/vise_core.dll",
    "$tequila/xinput1_4.dll","$tequila/plugins/other.asi" | Out-Null
$bundle | ConvertTo-Json | Set-Content -LiteralPath "$tequila/vise-bundle.json"
Expect-Refusal { & $install -Runner "$tequila/native" -Update } 'Use the Tequila root'
Expect-Refusal { & $install -Runner $tequila -Update } 'Expected VISE 1.1.0'
$tequilaBundle = $bundle.Clone()
$tequilaBundle.version='1.1.0'
$tequilaBundle | ConvertTo-Json | Set-Content -LiteralPath "$tequila/vise-bundle.json"
$watched = Join-Path $tequila 'plugins/LoveNPC.asi'
Set-Content -LiteralPath $watched -Value 'previous'
# A reader without delete sharing must leave the old plugin intact on failure.
$reader = [IO.File]::OpenRead($watched)
try {
    $failed = $false
    try { & $install -Runner $tequila -Update } catch { $failed = $true }
    if (!$failed -or (Get-Content -LiteralPath $watched) -ne 'previous') { throw 'Locked plugin changed' }
} finally { $reader.Dispose() }
& $install -Runner $tequila -Update
& $install -Runner $tequila -Check
& $install -Runner $tequila -Update
$saved = @(Get-ChildItem -LiteralPath "$tequila/plugins" -Filter '*.bak')
if ($saved.Count -ne 1 -or (Get-Content -LiteralPath $saved[0].FullName) -ne 'previous' -or
    (Get-ChildItem -LiteralPath "$tequila/plugins" -Filter '*.tmp') -or
    (Test-Path -LiteralPath "$tequila/plugins/NPCInsultsToCompliments.asi") -or
    (Get-ChildItem -LiteralPath "$tequila/native/plugins" -Force) -or
    (Get-Item -LiteralPath "$tequila/plugins/other.asi").Length) { throw 'Tequila update or backup failed' }
New-Item -ItemType File -Path "$tequila/vodka.exe" | Out-Null
Expect-Refusal { & $install -Runner $tequila -Update } 'Ambiguous runner'
$native = Join-Path $Sandbox 'Downloads/Compressed/LMB 0.9.1'
New-Item -ItemType Directory -Path "$native/plugins","$native/bin/plugins" | Out-Null
New-Item -ItemType File -Path "$Sandbox/Downloads/game_scarlett_master.exe" | Out-Null
New-Item -ItemType File -Path "$native/larp.exe","$native/larp_runtime.dll","$native/xinput1_4.dll",
    "$native/vise_core.dll","$native/plugins/other.asi","$native/bin/vise_core.dll" | Out-Null
$bundle | ConvertTo-Json | Set-Content -LiteralPath "$native/vise-bundle.json"
Expect-Refusal { & $install -Runner "$native/bin" -Update } 'native LMB root'
Expect-Refusal { & $install -Runner $native -Update } 'Expected VISE 1.1.0'
$bundle.version='1.1.0'
$bundle | ConvertTo-Json | Set-Content -LiteralPath "$native/vise-bundle.json"
Set-Content -LiteralPath "$native/plugins/LoveNPC.asi" -Value 'old build'
& $install -Runner $native -Update
& $install -Runner $native -Check
if ((Test-Path -LiteralPath "$native/plugins/NPCInsultsToCompliments.asi") -or
    (Get-ChildItem -LiteralPath "$native/bin/plugins" -Force) -or
    (Get-Item -LiteralPath "$native/plugins/other.asi").Length) { throw 'LMB installation touched an unrelated path' }
New-Item -ItemType File -Path "$Sandbox/Downloads/data.rpf" | Out-Null
Expect-Refusal { & $install -Runner $native -Check } 'original game directory'
New-Item -ItemType File -Path "$native/game_scarlett_master.exe" | Out-Null
Expect-Refusal { & $install -Runner $native -Update } 'original game directory'
$junction = Join-Path $Sandbox 'Linked runner'
New-Item -ItemType Junction -Path $junction -Target $runner | Out-Null
Expect-Refusal { & $install -Runner $junction -Update } 'linked runner path'
& $install -Runner $runner
if (Get-ChildItem -LiteralPath $plugins.FullName -Filter '*.bak') { throw 'Redundant backup' }
Set-Content -LiteralPath $dest -Value 'older'
Expect-Refusal { & $install -Runner $runner } 'Existing file preserved'
& $install -Runner $runner -Update
$backup = @(Get-ChildItem -LiteralPath $plugins.FullName -Filter '*.bak')
if ($backup.Count -ne 1 -or (Get-Content -LiteralPath $backup[0].FullName) -ne 'older') { throw 'Backup failed' }
& $install -Runner $runner -Check
$legacy = Join-Path $plugins.FullName 'LoveNPC.asi'
Set-Content -LiteralPath $legacy -Value 'legacy'
Expect-Refusal { & $install -Runner $runner -Update } 'Both plugin names'
[IO.File]::Move($dest,"$dest.saved")
Expect-Refusal { & $install -Runner $runner -Check } 'missing or differs'
Expect-Refusal { & $install -Runner $runner } 'Existing file preserved'
& $install -Runner $runner -Update
$oldBackup = @(Get-ChildItem -LiteralPath $plugins.FullName -Filter 'LoveNPC.asi.*.bak')
if ((Test-Path -LiteralPath $dest) -or !(Test-Path -LiteralPath $legacy) -or $oldBackup.Count -ne 1 -or
    (Get-Content -LiteralPath $oldBackup[0].FullName) -ne 'legacy') { throw 'Hot update did not preserve the original plugin path' }
& $install -Runner $runner -Check
$copy = Join-Path $Sandbox 'Bad package'
Copy-Item -LiteralPath $Package -Destination $copy -Recurse
$install = Join-Path $copy 'installer/Install.ps1'
Set-Content -LiteralPath "$copy/plugins/NPCInsultsToCompliments.asi" -Value 'broken'
Expect-Refusal { & $install -Runner $runner -Update } 'checksum mismatch'
& "$Package/installer/Install.ps1" -Runner $runner -Check
if ((Get-Item -LiteralPath "$runner/plugins/other.asi").Length -ne 0) { throw 'Unrelated file changed' }
Write-Host 'PASS installation, validation, backup, update and corrupt package refusal'
