# Run against an extracted player ZIP and a disposable mock runner.
param([Parameter(Mandatory)][string]$Package, [Parameter(Mandatory)][string]$Sandbox)
$ErrorActionPreference = 'Stop'
$Sandbox = (New-Item -ItemType Directory -Path (Join-Path $Sandbox ([guid]::NewGuid().ToString('N')))).FullName
$install = Join-Path $Package 'installer/Install.ps1'
$runner = Join-Path $Sandbox 'Fake Runner'
$plugins = New-Item -ItemType Directory -Path "$runner/plugins"
$dest = Join-Path $plugins.FullName 'LoveNPC.asi'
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
& $install -Runner $runner
if (Get-ChildItem -LiteralPath $plugins.FullName -Filter '*.bak') { throw 'Redundant backup' }
Set-Content -LiteralPath $dest -Value 'older'
Expect-Refusal { & $install -Runner $runner } 'Existing file preserved'
& $install -Runner $runner -Update
$backup = @(Get-ChildItem -LiteralPath $plugins.FullName -Filter '*.bak')
if ($backup.Count -ne 1 -or (Get-Content -LiteralPath $backup[0].FullName) -ne 'older') { throw 'Backup failed' }
& $install -Runner $runner -Check
$copy = Join-Path $Sandbox 'Bad package'
Copy-Item -LiteralPath $Package -Destination $copy -Recurse
$install = Join-Path $copy 'installer/Install.ps1'
Set-Content -LiteralPath "$copy/plugins/LoveNPC.asi" -Value 'broken'
Expect-Refusal { & $install -Runner $runner -Update } 'checksum mismatch'
if ((Get-FileHash -LiteralPath $dest).Hash -ne (Get-Content -LiteralPath "$Package/plugins/LoveNPC.asi.sha256")) { throw 'Unexpected change' }
if ((Get-Item -LiteralPath "$runner/plugins/other.asi").Length -ne 0) { throw 'Unrelated file changed' }
Write-Host 'PASS installation, validation, backup, update and corrupt package refusal'
