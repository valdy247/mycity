param([string]$Repo = 'C:\mycity')
$ErrorActionPreference = 'Stop'
Set-Location -LiteralPath $Repo
$revision = '5433eab36e7accb1762b05054c23b4009d6d7d84'
$work = Join-Path $env:TEMP ('mycity-sync-selective-'+[guid]::NewGuid().ToString('N'))
$null = New-Item -ItemType Directory -Path $work
$backup = Join-Path $work 'backup'
$null = New-Item -ItemType Directory -Path $backup
$zip = Join-Path $work 'source.zip'
$source = Join-Path $work 'source'
$utf8 = New-Object System.Text.UTF8Encoding($false)
$nl = [string][char]10
$tab = [string][char]9
$written = @()
function Read-Code([string]$p) {
    return [IO.File]::ReadAllText($p).Replace(([string][char]13+[string][char]10),[string][char]10)
}
function Get-Section([string]$s,[string]$pattern) {
    $hits = [regex]::Matches($s,$pattern)
    if ($hits.Count -ne 1) { throw "Expected one code section; found $($hits.Count): $pattern" }
    return $hits[0].Value
}
function Set-Section([string]$s,[string]$pattern,[string]$replacement) {
    $hits = [regex]::Matches($s,$pattern)
    if ($hits.Count -ne 1) { throw "Expected one local anchor; found $($hits.Count): $pattern" }
    $m = $hits[0]
    return $s.Substring(0,$m.Index)+$replacement+$s.Substring($m.Index+$m.Length)
}
function Read-Remote([string]$name) {
    return Read-Code (Join-Path $source "game\$name")
}
function Check-Script([string]$name) {
    $exe = (Get-Command godot -CommandType Application | Select-Object -First 1).Source
    $game = Join-Path $Repo 'game'
    $out = Join-Path $work ($name+'.out')
    $err = Join-Path $work ($name+'.err')
    $argsLine = '--headless --path "'+$game+'" --check-only --script res://'+$name
    $proc = Start-Process -FilePath $exe -ArgumentList $argsLine -Wait -PassThru -NoNewWindow -RedirectStandardOutput $out -RedirectStandardError $err
    $logs = [IO.File]::ReadAllText($out)+$nl+[IO.File]::ReadAllText($err)
    Write-Host $logs
    if ($proc.ExitCode -ne 0 -or $logs -match 'Parse Error|SCRIPT ERROR|Failed to load script') { throw "Godot validation failed: $name" }
}
function Write-Checked([string]$name,[string]$code) {
    $p = Join-Path $Repo "game\$name"
    $original = Join-Path $backup $name
    $exists = Test-Path -LiteralPath $p
    if ($exists) { Copy-Item -LiteralPath $p -Destination $original }
    try {
        [IO.File]::WriteAllText($p,$code,$utf8)
        Check-Script $name
        Write-Host "Installed: $name"
    } catch {
        if ($exists) { Copy-Item -LiteralPath $original -Destination $p -Force }
        else { Remove-Item -LiteralPath $p -Force -ErrorAction SilentlyContinue }
        throw
    }
}
try {
    git archive --format=zip "--output=$zip" $revision game/city_human_visual.gd game/business_mission.gd game/monte_pedestrians.gd game/cuba_world.gd
    if ($LASTEXITCODE -ne 0) { throw 'Cannot extract GitHub source.' }
    Expand-Archive -LiteralPath $zip -DestinationPath $source
    # The avatar loader is a dedicated script. Install independently first,
    # so a conflict in another subsystem cannot leave the array error active.
    Write-Checked 'city_human_visual.gd' (Read-Remote 'city_human_visual.gd')

    $name = 'business_mission.gd'
    $s = Read-Code (Join-Path $Repo "game\$name")
    $r = Read-Remote $name
    if (-not $s.Contains('ledger.persistence_enabled = false') -or -not $s.Contains('MyCity llegada: partida de prueba en memoria')) {
        $pattern = '(?ms)^\t\tif OS\.get_cmdline_user_args\(\)\.has\("--replay-home-arrival"\):\n.*?(?=^\tledger\.load_game\(\))'
        $block = Get-Section $r $pattern
        $anchor = '(?m)^\tledger\.load_game\(\)$'
        # Insert before load, not after scene construction.
        $s = Set-Section $s $anchor ($block+$tab+'ledger.load_game()')
    }
    if (-not $s.Contains('A saved commercial stage alone cannot authorize a future story prop.')) {
        $pattern = '(?ms)^\t# A saved commercial stage alone cannot authorize a future story prop\.\n.*?(?=^\tvar tier := stall_tier\(ledger\.sold\))'
        $block = Get-Section $r $pattern
        $anchor = '(?m)^\tvar tier := stall_tier\(ledger\.sold\) if ledger\.stage==4 else 0$'
        $match = Get-Section $s $anchor
        $s = Set-Section $s $anchor ($block+$match)
    }
    Write-Checked $name $s

    # The world inventory is a separate file from the story ledger.
    # Only patch the two known functions; preserve all local geometry.
    try {
        $name = 'cuba_world.gd'
        $s = Read-Code (Join-Path $Repo "game\$name")
        $r = Read-Remote $name
        if (-not $s.Contains('func _load_inventory() -> void:'+$nl+$tab+'if OS.get_cmdline_user_args().has("--replay-home-arrival"): return')) {
            $pattern = '(?ms)^func _load_inventory\(\) -> void:\n.*?(?=^func )'
            $s = Set-Section $s $pattern (Get-Section $r $pattern)
        }
        $oldBlock = '(?m)^\t\tvar file := FileAccess\.open\(inventory_path,FileAccess\.WRITE\)\n\t\tif file!=null:\n\t\t\tfile\.store_string\(JSON\.stringify\(inventory\)\)'
        if ([regex]::IsMatch($s,$oldBlock)) {
            $newBlock = Get-Section $r '(?m)^\t\tif not OS\.get_cmdline_user_args\(\)\.has\("--replay-home-arrival"\):\n\t\t\tvar file := FileAccess\.open\(inventory_path,FileAccess\.WRITE\)\n\t\t\tif file!=null:\n\t\t\t\tfile\.store_string\(JSON\.stringify\(inventory\)\)'
            $s = Set-Section $s $oldBlock $newBlock
        }
        Write-Checked $name $s
    } catch { Write-Warning ("Optional world inventory patch not installed: "+$_.Exception.Message) }

    # Add the small local sidewalk population without merging the entire
    # pedestrian script or changing its existing route planner.
    try {
        $name = 'monte_pedestrians.gd'
        $s = Read-Code (Join-Path $Repo "game\$name")
        $r = Read-Remote $name
        if (-not $s.Contains('func _tick_local_population(')) {
            if ($s.Contains('var local_walkers') -or $s.Contains('func _spawn_local_walker(') -or $s.Contains('const LOCAL_WALKER_LIMIT')) { throw 'Partial local crowd implementation detected; preserving it.' }
            $declarations = Get-Section $r '(?ms)^const LOCAL_WALKER_LIMIT := 6\n.*?(?=^func setup\()'
            $anchor = '(?m)^func setup\('
            $s = Set-Section $s $anchor ($declarations+'func setup(')
            $anchor = '(?m)^func tick\(delta: float\) -> void:$'
            $s = Set-Section $s $anchor ('func tick(delta: float) -> void:'+$nl+$tab+'_tick_local_population(delta)')
            $functions = Get-Section $r '(?ms)^# Small, independently checked local sidewalk paths.*\z'
            $s = $s.TrimEnd()+$nl+$nl+$functions
            Write-Checked $name $s
        } else {
            Write-Host 'Existing local population code preserved.'
        }
    } catch { Write-Warning ("Optional local pedestrian patch not installed: "+$_.Exception.Message) }
    if (-not (Test-Path -LiteralPath (Join-Path $Repo 'game\characters\local\albertico.glb'))) {
        Write-Warning 'Albertico GLB is missing.'
    }
    Write-Host "Core fixes installed. Original files: $backup"
    exit 0
} catch {
    Write-Host $_.Exception.Message
    Write-Host "Earlier successfully validated files were preserved. Backups: $backup"
    exit 1
}
