[CmdletBinding()]
param(
    [ValidateSet('Validate', 'Lab', 'CitySequence', 'City')]
    [string]$Mode = 'Validate',
    [string]$ProjectPath = 'C:\mycity-review\vat-lab',
    [string]$GodotPath = 'C:\Godot\godot.exe',
    [ValidateRange(6, 30)]
    [int]$Seconds = 12,
    [ValidateSet('empty', 'rig_current', 'rig', 'vat', 'hybrid')]
    [string]$CityMode = 'rig',
    [string]$OutputDirectory = 'C:\mycity\vat-lab-runs',
    [string]$RunName = ''
)

# Uses the already prepared QA project. Never creates a project, resets a
# checkpoint, copies gameplay saves, edits the main game, or opens a visible UI.
$ErrorActionPreference = 'Stop'
$projectFile = Join-Path $ProjectPath 'project.godot'
if (!(Test-Path -LiteralPath $projectFile -PathType Leaf)) {
    throw "Falta el proyecto QA preparado: $projectFile"
}
if (!(Test-Path -LiteralPath $GodotPath -PathType Leaf)) {
    throw "No existe el ejecutable Godot: $GodotPath"
}
$projectText = Get-Content -LiteralPath $projectFile -Raw -Encoding UTF8
if ($projectText -notmatch '(?m)^config/use_custom_user_dir\s*=\s*true\s*$' -or
    $projectText -notmatch '(?m)^config/custom_user_dir_name\s*=\s*"MyCityReview/VATLaboratory"\s*$') {
    throw 'El proyecto debe usar exactamente el perfil aislado MyCityReview/VATLaboratory.'
}
$activeGodot = @(Get-CimInstance Win32_Process | Where-Object { $_.Name -match '(?i)^godot.*\.exe$' })
if ($activeGodot.Count -gt 0) {
    throw 'Hay un proceso Godot activo. Ciérralo antes de medir para evitar controles simultáneos e interferencias.'
}
if ([string]::IsNullOrWhiteSpace($RunName)) {
    $RunName = '{0}-{1}' -f $Mode.ToLowerInvariant(), (Get-Date -Format 'yyyyMMdd-HHmmss')
}
if ($RunName -notmatch '^[A-Za-z0-9_-]+$') {
    throw 'RunName solo puede contener letras, números, guion y guion bajo.'
}
$outputRoot = [System.IO.Path]::GetFullPath($OutputDirectory)
$runDirectory = Join-Path $outputRoot $RunName
if (Test-Path -LiteralPath $runDirectory) {
    throw "La carpeta de esta ejecución ya existe; elige otro RunName: $runDirectory"
}
New-Item -ItemType Directory -Path $runDirectory -Force | Out-Null
$profilePath = Join-Path $env:APPDATA 'MyCityReview\VATLaboratory'
$protectedNames = @('mycity_adaptation_v1.json', 'pilar_atares_edits_v1.json', 'pilar_home_gps.json')
$hashBefore = @{}
foreach ($name in $protectedNames) {
    $path = Join-Path $profilePath $name
    if (Test-Path -LiteralPath $path -PathType Leaf) {
        $hashBefore[$name] = (Get-FileHash -LiteralPath $path -Algorithm SHA256).Hash
    }
}
if ($Mode -in @('City', 'CitySequence') -and !$hashBefore.ContainsKey('mycity_adaptation_v1.json')) {
    throw 'La prueba de ciudad requiere el checkpoint QA completado ya preparado; este launcher no copia ni restaura partidas.'
}
if ($Mode -in @('City', 'CitySequence')) {
    $qaLedger = Join-Path $ProjectPath 'business_ledger.gd'
    if (!(Test-Path -LiteralPath $qaLedger -PathType Leaf) -or
        (Get-Content -LiteralPath $qaLedger -Raw -Encoding UTF8) -notmatch '--vat-read-only-checkpoint') {
        throw 'Falta la protección de escritura del checkpoint en la copia QA. No se inicia la ciudad.'
    }
}

$script = 'res://tests/vat_lab/laboratory.gd'
$userArguments = @('--no-human-scene-cache')
switch ($Mode) {
    'Validate' { $userArguments += '--vat-validate-only' }
    'Lab' { $userArguments += "--vat-lab-seconds=$Seconds" }
    'CitySequence' {
        $script = 'res://tests/vat_lab/city_laboratory.gd'
        $userArguments += @('--review-controls', '--monte-architecture-test', '--vat-read-only-checkpoint', '--vat-city-sequence=empty,rig,vat,hybrid', "--vat-seconds=$Seconds")
    }
    'City' {
        $script = 'res://tests/vat_lab/city_laboratory.gd'
        $userArguments += @('--review-controls', '--monte-architecture-test', '--vat-read-only-checkpoint', "--vat-city-mode=$CityMode", "--vat-seconds=$Seconds")
    }
}
$logPath = Join-Path $runDirectory 'godot.log'
$godotArguments = @('--path', $ProjectPath, '--log-file', $logPath, '--script', $script, '--') + $userArguments

function ConvertTo-WindowsArgument([string]$Value) {
    # CommandLineToArgvW-compatible quoting, including quotes and a trailing
    # backslash. Start-Process otherwise joins ArgumentList without quoting.
    $escaped = [regex]::Replace($Value, '(\\*)"', '$1$1\"')
    $escaped = [regex]::Replace($escaped, '(\\+)$', '$1$1')
    return '"' + $escaped + '"'
}
$argumentLine = ($godotArguments | ForEach-Object { ConvertTo-WindowsArgument $_ }) -join ' '
$startedUtc = [DateTime]::UtcNow
$process = Start-Process -FilePath $GodotPath -ArgumentList $argumentLine -WindowStyle Hidden -PassThru -Wait
$finishedUtc = [DateTime]::UtcNow
if (!(Test-Path -LiteralPath $logPath -PathType Leaf)) {
    throw "Godot no produjo el registro completo esperado: $logPath"
}
$errorLines = @(Select-String -LiteralPath $logPath -Pattern '(?i)(SCRIPT ERROR:|^ERROR:|Parse Error|VAT LAB FAILED|VAT CITY FAILED|VAT MODEL FIXTURE:|^FAIL(?:\b|:))')
$saveChecks = @()
foreach ($name in $hashBefore.Keys) {
    $path = Join-Path $profilePath $name
    $after = if (Test-Path -LiteralPath $path -PathType Leaf) { (Get-FileHash -LiteralPath $path -Algorithm SHA256).Hash } else { '' }
    $saveChecks += [pscustomobject]@{ name = $name; sha256_before = $hashBefore[$name]; sha256_after = $after; unchanged = $after -eq $hashBefore[$name] }
}
$artifacts = @()
if (Test-Path -LiteralPath $profilePath -PathType Container) {
    foreach ($file in @(Get-ChildItem -LiteralPath $profilePath -File | Where-Object {
        $_.Name -match '^vat_.*\.(json|png)$' -and $_.LastWriteTimeUtc -ge $startedUtc.AddSeconds(-1)
    })) {
        $destination = Join-Path $runDirectory $file.Name
        Copy-Item -LiteralPath $file.FullName -Destination $destination
        $artifacts += $file.Name
    }
}
$changedSaves = @($saveChecks | Where-Object { !$_.unchanged })
$manifest = [ordered]@{
    mode = $Mode
    city_mode = if ($Mode -eq 'City') { $CityMode } else { $null }
    project = [System.IO.Path]::GetFullPath($ProjectPath)
    profile = $profilePath
    started_utc = $startedUtc.ToString('o')
    finished_utc = $finishedUtc.ToString('o')
    process_exit_code = $process.ExitCode
    full_log_error_count = $errorLines.Count
    protected_save_checks = $saveChecks
    artifacts = $artifacts
    arguments = $godotArguments
    city_sequence_caveat = if ($Mode -eq 'CitySequence') { 'La ciudad evoluciona entre casos de la misma ejecución; no son cuatro estados físicos independientes.' } else { $null }
    interpretation = 'Medición experimental; el launcher no promete FPS ni cambia el juego principal.'
}
$manifest | ConvertTo-Json -Depth 7 | Set-Content -LiteralPath (Join-Path $runDirectory 'manifest.json') -Encoding UTF8
Write-Output "Resultados y registro completo: $runDirectory"
Write-Output "ExitCode=$($process.ExitCode); errores de motor/script=$($errorLines.Count); partidas QA modificadas=$($changedSaves.Count)"
if ($process.ExitCode -ne 0 -or $errorLines.Count -gt 0 -or $changedSaves.Count -gt 0) {
    throw 'La ejecución no superó las comprobaciones. Revisa godot.log y manifest.json; los artefactos se conservaron.'
}
