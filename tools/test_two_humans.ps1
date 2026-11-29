$ErrorActionPreference = 'Stop'
$repo = Split-Path -Parent $PSScriptRoot
$game = Join-Path $repo 'game'
$daniel = Join-Path $game 'characters\local\daniel.glb'
if (-not (Test-Path -LiteralPath $daniel)) {
    & powershell -NoProfile -ExecutionPolicy Bypass -File (Join-Path $PSScriptRoot 'install_daniel_model.ps1')
    if ($LASTEXITCODE -ne 0 -or -not (Test-Path -LiteralPath $daniel)) { throw 'No se pudo instalar Daniel.' }
}
& (Join-Path $PSScriptRoot 'test_realistic_human.ps1') -InstallOnly
if (-not (Test-Path -LiteralPath (Join-Path $game 'characters\local\human_realistic.glb'))) { throw 'No se pudo instalar protagonista.' }
Write-Host 'Prueba de protagonista y Daniel en la partida existente. V cambia de camara.'
& godot --path $game --fullscreen res://main.tscn -- --test-humans
