$ErrorActionPreference = 'Stop'
$repo = Split-Path -Parent $PSScriptRoot
$dir = Join-Path $repo 'game\characters\local'
$target = Join-Path $dir 'daniel.glb'
$temp = "$target.download"
$sha = 'e5d6c4c3319e0e45f7715b05605f695295849654'
$url = 'https://raw.githubusercontent.com/927tanmay/react-ai-voice-avatar/fc1398c2f8ba600c3676a5277684ed4f3e2731d7/assets/avatars/aarav.glb'
New-Item -ItemType Directory -Path $dir -Force | Out-Null
function Test-Model([string]$path) {
    if (-not (Test-Path -LiteralPath $path)) { return $false }
    $actual = (& git hash-object --no-filters -- $path).Trim()
    return $LASTEXITCODE -eq 0 -and $actual -eq $sha
}
if (Test-Model $target) {
    Write-Host 'Modelo de Daniel ya instalado y verificado.'
    exit 0
}
try {
    Write-Host 'Descargando el modelo humano de Daniel...'
    Invoke-WebRequest -UseBasicParsing -Uri $url -OutFile $temp
    if (-not (Test-Model $temp)) { throw 'El archivo descargado no coincide con el modelo aprobado.' }
    Move-Item -LiteralPath $temp -Destination $target -Force
    Write-Host 'Modelo humano instalado. Inicia Godot normalmente.'
} finally {
    if (Test-Path -LiteralPath $temp) { Remove-Item -LiteralPath $temp -Force }
}
