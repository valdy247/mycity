param([string]$Repo = 'C:\mycity')
$ErrorActionPreference = 'Stop'
Set-Location -LiteralPath $Repo
$old = 'b724b40bc6dc8c974236176feb3606caa9497d04'
$new = 'd962a2e67ecf1e117cee2dfa3bea33cb0d140c48'
$paths = @('game/business_mission.gd','game/city_human_visual.gd','game/monte_pedestrians.gd','game/cuba_world.gd')
$work = Join-Path $env:TEMP ('mycity-arrival-sync-'+[guid]::NewGuid().ToString('N'))
$null = New-Item -ItemType Directory -Path $work
$backup = Join-Path $work 'backup'
$merged = Join-Path $work 'merged'
$null = New-Item -ItemType Directory -Path $backup,$merged
$written = $false
$utf8 = New-Object System.Text.UTF8Encoding($false)
function Normalize-Code([string]$p) {
    $s = [IO.File]::ReadAllText($p).Replace(([string][char]13+[string][char]10),[string][char]10)
    [IO.File]::WriteAllText($p,$s,$utf8)
}
try {
    foreach ($item in @(@{Ref=$old;Name='base'},@{Ref=$new;Name='updated'})) {
        $zip = Join-Path $work ($item.Name+'.zip')
        git archive --format=zip "--output=$zip" $item.Ref @paths
        if ($LASTEXITCODE -ne 0) { throw 'Could not extract the pinned GitHub revision.' }
        Expand-Archive -LiteralPath $zip -DestinationPath (Join-Path $work $item.Name)
    }
    foreach ($relative in $paths) {
        $name = Split-Path $relative -Leaf
        $local = Join-Path $Repo $relative
        $original = Join-Path $backup $name
        $candidate = Join-Path $merged $name
        $baseFile = Join-Path (Join-Path $work 'base') $relative
        $updated = Join-Path (Join-Path $work 'updated') $relative
        if (-not (Test-Path -LiteralPath $local)) {
            if ($name -ne 'city_human_visual.gd') { throw "Missing required file: $relative" }
            Copy-Item -LiteralPath $updated -Destination $candidate
            continue
        }
        Copy-Item -LiteralPath $local -Destination $original
        Copy-Item -LiteralPath $local -Destination $candidate
        Normalize-Code $candidate
        Normalize-Code $baseFile
        Normalize-Code $updated
        # Merge into a temporary copy, not into the worktree or Git index.
        git merge-file --diff3 $candidate $baseFile $updated
        if ($LASTEXITCODE -ne 0) { throw "Conflict in $relative. Local project unchanged. Review $candidate" }
    }
    $written = $true
    foreach ($relative in $paths) {
        $name = Split-Path $relative -Leaf
        Copy-Item -LiteralPath (Join-Path $merged $name) -Destination (Join-Path $Repo $relative) -Force
    }
    $exe = (Get-Command godot -CommandType Application | Select-Object -First 1).Source
    $game = Join-Path $Repo 'game'
    foreach ($script in @('business_mission.gd','city_human_visual.gd','monte_pedestrians.gd','cuba_world.gd')) {
        $out = Join-Path $work ($script+'.out.txt')
        $err = Join-Path $work ($script+'.err.txt')
        $argsLine = '--headless --path "'+$game+'" --check-only --script res://'+$script
        $proc = Start-Process -FilePath $exe -ArgumentList $argsLine -Wait -PassThru -NoNewWindow -RedirectStandardOutput $out -RedirectStandardError $err
        $logs = ([IO.File]::ReadAllText($out))+([string][char]10)+([IO.File]::ReadAllText($err))
        Write-Host $logs
        if ($proc.ExitCode -ne 0 -or $logs -match 'Parse Error|SCRIPT ERROR|Failed to load script') { throw "Godot validation failed: $script" }
    }
    if (-not (Test-Path -LiteralPath (Join-Path $Repo 'game\characters\local\albertico.glb'))) {
        Write-Warning 'Albertico GLB is missing. His real model cannot appear until the asset is installed.'
    }
    Write-Host "Arrival sync and pedestrian update installed. Original files: $backup"
    exit 0
} catch {
    if ($written) {
        foreach ($relative in $paths) {
            $name = Split-Path $relative -Leaf
            if (Test-Path -LiteralPath (Join-Path $backup $name)) {
                Copy-Item -LiteralPath (Join-Path $backup $name) -Destination (Join-Path $Repo $relative) -Force
            } elseif ($name -eq 'city_human_visual.gd') {
                Remove-Item -LiteralPath (Join-Path $Repo $relative) -Force -ErrorAction SilentlyContinue
            }
        }
        Write-Host "Original files restored: $backup"
    }
    Write-Host $_.Exception.Message
    exit 1
}
