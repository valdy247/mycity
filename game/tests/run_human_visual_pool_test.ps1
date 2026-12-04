param(
    [Parameter(Mandatory = $true)][string]$ProjectPath,
    [Parameter(Mandatory = $true)][string]$LogPath,
    [string]$GodotPath = 'C:\Godot\godot.exe'
)
$ErrorActionPreference = 'Stop'
# Godot native errors can coexist with a GDScript quit(0). Always inspect the
# entire fresh log as well as the fixture assertions and process exit status.
$project = (Resolve-Path -LiteralPath $ProjectPath).Path
$logFile = [IO.Path]::GetFullPath($LogPath)
if (Test-Path -LiteralPath $logFile) { Remove-Item -LiteralPath $logFile }
$arguments = @('--path', ('"' + $project + '"'), '--log-file', ('"' + $logFile + '"'), '--script', 'res://tests/human_visual_pool_test.gd', '--', '--no-human-scene-cache')
$process = Start-Process -FilePath $GodotPath -ArgumentList $arguments -WindowStyle Hidden -PassThru
$process.WaitForExit()
$engineLog = [IO.File]::ReadAllText($logFile)
$errors = [regex]::Matches($engineLog, '(?m)^\s*(?:SCRIPT ERROR|ERROR|USER ERROR):[^\r\n]*')
if ($errors.Count -gt 0) {
    foreach ($entry in $errors) { Write-Output $entry.Value.Trim() }
    throw "Human pool fixture emitted $($errors.Count) engine error(s); see $logFile"
}
if ($process.ExitCode -ne 0) { throw "Human pool fixture exited $($process.ExitCode); see $logFile" }
if ($engineLog -notmatch 'Human visual pool identity, state reset, cap, ownership and teardown: PASS') {
    throw "Human pool fixture did not complete successfully; see $logFile"
}
($engineLog -split "`r?`n") | Where-Object { $_ -match '^HUMAN POOL \||^Human visual pool identity' }
Write-Output 'Human pool native log: CLEAN (entire log inspected)'
