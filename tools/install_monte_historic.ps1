param([string]$Repo = 'C:\mycity')
$ErrorActionPreference = 'Stop'
Set-Location -LiteralPath $Repo
$old = '4a137f60ae7516208464fcc4fd7fef2697cb9b7a^'
$new = 'd54cdfcc63c766434f45689d05f1149c68915614'
$worldText = [IO.File]::ReadAllText((Join-Path $Repo 'game\cuba_world.gd'))
$textureText = [IO.File]::ReadAllText((Join-Path $Repo 'game\havana_textures.gd'))
$hasWorld = $worldText.Contains('func _historic_monte_scope(')
$hasTexture = $textureText.Contains('"historic_plaster"')
if ($hasWorld -ne $hasTexture) {
    Write-Host 'Partial previous Monte install detected. No files changed.'
    exit 1
}
if ($hasWorld) { $old = '43e8135e862d97cd48246f9c7b0ec723881d1a52' }
if ($worldText.Contains('func _historic_calzada(')) { $old = '7e4cdece89dc0a0f10682729abe75705aeba0931' }
if ($worldText.Contains('func _historic_window(')) { $old = $new }
$paths = @('game/cuba_world.gd','game/havana_textures.gd')
$work = Join-Path $env:TEMP ('mycity-monte-historic-'+[guid]::NewGuid().ToString('N'))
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
    foreach ($script in @('cuba_world.gd','havana_textures.gd')) {
        $out = Join-Path $work ($script+'.out.txt')
        $err = Join-Path $work ($script+'.err.txt')
        $argsLine = '--headless --path "'+$game+'" --check-only --script res://'+$script
        $proc = Start-Process -FilePath $exe -ArgumentList $argsLine -Wait -PassThru -NoNewWindow -RedirectStandardOutput $out -RedirectStandardError $err
        $logs = ([IO.File]::ReadAllText($out))+([string][char]10)+([IO.File]::ReadAllText($err))
        Write-Host $logs
        if ($proc.ExitCode -ne 0 -or $logs -match 'Parse Error|SCRIPT ERROR|Failed to load script') { throw "Godot validation failed: $script" }
    }
    Write-Host "Monte historic installed. Original files: $backup"
    exit 0
} catch {
    if ($written) {
        foreach ($relative in $paths) {
            $name = Split-Path $relative -Leaf
            Copy-Item -LiteralPath (Join-Path $backup $name) -Destination (Join-Path $Repo $relative) -Force
        }
        Write-Host "Original files restored: $backup"
    }
    Write-Host $_.Exception.Message
    exit 1
}
