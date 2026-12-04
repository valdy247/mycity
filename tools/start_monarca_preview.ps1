[CmdletBinding()]
param(
    [switch]$PrepareOnly,
    [switch]$Benchmark,
    [switch]$CaptureOnce,
    [switch]$CaptureFace,
    [switch]$MotionReview,
    [switch]$FaceReview,
    [switch]$FaceView
)

$ErrorActionPreference = 'Stop'
$sourceProject = [IO.Path]::GetFullPath((Join-Path $PSScriptRoot '..\game'))
$reviewRoot = 'C:\mycity-review'
$previewProject = Join-Path $reviewRoot 'monarca-preview'
$profileRoot = Join-Path $env:APPDATA 'MyCityReview'
$previewData = Join-Path $profileRoot 'MonarcaPilot'
$profileName = 'MyCityReview/MonarcaPilot'
$godotPath = 'C:\Godot\godot.exe'
$logPath = Join-Path (Split-Path $sourceProject -Parent) 'monarca-preview.log'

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

function Assert-RegularFile([string]$Path) {
    if (!(Test-Path -LiteralPath $Path)) { return }
    $item = Get-Item -LiteralPath $Path -Force
    if ($item.PSIsContainer -or ($item.Attributes -band [IO.FileAttributes]::ReparsePoint)) {
        throw "Expected a regular preview file: $Path"
    }
}

function Ensure-Junction([string]$Path, [string]$Target) {
    if (!(Test-Path -LiteralPath $Target -PathType Container)) {
        throw "Junction source is missing: $Target"
    }
    if (Test-Path -LiteralPath $Path) {
        $item = Get-Item -LiteralPath $Path -Force
        $linkTargets = @($item.Target)
        if (!$item.PSIsContainer -or $item.LinkType -ne 'Junction' -or
            $linkTargets.Count -ne 1 -or
            (Get-NormalizedPath $linkTargets[0]) -ne (Get-NormalizedPath $Target)) {
            throw "Existing preview junction has an unexpected target: $Path"
        }
        return
    }
    New-Item -ItemType Junction -Path $Path -Target $Target | Out-Null
}

function Publish-PreviewFile([string]$Temporary, [string]$Destination) {
    if ([IO.File]::Exists($Destination)) {
        [IO.File]::Replace($Temporary, $Destination, [NullString]::Value)
    } else {
        [IO.File]::Move($Temporary, $Destination)
    }
}

function Copy-PreviewFile([string]$Origin, [string]$Destination) {
    Assert-RegularFile $Destination
    if ([IO.File]::Exists($Destination)) {
        $sourceItem = Get-Item -LiteralPath $Origin -Force
        $targetItem = Get-Item -LiteralPath $Destination -Force
        if ($sourceItem.Length -eq $targetItem.Length -and
            (Get-FileHash -LiteralPath $Origin -Algorithm SHA256).Hash -eq
            (Get-FileHash -LiteralPath $Destination -Algorithm SHA256).Hash) {
            return
        }
    }
    # Atomic replacement never writes through a pre-existing hard link.
    $temporary = $Destination + '.' + [Guid]::NewGuid().ToString('N') + '.tmp'
    [IO.File]::Copy($Origin, $temporary, $false)
    Publish-PreviewFile $temporary $Destination
}

function Quote-WindowsArgument([string]$Value) {
    $escaped = [regex]::Replace($Value, '(\\*)"', '$1$1\"')
    $escaped = [regex]::Replace($escaped, '(\\+)$', '$1$1')
    return '"' + $escaped + '"'
}

if ($sourceProject -ne 'C:\mycity\game') { throw 'Unexpected source project.' }
foreach ($directory in @($sourceProject, $reviewRoot, $previewProject, $profileRoot, $previewData)) {
    Assert-RealDirectory $directory
}
foreach ($name in @('project.godot', 'tests\monarca_preview.gd')) {
    if (!(Test-Path -LiteralPath (Join-Path $sourceProject $name) -PathType Leaf)) {
        throw "Required preview file is missing: $name"
    }
}
if (!(Test-Path -LiteralPath $godotPath -PathType Leaf)) { throw "Godot is missing: $godotPath" }
if (!$PrepareOnly) {
    # Unreal and unrelated applications are deliberately left alone.
    if (@(Get-Process | Where-Object { $_.ProcessName -like 'godot*' }).Count -gt 0) {
        throw 'Cierra la ventana actual de Godot antes de abrir El Monarca. No se cerrara ninguna aplicacion automaticamente.'
    }
    $modelPath = Join-Path $sourceProject 'characters\monarca\monarca_mobile.glb'
    if (!(Test-Path -LiteralPath $modelPath -PathType Leaf)) {
        throw 'El modelo de El Monarca aun no esta preparado.'
    }
    $stream = [IO.File]::OpenRead($modelPath)
    try {
        if ($stream.Length -lt 20) { throw 'El GLB de El Monarca esta incompleto.' }
        $reader = [IO.BinaryReader]::new($stream)
        if ($reader.ReadUInt32() -ne 0x46546c67 -or $reader.ReadUInt32() -ne 2 -or $reader.ReadUInt32() -ne $stream.Length) {
            throw 'El GLB de El Monarca no es un contenedor GLB 2.0 completo.'
        }
    } finally {
        $stream.Dispose()
    }
}

New-Item -ItemType Directory -Path $previewProject -Force | Out-Null
foreach ($folder in Get-ChildItem -LiteralPath $sourceProject -Directory -Force) {
    if ($folder.Name -eq '.godot') { continue }
    Ensure-Junction (Join-Path $previewProject $folder.Name) $folder.FullName
}
foreach ($file in Get-ChildItem -LiteralPath $sourceProject -File -Force) {
    if ($file.Name -eq 'project.godot') { continue }
    Copy-PreviewFile $file.FullName (Join-Path $previewProject $file.Name)
}
$config = [IO.File]::ReadAllText((Join-Path $sourceProject 'project.godot'))
if ([regex]::Matches($config, '(?m)^\[application\]\s*$').Count -ne 1) {
    throw 'Expected exactly one application section in project.godot.'
}
$config = [regex]::Replace($config, '(?m)^config/(?:use_custom_user_dir|custom_user_dir_name)=.*\r?\n?', '')
$config = $config.Replace('[application]', "[application]`nconfig/use_custom_user_dir=true`nconfig/custom_user_dir_name=`"$profileName`"")
$configPath = Join-Path $previewProject 'project.godot'
Assert-RegularFile $configPath
if (![IO.File]::Exists($configPath) -or [IO.File]::ReadAllText($configPath) -cne $config) {
    $temporaryConfig = Join-Path $previewProject ('project.' + [Guid]::NewGuid().ToString('N') + '.tmp')
    [IO.File]::WriteAllText($temporaryConfig, $config, [Text.UTF8Encoding]::new($false))
    Publish-PreviewFile $temporaryConfig $configPath
}
$cache = Join-Path $previewProject '.godot'
Assert-RealDirectory $cache
New-Item -ItemType Directory -Path $cache -Force | Out-Null
Ensure-Junction (Join-Path $cache 'imported') (Join-Path $sourceProject '.godot\imported')
foreach ($name in @('uid_cache.bin', 'global_script_class_cache.cfg')) {
    $origin = Join-Path $sourceProject ".godot\$name"
    if (Test-Path -LiteralPath $origin -PathType Leaf) { Copy-PreviewFile $origin (Join-Path $cache $name) }
}
# This standalone studio has no need for gameplay data or checkpoint copies.
New-Item -ItemType Directory -Path $previewData -Force | Out-Null
Write-Output "Tu personaje: $previewProject"
Write-Output "Perfil aislado: $previewData"
Write-Output "Registro: $logPath"
if ($PrepareOnly) { return }

$arguments = @(
    '--path', $previewProject,
    '--position', '0,48',
    '--resolution', '1000x650',
    '--rendering-method', 'gl_compatibility',
    '--log-file', $logPath,
    '--script', 'res://tests/monarca_preview.gd',
    '--'
)
if ($Benchmark) { $arguments += '--benchmark' }
if ($CaptureOnce) { $arguments += '--capture-once' }
if ($CaptureFace) { $arguments += '--capture-face' }
if ($MotionReview) { $arguments += '--motion-review' }
if ($FaceReview) { $arguments += '--face-review' }
if ($FaceView) { $arguments += '--face-view' }
$argumentLine = ($arguments | ForEach-Object { Quote-WindowsArgument $_ }) -join ' '
# The visible window is the requested interactive character viewer.
$process = Start-Process -FilePath $godotPath -ArgumentList $argumentLine -PassThru
Write-Output "Godot PID: $($process.Id)"
