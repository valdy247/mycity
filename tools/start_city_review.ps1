[CmdletBinding()]
param(
    [switch]$PrepareOnly,
    [switch]$Benchmark,
    [switch]$PortalDetail,
    [string]$SourceProfilePath = (Join-Path $env:APPDATA 'MyCityReview\AirportPlaythrough')
)

$ErrorActionPreference = 'Stop'
$sourceProject = [IO.Path]::GetFullPath((Join-Path $PSScriptRoot '..\game'))
$reviewRoot = 'C:\mycity-review'
$reviewProject = Join-Path $reviewRoot 'city-fly-review'
$profileRoot = Join-Path $env:APPDATA 'MyCityReview'
$reviewData = Join-Path $profileRoot 'CityFlyReview'
$profileName = 'MyCityReview/CityFlyReview'
$godotPath = 'C:\Godot\godot.exe'
$logPath = Join-Path (Split-Path $sourceProject -Parent) 'city-fly-review.log'

function Get-NormalizedPath([string]$Path) {
    $normalized = [IO.Path]::GetFullPath($Path)
    if ($normalized -eq [IO.Path]::GetPathRoot($normalized)) { return $normalized }
    return $normalized.TrimEnd('\', '/')
}

function Assert-RealDirectory([string]$Path) {
    if (!(Test-Path -LiteralPath $Path)) { return }
    $item = Get-Item -LiteralPath $Path -Force
    if (!$item.PSIsContainer -or ($item.Attributes -band [IO.FileAttributes]::ReparsePoint)) {
        throw "Expected a real directory, not a file or link: $Path"
    }
}

function Ensure-Junction([string]$Path, [string]$Target) {
    if (!(Test-Path -LiteralPath $Target -PathType Container)) {
        throw "Junction source directory is missing: $Target"
    }
    if (Test-Path -LiteralPath $Path) {
        $item = Get-Item -LiteralPath $Path -Force
        $linkTargets = @($item.Target)
        if (!$item.PSIsContainer -or $item.LinkType -ne 'Junction' -or
            $linkTargets.Count -ne 1 -or
            (Get-NormalizedPath $linkTargets[0]) -ne (Get-NormalizedPath $Target)) {
            throw "Existing review directory does not link to the expected source: $Path"
        }
        return
    }
    New-Item -ItemType Junction -Path $Path -Target $Target | Out-Null
}

function Copy-ReviewFile([string]$Origin, [string]$Destination) {
    if (Test-Path -LiteralPath $Destination) {
        $item = Get-Item -LiteralPath $Destination -Force
        if ($item.PSIsContainer -or ($item.Attributes -band [IO.FileAttributes]::ReparsePoint)) {
            throw "Expected a regular review file: $Destination"
        }
        $originItem = Get-Item -LiteralPath $Origin -Force
        if ($item.Length -eq $originItem.Length -and
            $item.LastWriteTimeUtc.Ticks -eq $originItem.LastWriteTimeUtc.Ticks) {
            return
        }
    }
    # Replace the destination entry rather than writing through a pre-existing
    # hard link. Copies and temporary files stay inside the isolated review.
    $temporary = $Destination + '.' + [Guid]::NewGuid().ToString('N') + '.tmp'
    [IO.File]::Copy($Origin, $temporary, $false)
    if ([IO.File]::Exists($Destination)) {
        [IO.File]::Replace($temporary, $Destination, [NullString]::Value)
    } else {
        [IO.File]::Move($temporary, $Destination)
    }
}

function Quote-WindowsArgument([string]$Value) {
    $escaped = [regex]::Replace($Value, '(\\*)"', '$1$1\"')
    $escaped = [regex]::Replace($escaped, '(\\+)$', '$1$1')
    return '"' + $escaped + '"'
}

if ($sourceProject -ne 'C:\mycity\game') { throw 'Unexpected source project.' }
$sourceData = Get-NormalizedPath $SourceProfilePath
if ($sourceData -eq (Get-NormalizedPath $reviewData) -or
    $sourceData.StartsWith((Get-NormalizedPath $reviewData) + '\', [StringComparison]::OrdinalIgnoreCase)) {
    throw 'Source and city-review profiles must be separate.'
}
if (!(Test-Path -LiteralPath $sourceData -PathType Container)) {
    throw "Source profile directory is missing: $sourceData"
}
foreach ($requiredFile in @('project.godot', 'tests\tejas_opposite_preview.gd')) {
    if (!(Test-Path -LiteralPath (Join-Path $sourceProject $requiredFile) -PathType Leaf)) {
        throw "Required city-preview file is missing: $requiredFile"
    }
}
if (!(Test-Path -LiteralPath $godotPath -PathType Leaf)) { throw "Godot is missing: $godotPath" }
foreach ($directory in @($sourceProject, $sourceData, $reviewRoot, $reviewProject, $profileRoot, $reviewData)) {
    Assert-RealDirectory $directory
}
if (!$PrepareOnly) {
    $activeGodot = @(Get-Process | Where-Object { $_.ProcessName -like 'godot*' })
    if ($activeGodot.Count -gt 0) {
        throw 'Cierra la ventana actual del juego o de Godot antes de abrir la revision de ciudad. No se cerrara automaticamente.'
    }
}

New-Item -ItemType Directory -Path $reviewProject -Force | Out-Null
foreach ($folder in Get-ChildItem -LiteralPath $sourceProject -Directory -Force) {
    if ($folder.Name -eq '.godot') { continue }
    Ensure-Junction (Join-Path $reviewProject $folder.Name) $folder.FullName
}
foreach ($file in Get-ChildItem -LiteralPath $sourceProject -File -Force) {
    if ($file.Name -eq 'project.godot') { continue }
    Copy-ReviewFile $file.FullName (Join-Path $reviewProject $file.Name)
}

$configPath = Join-Path $reviewProject 'project.godot'
if (Test-Path -LiteralPath $configPath) {
    $configItem = Get-Item -LiteralPath $configPath -Force
    if ($configItem.PSIsContainer -or ($configItem.Attributes -band [IO.FileAttributes]::ReparsePoint)) {
        throw "Expected a regular review configuration file: $configPath"
    }
}
$config = [IO.File]::ReadAllText((Join-Path $sourceProject 'project.godot'))
if ([regex]::Matches($config, '(?m)^\[application\]\s*$').Count -ne 1) {
    throw 'Expected exactly one application section in project.godot.'
}
$config = [regex]::Replace($config, '(?m)^config/(?:use_custom_user_dir|custom_user_dir_name)=.*\r?\n?', '')
$config = $config.Replace('[application]', "[application]`nconfig/use_custom_user_dir=true`nconfig/custom_user_dir_name=`"$profileName`"")
$temporaryConfig = Join-Path $reviewProject ('project.' + [Guid]::NewGuid().ToString('N') + '.tmp')
[IO.File]::WriteAllText($temporaryConfig, $config, [Text.UTF8Encoding]::new($false))
if ([IO.File]::Exists($configPath)) {
    [IO.File]::Replace($temporaryConfig, $configPath, [NullString]::Value)
} else {
    [IO.File]::Move($temporaryConfig, $configPath)
}

$reviewCache = Join-Path $reviewProject '.godot'
Assert-RealDirectory $reviewCache
New-Item -ItemType Directory -Path $reviewCache -Force | Out-Null
Ensure-Junction (Join-Path $reviewCache 'imported') (Join-Path $sourceProject '.godot\imported')
foreach ($name in @('uid_cache.bin', 'global_script_class_cache.cfg')) {
    $origin = Join-Path $sourceProject ".godot\$name"
    if (Test-Path -LiteralPath $origin -PathType Leaf) {
        Copy-ReviewFile $origin (Join-Path $reviewCache $name)
    }
}

New-Item -ItemType Directory -Path $reviewData -Force | Out-Null
# Deliberate whitelist: geography and placed objects only. No adaptation,
# chapters, mission checkpoints, review commands, or compiled caches are copied.
$geometryFiles = @(
    'pilar_atares_edits_v1.json',
    'pilar_atares_objects_v1.json',
    'pilar_home_gps.json',
    'pilar_home_placement_v3.json'
)
$copiedGeometry = 0
foreach ($name in $geometryFiles) {
    $origin = Join-Path $sourceData $name
    if (Test-Path -LiteralPath $origin -PathType Leaf) {
        Copy-ReviewFile $origin (Join-Path $reviewData $name)
        $copiedGeometry += 1
    }
}

Write-Output "Ciudad: $reviewProject"
Write-Output "Perfil aislado: $reviewData | geometria copiada: $copiedGeometry"
Write-Output "Registro: $logPath"
if ($PrepareOnly) { return }

$arguments = @(
    '--path', $reviewProject,
    '--position', '0,48',
    '--resolution', '1000x650',
    '--rendering-method', 'gl_compatibility',
    '--log-file', $logPath,
    '--script', 'res://tests/tejas_opposite_preview.gd',
    '--', '--monte-architecture-test'
)
if ($Benchmark) { $arguments += '--benchmark' }
if ($PortalDetail) { $arguments += '--portal-detail' }
$argumentLine = ($arguments | ForEach-Object { Quote-WindowsArgument $_ }) -join ' '
# Visible is intentional: the user requested an interactive city inspection.
$process = Start-Process -FilePath $godotPath -ArgumentList $argumentLine -PassThru
Write-Output "Godot PID: $($process.Id)"
