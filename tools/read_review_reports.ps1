param(
    [switch]$All,
    [string[]]$Acknowledge = @(),
    [ValidateRange(1,100)][int]$Limit = 12,
    [string]$ReportDirectory = (Join-Path $env:APPDATA 'MyCityReview\AirportPlaythrough\review_reports')
)
$ErrorActionPreference = 'Stop'
$reportDirectory = [IO.Path]::GetFullPath($ReportDirectory)
$qaDirectory = Split-Path -Parent $reportDirectory
$cursorPath = Join-Path $qaDirectory 'review_reports_seen.json'
$seen = [Collections.Generic.HashSet[string]]::new([StringComparer]::Ordinal)
if (Test-Path -LiteralPath $cursorPath) {
    foreach ($id in (Get-Content -LiteralPath $cursorPath -Raw -Encoding UTF8 | ConvertFrom-Json)) { [void]$seen.Add([string]$id) }
}
$reports = @()
if (Test-Path -LiteralPath $reportDirectory) {
    $prefix = [IO.Path]::GetFullPath($reportDirectory).TrimEnd('\') + '\'
    foreach ($file in (Get-ChildItem -LiteralPath $reportDirectory -File -Filter *.json | Sort-Object LastWriteTimeUtc,Name)) {
        if ($file.Name -eq 'latest.json' -or $file.Name.Contains('.tmp.')) { continue }
        try { $report = Get-Content -LiteralPath $file.FullName -Raw -Encoding UTF8 | ConvertFrom-Json }
        catch { continue }
        if (-not $report.id -or -not $report.image_path) { continue }
        $imagePath = [IO.Path]::GetFullPath([string]$report.image_path)
        if (-not $imagePath.StartsWith($prefix,[StringComparison]::OrdinalIgnoreCase) -or -not (Test-Path -LiteralPath $imagePath)) { continue }
        $reports += [pscustomobject]@{Report=$report; ContextPath=$file.FullName; ImagePath=$imagePath}
    }
}
foreach ($id in $Acknowledge) {
    if ($reports.Report.id -contains $id) { [void]$seen.Add($id) }
}
if ($Acknowledge.Count -gt 0) {
    $cursorJson = ConvertTo-Json -InputObject @($seen | Sort-Object) -Compress
    [IO.File]::WriteAllText($cursorPath+'.tmp',$cursorJson,[Text.UTF8Encoding]::new($false))
    Move-Item -LiteralPath ($cursorPath+'.tmp') -Destination $cursorPath -Force
}
$result = @($reports | Where-Object { $All -or -not $seen.Contains([string]$_.Report.id) } | Select-Object -First $Limit | ForEach-Object {
    $observation = $_.Report.observation
    if ($null -eq $observation) { $observation = $_.Report.context }
    $referencePath = $null
    if ($_.Report.reference_image.image_path) {
        $candidatePath = [IO.Path]::GetFullPath([string]$_.Report.reference_image.image_path)
        if ($candidatePath.StartsWith($prefix,[StringComparison]::OrdinalIgnoreCase) -and (Test-Path -LiteralPath $candidatePath)) { $referencePath = $candidatePath }
    }
    [ordered]@{id=$_.Report.id; description=$_.Report.description; image_path=$_.ImagePath; reference_image_path=$referencePath; context_path=$_.ContextPath; scene=$observation.scene; objective=$observation.objective; prompt=$observation.prompt; arrival=$observation.arrival_phase; investment=$observation.investment_phase; player=$observation.player.position; metrics=$observation.metrics}
})
ConvertTo-Json -InputObject $result -Depth 8 -Compress
