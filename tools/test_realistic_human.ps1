param([switch]$InstallOnly)
$ErrorActionPreference = 'Stop'
$repo = Split-Path -Parent $PSScriptRoot
$game = Join-Path $repo 'game'
$local = Join-Path $game 'characters\local'
$target = Join-Path $local 'human_realistic.glb'
New-Item -ItemType Directory -Path $local -Force | Out-Null
function Test-Glb([string]$path) {
    if (-not (Test-Path -LiteralPath $path -PathType Leaf)) { return $false }
    $stream = [IO.File]::OpenRead($path)
    try {
        if ($stream.Length -lt 20) { return $false }
        $reader = New-Object IO.BinaryReader($stream)
        return ($reader.ReadUInt32() -eq 0x46546c67 -and $reader.ReadUInt32() -eq 2 -and $reader.ReadUInt32() -eq $stream.Length)
    } finally { $stream.Dispose() }
}
if (-not (Test-Glb $target)) {
    $tmp = Join-Path ([IO.Path]::GetTempPath()) ('mycity-human-' + [guid]::NewGuid().ToString('N'))
    New-Item -ItemType Directory -Path $tmp | Out-Null
    try {
        $url = 'https://shapeweld.com/media/vrm/rocketbox-male-adult-08/rocketbox-male-adult-08.zip?v=20261124'
        $zip = Join-Path $tmp 'model.zip'
        Write-Host 'Descargando modelo 3D Rocketbox Male Adult 08 (aprox. 11 MB)...'
        Invoke-WebRequest -UseBasicParsing -Uri $url -OutFile $zip
        $expanded = Join-Path $tmp 'expanded'
        Expand-Archive -LiteralPath $zip -DestinationPath $expanded -Force
        $model = Get-ChildItem -LiteralPath $expanded -Recurse -File | Where-Object { $_.Extension -in '.vrm','.glb' } | Select-Object -First 1
        if (-not $model -or -not (Test-Glb $model.FullName)) { throw 'La descarga no contiene un VRM/glTF binario valido.' }
        # VRM 0.x is a GLB 2.0 container with optional VRM metadata.
        Copy-Item -LiteralPath $model.FullName -Destination $target -Force
        Get-ChildItem -LiteralPath $expanded -Recurse -File | Where-Object { $_.Name -match 'licen[cs]e|copyright|notice' } | ForEach-Object {
            Copy-Item -LiteralPath $_.FullName -Destination (Join-Path $local ('human_realistic_' + $_.Name)) -Force
        }
        @('Microsoft Rocketbox Male Adult 08 - MIT, Copyright (c) 2020 Microsoft','https://github.com/microsoft/Microsoft-Rocketbox','VRM conversion: https://shapeweld.com/free-vrm-models/rocketbox-male-adult-08','See also ../ROCKETBOX_LICENSE.txt') | Set-Content -LiteralPath (Join-Path $local 'human_realistic_source.txt')
    } finally { Remove-Item -LiteralPath $tmp -Recurse -Force }
}
if ($InstallOnly) { return }
Write-Host 'Abriendo visor independiente. No se cargara la partida.'
& godot --path $game --fullscreen --script res://human_realistic_preview.gd
