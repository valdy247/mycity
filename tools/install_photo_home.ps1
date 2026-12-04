param([string]$Repo = 'C:\mycity')
$ErrorActionPreference = 'Stop'
Set-Location -LiteralPath $Repo
$base = 'd962a2e67ecf1e117cee2dfa3bea33cb0d140c48'
$revision = '04439b09b155e510c00ea207db6969e1819d1970'
$relative = 'game/cuba_world.gd'
$local = Join-Path $Repo $relative
$work = Join-Path $env:TEMP ('mycity-photo-home-'+[guid]::NewGuid().ToString('N'))
$null = New-Item -ItemType Directory -Path $work
$backup = Join-Path $work 'cuba_world.original.gd'
$candidate = Join-Path $work 'cuba_world.merged.gd'
$utf8 = New-Object System.Text.UTF8Encoding($false)
$nl = [string][char]10
$written = $false
function Normalize-Code([string]$p) {
    $s = [IO.File]::ReadAllText($p).Replace(([string][char]13+[string][char]10),[string][char]10)
    [IO.File]::WriteAllText($p,$s,$utf8)
}
try {
    $localText = [IO.File]::ReadAllText($local)
    if ($localText.Contains('func _photo_home_arch(')) {
        Write-Host 'Photo facade refinement already installed.'
        exit 0
    }
    if ($localText.Contains('func _photo_home_target(')) {
        $base = 'c3996ba9d46064a440c3837dc88d89099dea3ea2'
    } elseif ($localText.Contains('func _photo_home_front(')) {
        $base = '347fe163204fc578d5c60e612b8997af4299aec0'
    }
    foreach ($item in @(@{Ref=$base;Name='base'},@{Ref=$revision;Name='updated'})) {
        $zip = Join-Path $work ($item.Name+'.zip')
        git archive --format=zip "--output=$zip" $item.Ref $relative
        if ($LASTEXITCODE -ne 0) { throw 'Could not extract pinned GitHub source.' }
        Expand-Archive -LiteralPath $zip -DestinationPath (Join-Path $work $item.Name)
    }
    Copy-Item -LiteralPath $local -Destination $backup
    Copy-Item -LiteralPath $local -Destination $candidate
    $old = Join-Path $work "base\$relative"
    $new = Join-Path $work "updated\$relative"
    Normalize-Code $candidate
    Normalize-Code $old
    Normalize-Code $new
    git merge-file --diff3 $candidate $old $new
    if ($LASTEXITCODE -ne 0) { throw "Local changes conflict; no game files modified. Review $candidate" }
    $written = $true
    Copy-Item -LiteralPath $candidate -Destination $local -Force
    $exe = (Get-Command godot -CommandType Application | Select-Object -First 1).Source
    $game = Join-Path $Repo 'game'
    $out = Join-Path $work 'godot.out'
    $err = Join-Path $work 'godot.err'
    $argsLine = '--headless --path "'+$game+'" --check-only --script res://cuba_world.gd'
    $proc = Start-Process -FilePath $exe -ArgumentList $argsLine -Wait -PassThru -NoNewWindow -RedirectStandardOutput $out -RedirectStandardError $err
    $logs = [IO.File]::ReadAllText($out)+$nl+[IO.File]::ReadAllText($err)
    Write-Host $logs
    if ($proc.ExitCode -ne 0 -or $logs -match 'Parse Error|SCRIPT ERROR|Failed to load script') { throw 'Godot validation failed.' }
    Write-Host "Photo house facade installed. Backup: $backup"
    exit 0
} catch {
    if ($written) {
        Copy-Item -LiteralPath $backup -Destination $local -Force
        Write-Host "Original restored: $backup"
    }
    Write-Host $_.Exception.Message
    exit 1
}
