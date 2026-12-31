function ProcessRoot([string]$Path) {
    $dir = Split-Path -Parent $Path
    if ((Split-Path -Leaf $dir) -in @('native','bin')) { $dir = Split-Path -Parent $dir }
    $dir
}
function Get-GameProcesses {
    $filter = ($images | ForEach-Object { "Name='$_'" }) -join ' OR '
    foreach ($row in (Get-CimInstance Win32_Process -Filter $filter -ErrorAction Stop)) {
        if (!$row.ExecutablePath -or !$row.CreationDate -or
            $row.Name -in @('game_scarlett_master.exe','GTA6.exe')) {
            throw 'A game process could not be matched to an external VISE folder. Check the running session and permissions.'
        }
        $row
    }
}
function Get-SessionIdentity($Processes = @(Get-GameProcesses)) {
    @($Processes | ForEach-Object {
        "$($_.ProcessId)/$($_.CreationDate.Ticks)/$($_.ExecutablePath)"
    } | Sort-Object) -join '|'
}
function Get-Binding($Target) {
    $root = $Target.Root
    $all = @(Get-GameProcesses)
    if ($null -ne $initial -and $initial -ne [string](Get-SessionIdentity $all)) {
        throw 'Game session changed. Check the active launcher and retry.'
    }
    $rows = @($all | Where-Object { (ProcessRoot $_.ExecutablePath) -ieq $root })
    if (!$rows.Count) { return }
    $games = @($rows | Where-Object {
        if ($Target.Family -eq 'Tequila') { $_.ExecutablePath -ieq (Join-Path $root 'native\tequila.exe') }
        else { (Split-Path -Parent $_.ExecutablePath) -ieq $root -and $_.Name -in $executables }
    })
    $wrappers = @($rows | Where-Object { $_.ExecutablePath -ieq (Join-Path $root 'tequila.exe') })
    if ($games.Count -ne 1 -or $wrappers.Count -gt 1 -or $rows.Count -ne 1 + $wrappers.Count) {
        throw 'Game is starting or multiple processes share this VISE folder. Wait for a single game session.'
    }
    $row = $games[0]
    $proc = Get-Process -Id $row.ProcessId -ErrorAction Stop
    if ($proc.Path -ine $row.ExecutablePath -or
        [Math]::Abs(($proc.StartTime - $row.CreationDate).TotalSeconds) -gt 1) {
        throw 'Game process changed during discovery. Run the installer again.'
    }
    $moduleList = @($proc.Modules)
    $cores = @($moduleList | Where-Object { $_.ModuleName -ieq 'vise_core.dll' })
    if ($cores.Count -ne 1 -or $cores[0].FileName -ine (Join-Path $root 'vise_core.dll')) {
        throw 'The game has no matching VISE core yet. Wait for VISE to finish loading.'
    }
    $logFile = Get-PlainItem (Join-Path $root 'vise.log')
    $start = $proc.StartTime.ToUniversalTime()
    $log = Get-Content -LiteralPath $logFile.FullName -Raw -Encoding UTF8
    $banner = "vise_core bootstrap started; version=$($Target.Version); root=$root"
    if (!$log) { throw 'Waiting for the current VISE session log. Try again when the game is ready.' }
    $batch = $log.LastIndexOf('vise_core bootstrap started', [StringComparison]::OrdinalIgnoreCase)
    if ($batch -lt 0 -or $logFile.LastWriteTimeUtc -lt $start) { throw 'Could not verify the current VISE log batch.' }
    $log = $log.Substring($batch)
    if (($log -split "\r?\n",2)[0].Trim() -ine $banner -or
        $log -match 'vise_core shutdown|loaded config [^\r\n]*enable_plugin_watch=false\b') {
        throw 'No active VISE watcher for the latest session. The installed plugin was preserved.'
    }
    if ($log -notmatch "(?m)^.*loaded config .*enable_plugin_watch=true .*plugins_dir='plugins'") {
        throw 'The current VISE session has no targeted plugin watcher. The installed version was preserved.'
    }
    $base = $proc.MainModule.BaseAddress.ToInt64().ToString('x')
    $span = $proc.MainModule.ModuleMemorySize
    $image = if ($Target.Family -eq 'Tequila') {
        $nativePath = Join-Path $env:APPDATA 'app.tequila.launcher/logs/tequila-native.log'
        $native = Get-PlainItem $nativePath -Optional
        $lines = if ($native) { @(Get-Content -LiteralPath $native.FullName -TotalCount 40) } else { @() }
        $stamp = [DateTimeOffset]::MinValue
        $startup = $lines.Count -and $lines[0] -match '^(\S+)\s+INFO tequila_pc::start:'
        $span -eq 0x0B073000 -and
        $startup -and [DateTimeOffset]::TryParse($Matches[1], [ref]$stamp) -and
        [Math]::Abs(($stamp.UtcDateTime - $start).TotalSeconds) -lt 5 -and
        ($lines -match "handed hustler2 image to vise_core_set_game_image base=0x0*$base mapped_size=0xb073000\b")
    } elseif ($Target.Family -eq 'LMB') {
        $row.ExecutablePath -iin @($lmb | ForEach-Object { Join-Path $root $_ }) -and
        ($log -match '(?im)base=0x[0-9a-f]+ image_size=190074880 coff_timestamp=0x6af783d4\b' -or
         ($span -eq 0x0B545000 -and $log -match "(?im)live tick active: .*base=0x0*$base\b"))
    } else {
        $row.Name -in $vodka -and $log -match '(?im)base=0x[0-9a-f]+ image_size=184995840 coff_timestamp=0x6af783d4\b'
    }
    if (!$image) { throw 'Could not verify the runner game image in this session. Check the active launcher and VISE.' }
    $mapped = @(foreach ($mod in $moduleList) {
        if ($mod.ModuleName -notmatch '^(LoveNPC|NPCInsultsToCompliments)(?:\.\d+\.\d+)?\.asi$') { continue }
        if ($mod.ModuleName -notmatch '^(LoveNPC|NPCInsultsToCompliments)\.(\d+)\.(\d+)\.asi$' -or
            [int]$Matches[3] -ne $proc.Id -or
            (Split-Path -Parent $mod.FileName) -ine (Join-Path $Target.Plugins '.vise-hot')) {
            throw 'The mapped LoveNPC plugin is not a VISE watcher generation.'
        }
        [pscustomobject]@{ Name = "$($Matches[1]).asi"; Id = [long]$Matches[2]; Path = $mod.FileName }
    })
    if (@($mapped.Name | Select-Object -Unique).Count -gt 1) { throw 'Two mapped LoveNPC filenames were found. No safe switch.' }
    $generation = $mapped | Sort-Object Id | Select-Object -Last 1
    if ($generation) {
        $null = Get-Directory (Split-Path -Parent $generation.Path)
        $generation | Add-Member -NotePropertyName Hash -NotePropertyValue (Digest $generation.Path)
    }
    [pscustomobject]@{
        Key = "$($proc.Id)/$($start.Ticks)/$base/$(Digest $cores[0].FileName)"
        Pid = $proc.Id; Log = $log; Generation = $generation
    }
}
function Assert-SameSession($Old, $New) {
    if ($Old.Key -ne $New.Key -or ($Old -and !$New.Log.StartsWith($Old.Log, [StringComparison]::Ordinal))) {
        throw 'Game or VISE session changed. Reopen the installer after the session is ready.'
    }
}
function Wait-Binding($Target, $Before, [string]$Name, [string]$Hash, [string]$Marker) {
    $timer = [Diagnostics.Stopwatch]::StartNew()
    $reload = [regex]::Escape("reloaded plugin '$Name'")
    while ($timer.Elapsed.TotalSeconds -lt 15) {
        Start-Sleep -Milliseconds 300
        $after = Get-Binding $Target
        Assert-SameSession $Before $after
        $tail = $after.Log.Substring($Before.Log.Length)
        if ($tail -match ('(?im)native plugin reload failed[^\r\n]*' + [regex]::Escape($Name))) { break }
        if ($after.Generation.Name -ieq $Name -and $after.Generation.Hash -eq $Hash -and
            (!$Before.Generation -or $after.Generation.Id -gt $Before.Generation.Id) -and
            $tail -match "(?m)^\[INFO\] $Marker.*\r?$" -and $tail -match "(?m)^\[INFO\] $reload\r?$") {
            return $after
        }
    }
    throw "VISE did not confirm the LoveNPC switch in PID $($Before.Pid)."
}
