param(
    [ValidateSet('state','keys','press','look','click','mouse','stop','screenshot')][string]$Operation = 'state',
    [string[]]$Keys = @(),
    [double]$Seconds = 0.12,
    [double]$Dx = 0,
    [double]$Dy = 0,
    [double]$X = 0,
    [double]$Y = 0,
    [switch]$Detailed
)
$ErrorActionPreference = 'Stop'
$qaDirectory = Join-Path $env:APPDATA 'MyCityReview\AirportPlaythrough'
$requestId = [Guid]::NewGuid().ToString('N')
if ($Operation -in @('keys','press') -and $Keys.Count -eq 0) { $Keys = @('E') }
$request = @{id=$requestId; command=$Operation; keys=$Keys; seconds=$Seconds; dx=$Dx; dy=$Dy; x=$X; y=$Y}
$commandPath = Join-Path $qaDirectory 'review_control.json'
$responsePath = Join-Path $qaDirectory 'review_observation.json'
[IO.File]::WriteAllText($commandPath + '.tmp', ($request | ConvertTo-Json -Compress), [Text.UTF8Encoding]::new($false))
Move-Item -LiteralPath ($commandPath + '.tmp') -Destination $commandPath -Force
$deadline = [DateTime]::UtcNow.AddSeconds(15)
while ([DateTime]::UtcNow -lt $deadline) {
    if (Test-Path -LiteralPath $responsePath) {
        # Godot may replace the response between the existence check and read.
        try { $reply = Get-Content -LiteralPath $responsePath -Raw -Encoding UTF8 | ConvertFrom-Json }
        catch { Start-Sleep -Milliseconds 100; continue }
        if ($reply.id -eq $requestId -and $reply.status -in @('done','error','busy')) {
            $trace = @{time_utc=[DateTime]::UtcNow.ToString('o'); request=$request; reply=$reply} | ConvertTo-Json -Depth 15 -Compress
            [IO.File]::AppendAllText((Join-Path $qaDirectory 'review_trace.jsonl'), $trace + [Environment]::NewLine, [Text.UTF8Encoding]::new($false))
            if ($Detailed) { $reply | ConvertTo-Json -Depth 12 -Compress }
            else {
                $observation = $reply.observation
                [ordered]@{status=$reply.status; message=$reply.message; image_path=$reply.image_path; scene=$observation.scene; player=$observation.player.position; yaw=$observation.yaw; pitch=$observation.pitch; airport_stage=$observation.airport_stage; airport_preparing=$observation.airport_preparing; menu_open=$observation.menu_open; mouse_mode=$observation.mouse_mode; arrival=$observation.arrival_phase; morning=$observation.morning_phase; investment=$observation.investment_phase; objective=$observation.objective; prompt=$observation.prompt; dialogue=$observation.dialogue; cash=$observation.cash; metrics=$observation.metrics} | ConvertTo-Json -Depth 5 -Compress
            }
            return
        }
    }
    Start-Sleep -Milliseconds 100
}
throw 'Game QA did not respond within 15 seconds.'
