[CmdletBinding()]
param(
    [ValidateRange(1, 65535)][int]$Port = 8767,
    [switch]$NoBrowser,
    [switch]$Check
)
$ErrorActionPreference = 'Stop'
$workspace = [IO.Path]::GetFullPath((Join-Path $PSScriptRoot '..'))
$labRoot = [IO.Path]::GetFullPath((Join-Path $workspace 'reconstruction_lab'))
$serverPath = Join-Path $labRoot 'server.mjs'
$nodeCommand = Get-Command node -CommandType Application -ErrorAction Stop
$nodePath = $nodeCommand.Source
$required = @('index.html', 'style.css', 'app.mjs', 'geometry.mjs', 'server.mjs', 'export-glb.mjs')
foreach ($name in $required) {
    if (!(Test-Path -LiteralPath (Join-Path $labRoot $name) -PathType Leaf)) { throw "Missing lab file: $name" }
}

if ($Check) {
    foreach ($file in Get-ChildItem -LiteralPath $labRoot -Filter '*.mjs' -File) {
        & $nodePath --check $file.FullName
        if ($LASTEXITCODE -ne 0) { throw "Syntax check failed: $($file.Name)" }
    }
    & $nodePath --test (Join-Path $labRoot 'export-glb.test.mjs')
    if ($LASTEXITCODE -ne 0) { throw 'Reconstruction Lab tests failed.' }
    $geometryTest = Join-Path $labRoot 'geometry.test.mjs'
    if (Test-Path -LiteralPath $geometryTest -PathType Leaf) {
        & $nodePath --test $geometryTest
        if ($LASTEXITCODE -ne 0) { throw 'Reconstruction geometry tests failed.' }
    }
    Write-Output 'Reconstruction Lab checks: PASS'
    return
}

function Get-LabHealth {
    try { return Invoke-RestMethod -Uri "http://127.0.0.1:$Port/api/health" -TimeoutSec 2 }
    catch { return $null }
}

$health = Get-LabHealth
if ($null -ne $health -and ($health.app -ne 'reconstruction-lab' -or $health.root -ne $labRoot)) {
    throw "Port $Port belongs to a different local service. Choose -Port with another number."
}
$stdoutLog = Join-Path $labRoot 'server.log'
$stderrLog = Join-Path $labRoot 'server-error.log'
if ($null -eq $health) {
    $argumentLine = '"' + $serverPath + '" --port ' + $Port
    $process = Start-Process -FilePath $nodePath -ArgumentList $argumentLine -WorkingDirectory $labRoot -WindowStyle Hidden -RedirectStandardOutput $stdoutLog -RedirectStandardError $stderrLog -PassThru
    for ($attempt = 0; $attempt -lt 40; $attempt++) {
        Start-Sleep -Milliseconds 150
        $health = Get-LabHealth
        if ($null -ne $health) { break }
        if ($process.HasExited) { throw "Local server exited. See $stderrLog" }
    }
    if ($null -eq $health -or $health.app -ne 'reconstruction-lab' -or $health.root -ne $labRoot) {
        throw "The lab did not become ready. See $stderrLog"
    }
    Write-Output "Server PID: $($process.Id)"
}
$url = "http://127.0.0.1:$Port/"
Write-Output "Reconstruction Lab: $url"
Write-Output "Exports: $(Join-Path $labRoot 'outputs')"
Write-Output "Server log: $stdoutLog"
if (!$NoBrowser) { Start-Process -FilePath $url | Out-Null }
