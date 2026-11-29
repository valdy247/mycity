param([switch]$Resume,[switch]$InstallOnly)
$ErrorActionPreference = 'Stop'
$repo = Split-Path -Parent $PSScriptRoot
$game = Join-Path $repo 'game'
$local = Join-Path $game 'characters\local'
New-Item -ItemType Directory -Path $local -Force | Out-Null
[Net.ServicePointManager]::SecurityProtocol = [Net.SecurityProtocolType]::Tls12
$assets = [ordered]@{
    officer = 'rocketbox-business-female-01'
    driver = 'rocketbox-male-adult-07'
    worker = 'rocketbox-delivery-male-01'
    male_02 = 'rocketbox-male-adult-02'
    male_16 = 'rocketbox-male-adult-16'
    female_01 = 'rocketbox-female-adult-01'
    female_17 = 'rocketbox-female-adult-17'
}
function Test-Glb([string]$path) {
    if (-not (Test-Path -LiteralPath $path -PathType Leaf)) { return $false }
    $stream = [IO.File]::OpenRead($path)
    try {
        if ($stream.Length -lt 20) { return $false }
        $reader = New-Object IO.BinaryReader($stream)
        return ($reader.ReadUInt32() -eq 0x46546c67 -and $reader.ReadUInt32() -eq 2 -and $reader.ReadUInt32() -eq $stream.Length)
    } finally { $stream.Dispose() }
}
$i = 0
foreach ($entry in $assets.GetEnumerator()) {
    $i++
    $target = Join-Path $local ('airport_' + $entry.Key + '.glb')
    if (Test-Glb $target) { Write-Host "[$i/7] $($entry.Key) ya instalado"; continue }
    $slug = $entry.Value
    $tmp = Join-Path ([IO.Path]::GetTempPath()) ('mycity-airport-' + [guid]::NewGuid().ToString('N'))
    New-Item -ItemType Directory -Path $tmp -Force | Out-Null
    try {
        $zip = Join-Path $tmp 'model.zip'
        $url = "https://shapeweld.com/media/vrm/$slug/$slug.zip"
        Write-Host "[$i/7] Descargando $slug ..."
        try { Invoke-WebRequest -UseBasicParsing -Uri $url -OutFile $zip } catch {
            Invoke-WebRequest -UseBasicParsing -Uri ($url + '?v=20261124') -OutFile $zip
        }
        $expanded = Join-Path $tmp 'expanded'
        Expand-Archive -LiteralPath $zip -DestinationPath $expanded -Force
        $model = Get-ChildItem -LiteralPath $expanded -Recurse -File | Where-Object { $_.Extension -in '.vrm','.glb' } | Select-Object -First 1
        if (-not $model -or -not (Test-Glb $model.FullName)) { throw "Archivo 3D invalido: $slug" }
        Get-ChildItem -LiteralPath $expanded -Recurse -File | Where-Object { $_.Name -match 'licen[cs]e|copyright|notice' } | ForEach-Object {
            Copy-Item -LiteralPath $_.FullName -Destination (Join-Path $local ('airport_' + $entry.Key + '_' + $_.Name)) -Force
        }
        @('Microsoft Rocketbox - MIT, Copyright (c) 2020 Microsoft','https://github.com/microsoft/Microsoft-Rocketbox',"https://shapeweld.com/free-vrm-models/$slug",'See also ../ROCKETBOX_LICENSE.txt') | Set-Content -LiteralPath (Join-Path $local ('airport_' + $entry.Key + '_source.txt'))
        Copy-Item -LiteralPath $model.FullName -Destination $target -Force
    } finally { Remove-Item -LiteralPath $tmp -Recurse -Force }
}
Write-Host 'Todos los modelos instalados. F7 compara humanos animados, estaticos y clasicos.'
if ($InstallOnly) { return }
if ($Resume) {
    & godot --path $game --fullscreen res://airport.tscn
} else {
    Write-Host 'Reinicio completo: MyCity respaldara los archivos de progreso antes de comenzar.'
    & godot --path $game --fullscreen res://airport.tscn -- --new-story
}
