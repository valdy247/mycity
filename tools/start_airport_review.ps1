param(
    [ValidateSet('arrival','migration','baggage','taxi')][string]$View = 'arrival',
    [switch]$Benchmark,
    [switch]$NoHumanCache,
    [switch]$NoBatching,
    [switch]$Measurement,
    [switch]$Playthrough,
    [switch]$Resume,
    [switch]$ContinueAirport,
    [switch]$Controls,
    [switch]$ClickCapture,
    [string]$LogName = 'airport-review.log'
)
$ErrorActionPreference = 'Stop'
$sourceProject = [IO.Path]::GetFullPath((Join-Path $PSScriptRoot '..\game'))
$reviewProject = 'C:\mycity-review\airport'
$reviewData = Join-Path $env:APPDATA 'MyCityReview\Airport'
$profileName = 'MyCityReview/Airport'
if ($Measurement) {
    $reviewProject = 'C:\mycity-review\airport-benchmark'
    $reviewData = Join-Path $env:APPDATA 'MyCityReview\AirportBenchmark'
    $profileName = 'MyCityReview/AirportBenchmark'
}
if ($Playthrough) {
    $reviewProject = 'C:\mycity-review\airport-playthrough'
    $reviewData = Join-Path $env:APPDATA 'MyCityReview\AirportPlaythrough'
    $profileName = 'MyCityReview/AirportPlaythrough'
}
if ($sourceProject -ne 'C:\mycity\game') { throw 'Unexpected source project.' }
New-Item -ItemType Directory -Path $reviewProject -Force | Out-Null
# Separate configuration, scripts and user data; large immutable assets are
# linked to avoid duplicating audio/characters/web exports on this laptop.
foreach ($folder in Get-ChildItem -LiteralPath $sourceProject -Directory -Force) {
    if ($folder.Name -eq '.godot') { continue }
    $target = Join-Path $reviewProject $folder.Name
    if (-not (Test-Path -LiteralPath $target)) {
        New-Item -ItemType Junction -Path $target -Target $folder.FullName | Out-Null
    }
}
foreach ($file in Get-ChildItem -LiteralPath $sourceProject -File -Force) {
    if ($file.Name -eq 'project.godot') { continue }
    $target = Join-Path $reviewProject $file.Name
    if ($file.Length -gt 2MB) {
        if (-not (Test-Path -LiteralPath $target)) {
            New-Item -ItemType HardLink -Path $target -Target $file.FullName | Out-Null
        }
    } else {
        Copy-Item -LiteralPath $file.FullName -Destination $target -Force
    }
}
$config = [IO.File]::ReadAllText((Join-Path $sourceProject 'project.godot'))
$config = $config.Replace('[application]', "[application]`nconfig/use_custom_user_dir=true`nconfig/custom_user_dir_name=`"$profileName`"")
[IO.File]::WriteAllText((Join-Path $reviewProject 'project.godot'), $config, [Text.UTF8Encoding]::new($false))
$reviewCache = Join-Path $reviewProject '.godot'
New-Item -ItemType Directory -Path $reviewCache -Force | Out-Null
$imports = Join-Path $reviewCache 'imported'
if (-not (Test-Path -LiteralPath $imports)) {
    New-Item -ItemType Junction -Path $imports -Target (Join-Path $sourceProject '.godot\imported') | Out-Null
}
foreach ($name in @('uid_cache.bin','global_script_class_cache.cfg')) {
    $origin = Join-Path $sourceProject ".godot\$name"
    if (Test-Path -LiteralPath $origin) { Copy-Item -LiteralPath $origin -Destination $reviewCache -Force }
}
New-Item -ItemType Directory -Path $reviewData -Force | Out-Null
$originalData = Join-Path $env:APPDATA 'Godot\app_userdata\Valdy Jr TV - The Game'
foreach ($name in @('pilar_atares_edits_v1.json','pilar_home_placement_v3.json','pilar_home_gps.json')) {
    $origin = Join-Path $originalData $name
    $destination = Join-Path $reviewData $name
    if ((Test-Path -LiteralPath $origin) -and -not (Test-Path -LiteralPath $destination)) {
        Copy-Item -LiteralPath $origin -Destination $destination
    }
}
$reviewLog = Join-Path (Split-Path $sourceProject -Parent) $LogName
$godotArgs = @('--path', $reviewProject, '--position', '0,48', '--resolution', '1000x650', '--log-file', $reviewLog,
    '--script', 'res://tests/airport_review.gd', '--', '--airport-review', "--review-view=$View", '--monte-architecture-test')
if ($Benchmark) { $godotArgs += '--review-benchmark' }
if ($NoHumanCache) { $godotArgs += '--no-human-scene-cache' }
if ($NoBatching) { $godotArgs += '--no-airport-batching' }
if ($Resume) { $godotArgs += '--review-resume' }
if ($ContinueAirport) { $godotArgs += '--review-continue' }
if ($Controls -or $ClickCapture) { $godotArgs += '--review-controls' }
if ($ClickCapture) { $godotArgs += '--review-click-capture' }
Write-Output "Review project: $reviewProject"
Write-Output "Review saves: $reviewData"
Write-Output "Log: $reviewLog"
# Visible interactive game window for reviewing the airport.
Start-Process -FilePath 'C:\Godot\godot.exe' -ArgumentList $godotArgs -PassThru | Select-Object Id
