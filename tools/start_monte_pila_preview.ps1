[CmdletBinding()]
param(
    [switch]$PrepareOnly,
    [switch]$Capture,
    [switch]$Benchmark,
    [switch]$ValidateOnly,
    [ValidateRange(1,5)][int]$View=1,
    [ValidateSet('candidate','baseline')][string]$Variant='candidate',
    [string]$SourceProfilePath=(Join-Path $env:APPDATA 'MyCityReview\AirportPlaythrough')
)
$ErrorActionPreference='Stop'
$sourceProject=[IO.Path]::GetFullPath((Join-Path $PSScriptRoot '..\game'))
if($sourceProject -ne 'C:\mycity\game'){throw 'Unexpected source project.'}
$reviewBase='C:\mycity-review'
$reviewProject=if($Variant -eq 'baseline'){Join-Path $reviewBase 'monte-pila-matadero\baseline-source'}else{Join-Path $reviewBase 'monte-pila-review'}
$profileName=if($Variant -eq 'baseline'){'MyCityReview/MontePilaBaseline'}else{'MyCityReview/MontePilaReview'}
$reviewData=Join-Path $env:APPDATA $profileName
$sourceData=[IO.Path]::GetFullPath($SourceProfilePath)
$godotPath='C:\Godot\godot.exe'
$logPath=Join-Path (Split-Path $sourceProject -Parent) "monte-pila-$Variant.log"

function Normalize-Path([string]$Path){return [IO.Path]::GetFullPath($Path).TrimEnd('\','/')}
function Assert-Directory([string]$Path){
 if(!(Test-Path -LiteralPath $Path)){return}
 $item=Get-Item -LiteralPath $Path -Force
 if(!$item.PSIsContainer -or ($item.Attributes -band [IO.FileAttributes]::ReparsePoint)){throw "Expected real directory: $Path"}
}
function Assert-File([string]$Path){
 if(!(Test-Path -LiteralPath $Path)){return}
 $item=Get-Item -LiteralPath $Path -Force
 if($item.PSIsContainer -or ($item.Attributes -band [IO.FileAttributes]::ReparsePoint)){throw "Expected regular file: $Path"}
}
function Copy-PreviewFile([string]$Origin,[string]$Destination){
 Assert-File $Destination
 if([IO.File]::Exists($Destination)){
  if((Get-FileHash -LiteralPath $Origin).Hash -eq (Get-FileHash -LiteralPath $Destination).Hash){return}
 }
 $temporary=$Destination+'.'+[Guid]::NewGuid().ToString('N')+'.tmp'
 [IO.File]::Copy($Origin,$temporary,$false)
 if([IO.File]::Exists($Destination)){[IO.File]::Replace($temporary,$Destination,[NullString]::Value)}else{[IO.File]::Move($temporary,$Destination)}
}
function Ensure-Junction([string]$Path,[string]$Target){
 if(!(Test-Path -LiteralPath $Target -PathType Container)){throw "Missing source directory: $Target"}
 if(Test-Path -LiteralPath $Path){
  $item=Get-Item -LiteralPath $Path -Force
  $targets=@($item.Target)
  if(!$item.PSIsContainer -or $item.LinkType -ne 'Junction' -or $targets.Count -ne 1 -or (Normalize-Path $targets[0]) -ne (Normalize-Path $Target)){throw "Unexpected junction target: $Path"}
  return
 }
 New-Item -ItemType Junction -Path $Path -Target $Target|Out-Null
}
function Quote-WindowsArgument([string]$Value){
 $escaped=[regex]::Replace($Value,'(\\*)"','$1$1\"')
 $escaped=[regex]::Replace($escaped,'(\\+)$','$1$1')
 return '"'+$escaped+'"'
}

foreach($directory in @($reviewBase,$reviewProject,(Join-Path $env:APPDATA 'MyCityReview'),$reviewData,$sourceData)){Assert-Directory $directory}
if(!(Test-Path -LiteralPath $godotPath -PathType Leaf)){throw 'Godot is missing.'}
if(!(Test-Path -LiteralPath $sourceData -PathType Container)){throw "Missing source geometry profile: $sourceData"}
if($Variant -eq 'baseline' -and !(Test-Path -LiteralPath (Join-Path $reviewProject 'source_hashes.json') -PathType Leaf)){throw 'Frozen baseline snapshot is missing; the launcher will not recreate it from modified sources.'}
if(!$PrepareOnly -and !$ValidateOnly -and @(Get-Process|Where-Object{$_.ProcessName -like 'godot*'}).Count -gt 0){throw 'Cierra la ventana actual de Godot antes de abrir el tramo. No se cerrara automaticamente.'}
New-Item -ItemType Directory -Path $reviewProject -Force|Out-Null
foreach($folder in Get-ChildItem -LiteralPath $sourceProject -Directory -Force){
 if($folder.Name -ne '.godot'){Ensure-Junction (Join-Path $reviewProject $folder.Name) $folder.FullName}
}
if($Variant -eq 'candidate'){
 # Procedural city sources only. Exported web bundles and unrelated binary
 # scenes are not recopied into this review project.
 foreach($file in Get-ChildItem -LiteralPath $sourceProject -File -Force){
  if($file.Extension -in @('.gd','.osm','.tscn','.tres','.uid')){Copy-PreviewFile $file.FullName (Join-Path $reviewProject $file.Name)}
 }
}
$config=@"
config_version=5
[application]
config/name="MyCity Monte entre Matadero y Pila"
config/use_custom_user_dir=true
config/custom_user_dir_name="$profileName"
[display]
window/size/viewport_width=1000
window/size/viewport_height=650
window/stretch/mode="canvas_items"
[rendering]
renderer/rendering_method="gl_compatibility"
renderer/rendering_method.mobile="gl_compatibility"
"@
$configPath=Join-Path $reviewProject 'project.godot'
Assert-File $configPath
if(![IO.File]::Exists($configPath) -or [IO.File]::ReadAllText($configPath) -cne $config){
 $temporary=$configPath+'.'+[Guid]::NewGuid().ToString('N')+'.tmp'
 [IO.File]::WriteAllText($temporary,$config,[Text.UTF8Encoding]::new($false))
 if([IO.File]::Exists($configPath)){[IO.File]::Replace($temporary,$configPath,[NullString]::Value)}else{[IO.File]::Move($temporary,$configPath)}
}
$cache=Join-Path $reviewProject '.godot'
Assert-Directory $cache
New-Item -ItemType Directory -Path $cache -Force|Out-Null
Ensure-Junction (Join-Path $cache 'imported') (Join-Path $sourceProject '.godot\imported')
foreach($name in @('uid_cache.bin','global_script_class_cache.cfg')){
 $origin=Join-Path $sourceProject ".godot\$name"
 if(Test-Path -LiteralPath $origin -PathType Leaf){Copy-PreviewFile $origin (Join-Path $cache $name)}
}
New-Item -ItemType Directory -Path $reviewData -Force|Out-Null
# Geography-only whitelist. Never copy story progress, adaptation, mission
# checkpoints, queued review commands or compiled caches from another profile.
$geometryFiles=@('pilar_atares_edits_v1.json','pilar_atares_objects_v1.json','pilar_home_gps.json','pilar_home_placement_v3.json')
foreach($name in $geometryFiles){
 $origin=Join-Path $sourceData $name
 if(Test-Path -LiteralPath $origin -PathType Leaf){Copy-PreviewFile $origin (Join-Path $reviewData $name)}
}
Write-Output "Tramo Monte: $reviewProject | $Variant"
Write-Output "Perfil aislado: $reviewData"
Write-Output "Registro: $logPath"
if($PrepareOnly){return}
$arguments=@('--path',$reviewProject,'--position','0,48','--resolution','1000x650','--rendering-method','gl_compatibility','--log-file',$logPath,'--script','res://tests/monte_pila_matadero_preview.gd')
if($ValidateOnly){$arguments+='--headless'}
$arguments+=@('--','--monte-architecture-test',"--variant=$Variant","--view=$View")
if($Capture){$arguments+='--capture-all'}
if($Benchmark){$arguments+='--benchmark'}
if($ValidateOnly){$arguments+='--validate-only'}
$argumentLine=($arguments|ForEach-Object{Quote-WindowsArgument $_}) -join ' '
if($ValidateOnly){
 $process=Start-Process -FilePath $godotPath -ArgumentList $argumentLine -WindowStyle Hidden -PassThru -Wait
 if($process.ExitCode -ne 0){throw "La validacion fallo ($($process.ExitCode)); revisa $logPath"}
 Write-Output 'Validacion completa: PASS'
}else{$process=Start-Process -FilePath $godotPath -ArgumentList $argumentLine -PassThru}
Write-Output "Godot PID: $($process.Id)"
