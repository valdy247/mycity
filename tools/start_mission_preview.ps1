[CmdletBinding()]
param(
    [ValidateSet('blocks')][string]$Mission = 'blocks',
    [switch]$AtWorksite = $true,
    [switch]$IncomingCall,
    [switch]$Restart,
    [switch]$PrepareOnly,
    [switch]$Controls,
    [switch]$ClickCapture,
    [switch]$Diagnostics,
    [string]$SourceProfilePath = (Join-Path $env:APPDATA 'MyCityReview\AirportPlaythrough'),
    [string]$LogName = 'mission-preview-blocks.log'
)
$ErrorActionPreference = 'Stop'
$sourceProject = [IO.Path]::GetFullPath((Join-Path $PSScriptRoot '..\game'))
if ($sourceProject -ne 'C:\mycity\game') { throw 'Unexpected source project.' }
$previewProject = 'C:\mycity-review\mission-preview-blocks'
$profileName = 'MyCityReview/MissionPreviewBlocks'
$previewData = Join-Path $env:APPDATA 'MyCityReview\MissionPreviewBlocks'
$sourceData = [IO.Path]::GetFullPath($SourceProfilePath)
if ($sourceData.TrimEnd('\') -eq [IO.Path]::GetFullPath($previewData).TrimEnd('\')) {
    throw 'Source and mission-preview profiles must be different.'
}
if (!(Test-Path -LiteralPath (Join-Path $sourceProject 'carlos_rooftop.gd'))) {
    throw 'The rooftop mission must be restored into the current build first.'
}
if (!(Test-Path -LiteralPath (Join-Path $sourceData 'mycity_adaptation_v1.json'))) {
    throw 'The source profile has no adaptation checkpoint to copy.'
}
if (!$PrepareOnly) {
    $activeGame = @(Get-CimInstance Win32_Process -Filter "Name = 'godot.exe'")
    if ($activeGame.Count -gt 0) { throw 'Close the current Godot game before launching a separate mission preview.' }
}

New-Item -ItemType Directory -Path $previewProject -Force | Out-Null
foreach ($folder in Get-ChildItem -LiteralPath $sourceProject -Directory -Force) {
    if ($folder.Name -eq '.godot') { continue }
    $target = Join-Path $previewProject $folder.Name
    if (!(Test-Path -LiteralPath $target)) {
        New-Item -ItemType Junction -Path $target -Target $folder.FullName | Out-Null
    }
}
foreach ($file in Get-ChildItem -LiteralPath $sourceProject -File -Force) {
    if ($file.Name -eq 'project.godot') { continue }
    $target = Join-Path $previewProject $file.Name
    if ($file.Length -gt 2MB) {
        if (!(Test-Path -LiteralPath $target)) {
            New-Item -ItemType HardLink -Path $target -Target $file.FullName | Out-Null
        }
    } else {
        Copy-Item -LiteralPath $file.FullName -Destination $target -Force
    }
}
$config = [IO.File]::ReadAllText((Join-Path $sourceProject 'project.godot'))
$config = $config.Replace('[application]', "[application]`nconfig/use_custom_user_dir=true`nconfig/custom_user_dir_name=`"$profileName`"")
[IO.File]::WriteAllText((Join-Path $previewProject 'project.godot'), $config, [Text.UTF8Encoding]::new($false))
$cache = Join-Path $previewProject '.godot'
New-Item -ItemType Directory -Path $cache -Force | Out-Null
if (!(Test-Path -LiteralPath (Join-Path $cache 'imported'))) {
    New-Item -ItemType Junction -Path (Join-Path $cache 'imported') -Target (Join-Path $sourceProject '.godot\imported') | Out-Null
}
foreach ($name in @('uid_cache.bin','global_script_class_cache.cfg')) {
    $origin = Join-Path $sourceProject ".godot\$name"
    if (Test-Path -LiteralPath $origin) { Copy-Item -LiteralPath $origin -Destination $cache -Force }
}
New-Item -ItemType Directory -Path $previewData -Force | Out-Null
$checkpointNames = @('mycity_adaptation_v1.json','pilar_atares_edits_v1.json','pilar_atares_objects_v1.json','pilar_home_gps.json','pilar_home_placement_v3.json')
$mustCopy = $Restart -or !(Test-Path -LiteralPath (Join-Path $previewData 'mycity_adaptation_v1.json'))
if ($mustCopy) {
    if ($Restart) {
        $backup = Join-Path 'C:\mycity-backups\mission-preview-blocks' (Get-Date -Format 'yyyyMMdd-HHmmss-fff')
        New-Item -ItemType Directory -Path $backup -Force | Out-Null
        foreach ($name in $checkpointNames + @('mycity_adaptation_v1.json.bak','mission_preview_source_blocks.json')) {
            $existing = Join-Path $previewData $name
            if (Test-Path -LiteralPath $existing) { Copy-Item -LiteralPath $existing -Destination $backup -Force }
        }
        Write-Output "Previous preview checkpoint backed up: $backup"
    }
    foreach ($name in $checkpointNames) {
        $origin = Join-Path $sourceData $name
        if (Test-Path -LiteralPath $origin) { Copy-Item -LiteralPath $origin -Destination (Join-Path $previewData $name) -Force }
    }
    Copy-Item -LiteralPath (Join-Path $sourceData 'mycity_adaptation_v1.json') -Destination (Join-Path $previewData 'mission_preview_source_blocks.json') -Force
    # Only recovery files belonging to the dedicated preview checkpoint are
    # removed; the explicit restart has already preserved the previous save.
    foreach ($suffix in @('.tmp','.bak','.bak.tmp','.preview.tmp')) {
        $recovery = Join-Path $previewData ('mycity_adaptation_v1.json' + $suffix)
        if (Test-Path -LiteralPath $recovery) { Remove-Item -LiteralPath $recovery }
    }
    $sourceHash = (Get-FileHash -LiteralPath (Join-Path $sourceData 'mycity_adaptation_v1.json') -Algorithm SHA256).Hash
    [ordered]@{mission=$Mission;source_profile=$sourceData;source_checkpoint_sha256=$sourceHash;copied_utc=[DateTime]::UtcNow.ToString('o');restart=[bool]$Restart} |
        ConvertTo-Json | Set-Content -LiteralPath (Join-Path $previewData 'mission_preview_origin.json') -Encoding UTF8
}
$logPath = Join-Path (Split-Path $sourceProject -Parent) $LogName
Write-Output "Mision: Carlos - bloques y hospital"
Write-Output "Proyecto: $previewProject"
Write-Output "Partida de prueba: $previewData"
Write-Output "Progreso: $(if ($mustCopy) {'preparar desde el inicio'} else {'continuar la prueba'})"
Write-Output "Registro: $logPath"
Write-Output "Detalle tecnico: $(if ($Diagnostics) {'activado'} else {'desactivado; usa -Diagnostics para investigar'})"
if ($PrepareOnly) { return }
$arguments = @('--path',$previewProject,'--position','0,48','--resolution','1000x650','--log-file',$logPath,'--script','res://tests/mission_preview.gd','--',"--mission-preview=$Mission",'--monte-architecture-test')
if ($AtWorksite -and !$IncomingCall) { $arguments += '--mission-preview-at-worksite' }
if ($Controls -or $ClickCapture) { $arguments += '--review-controls' }
if ($ClickCapture) { $arguments += '--review-click-capture' }
if ($Diagnostics) { $arguments += '--runtime-diagnostics' }
function Quote-WindowsArgument([string]$Value) {
    $escaped = [regex]::Replace($Value, '(\\*)"', '$1$1\"')
    $escaped = [regex]::Replace($escaped, '(\\+)$', '$1$1')
    return '"' + $escaped + '"'
}
$argumentLine = ($arguments | ForEach-Object { Quote-WindowsArgument $_ }) -join ' '
# Visible is intentional: the user is about to play this preview.
Start-Process -FilePath 'C:\Godot\godot.exe' -ArgumentList $argumentLine -PassThru | Select-Object Id
