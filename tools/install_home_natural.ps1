param([string]$Repo = 'C:\mycity')
$ErrorActionPreference = 'Stop'
Set-Location -LiteralPath $Repo
$utf8 = New-Object System.Text.UTF8Encoding($false)
$nl = [string][char]10
$tab = [string][char]9
$base = '9253e5e727235b325e809d79d75c9e3a98e5bc5b'
$work = Join-Path $env:TEMP ('mycity-home-natural-'+[guid]::NewGuid().ToString('N'))
$null = New-Item -ItemType Directory -Path $work
$zip = Join-Path $work 'source.zip'
$source = Join-Path $work 'source'
$backup = Join-Path $work 'backup'
$null = New-Item -ItemType Directory -Path $backup
$names = @('home_garage.gd','arrival_story.gd','main.gd')
$written = $false
function Read-Code([string]$p) {
    return [IO.File]::ReadAllText($p).Replace(([string][char]13+[string][char]10),[string][char]10)
}
function One([string]$s,[string]$pattern) {
    $m = [regex]::Matches($s,$pattern)
    if ($m.Count -ne 1) { throw "Expected one anchor, got $($m.Count): $pattern" }
    return $m[0]
}
function Patch([string]$s,[string]$pattern,[string]$replacement) {
    $m = One $s $pattern
    return $s.Substring(0,$m.Index)+$replacement+$s.Substring($m.Index+$m.Length)
}
function Get-CodeSection([string]$s,[string]$pattern) {
    return (One $s $pattern).Value
}
try {
    git archive --format=zip "--output=$zip" $base game/home_garage.gd game/arrival_story.gd game/main.gd
    if ($LASTEXITCODE -ne 0) { throw 'Could not extract verified source commit.' }
    Expand-Archive -LiteralPath $zip -DestinationPath $source
    $local = @{}; $remote = @{}
    foreach ($n in $names) {
        $local[$n] = Read-Code (Join-Path $Repo "game\$n")
        $remote[$n] = Read-Code (Join-Path $source "game\$n")
    }
    $h = $local['home_garage.gd']; $hr = $remote['home_garage.gd']
    $a = $local['arrival_story.gd']; $ar = $remote['arrival_story.gd']
    $m = $local['main.gd']; $mr = $remote['main.gd']
    $installed = @($h.Contains('func _model_natural_bed('),$a.Contains('func _home_side_allowed('),$m.Contains('arrival_story.home_side_space()'))
    if ($installed -contains $true) {
        if ($installed -contains $false) { throw 'Partial previous installation: no files modified.' }
        Write-Host 'Home natural update already installed.'
        exit 0
    }
    $furniture = '(?ms)^func _model_rental_furniture\([^\n]*\n.*?(?=^func )'
    $bed = '(?ms)^\t\t"cama":\n.*?(?=^\t\t"armario":)'
    $section = Get-CodeSection $h $furniture
    $newSection = Patch $section $bed (Get-CodeSection (Get-CodeSection $hr $furniture) $bed)
    $h = Patch $h $furniture $newSection
    $h = Patch $h 'floor_image = Image\.create\(FLOOR_COLS\*3,FLOOR_ROWS\*3,false,Image\.FORMAT_RGBA8\)' 'floor_image = Image.create(FLOOR_COLS*16,FLOOR_ROWS*16,false,Image.FORMAT_RGBA8)'
    $filter = '(?m)^\tmat\.albedo_texture = floor_texture\n\tmat\.texture_filter = BaseMaterial3D\.TEXTURE_FILTER_NEAREST'
    $h = Patch $h $filter ($tab+'mat.albedo_texture = floor_texture'+$nl+$tab+'mat.texture_filter = BaseMaterial3D.TEXTURE_FILTER_LINEAR')
    $marks = '(?ms)^func _refresh_floor_marks\(\) -> void:\n.*?(?=^func _floor_mark\()'
    $h = Patch $h $marks (Get-CodeSection $hr $marks)
    $h += $nl + (Get-CodeSection $hr '(?ms)^# The existing bed collision, saved position.*\z')
    $interact = '(?ms)^func interact\(\) -> void:\n.*?(?=^\tif phase=="investment")'
    $a = Patch $a $interact (Get-CodeSection $ar $interact)
    $look = '(?ms)^func handle_look\(relative: Vector2\) -> void:\n.*?(?=^\tif phase=="approach")'
    $a = Patch $a $look (Get-CodeSection $ar $look)
    $tick = '(?ms)^\t_update_bag_markers\(\)\n.*?(?=^\tmatch phase:)'
    $a = Patch $a $tick (Get-CodeSection $ar $tick)
    $beforeMat = One $a '(?m)^func _mat\(color: Color\)'
    $prefix = $a.Substring(0,$beforeMat.Index)
    $funcs = [regex]::Matches($prefix,'(?m)^func [^\n]+')
    if ($funcs[$funcs.Count-1].Value -ne 'func tick(delta: float) -> void:') { throw 'Unexpected arrival tick boundary.' }
    $extra = Get-CodeSection $ar '(?ms)^\tif _home_side_allowed\(\) and not _home_story_target\(\):\n.*?(?=^func _mat\(color: Color\))'
    $a = $prefix.TrimEnd([char]10)+$nl+$extra+$a.Substring($beforeMat.Index)
    $a += $nl+(Get-CodeSection $ar '(?ms)^# Free household interactions do not advance.*\z')
    $touch = '(?ms)^func touch_action\(key: Key\) -> void:\n.*?(?=^\tif touch_blocked\(\): return)'
    $m = Patch $m $touch (Get-CodeSection $mr $touch)
    $key = '(?ms)^\tif arrival_story!=null and arrival_story\.active\(\) and event is InputEventKey:\n.*?(?=^\tif player!=null and \(event is InputEventScreenTouch)'
    $m = Patch $m $key (Get-CodeSection $mr $key)
    $new = @{'home_garage.gd'=$h;'arrival_story.gd'=$a;'main.gd'=$m}
    foreach ($n in $names) {
        Copy-Item -LiteralPath (Join-Path $Repo "game\$n") -Destination (Join-Path $backup $n)
    }
    $written = $true
    foreach ($n in $names) {
        [IO.File]::WriteAllText((Join-Path $Repo "game\$n"),$new[$n],$utf8)
    }
    $exe = (Get-Command godot -CommandType Application | Select-Object -First 1).Source
    if (-not $exe) { throw 'Godot executable not found.' }
    $game = Join-Path $Repo 'game'
    $out = Join-Path $work 'godot-out.txt'
    $err = Join-Path $work 'godot-error.txt'
    $argsLine = '--headless --path "'+$game+'" --check-only --script res://main.gd'
    $process = Start-Process -FilePath $exe -ArgumentList $argsLine -Wait -PassThru -NoNewWindow -RedirectStandardOutput $out -RedirectStandardError $err
    $logs = ((Get-Content -LiteralPath $out -Raw)+$nl+(Get-Content -LiteralPath $err -Raw))
    Write-Host $logs
    if ($process.ExitCode -ne 0 -or $logs -match 'Parse Error|SCRIPT ERROR|Failed to load script') { throw 'Godot validation failed.' }
    Write-Host "Installed. Backups: $backup"
    exit 0
} catch {
    if ($written) {
        foreach ($n in $names) {
            Copy-Item -LiteralPath (Join-Path $backup $n) -Destination (Join-Path $Repo "game\$n") -Force
        }
        Write-Host "Original files restored from $backup"
    }
    Write-Host $_.Exception.Message
    exit 1
}
