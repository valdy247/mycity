param([string]$Repo = 'C:\mycity')
$ErrorActionPreference = 'Stop'
Set-Location -LiteralPath $Repo
$base = '4b9dfa68c4678d5e23b58acddc3ae628e463eff6'
$p = Join-Path $Repo 'game\home_garage.gd'
$work = Join-Path $env:TEMP ('mycity-windows-'+[guid]::NewGuid().ToString('N'))
$null = New-Item -ItemType Directory -Path $work
$zip = Join-Path $work 'source.zip'
$backup = Join-Path $work 'home_garage.original.gd'
$utf8 = New-Object System.Text.UTF8Encoding($false)
$nl = [string][char]10
$written = $false

function Read-Code([string]$file) {
    return [IO.File]::ReadAllText($file).Replace(([string][char]13+[string][char]10),[string][char]10)
}
function Get-OneMatch([string]$code,[string]$pattern) {
    $hits = [regex]::Matches($code,$pattern)
    if ($hits.Count -ne 1) { throw "Expected exactly one section ($($hits.Count) found): $pattern" }
    return $hits[0]
}
function Replace-Section([string]$code,[string]$pattern,[string]$replacement) {
    $hit = Get-OneMatch $code $pattern
    return $code.Substring(0,$hit.Index)+$replacement+$code.Substring($hit.Index+$hit.Length)
}

try {
    git archive --format=zip "--output=$zip" $base game/home_garage.gd
    if ($LASTEXITCODE -ne 0) { throw 'Could not extract source commit.' }
    Expand-Archive -LiteralPath $zip -DestinationPath (Join-Path $work 'source')
    $remote = Read-Code (Join-Path $work 'source\game\home_garage.gd')
    $local = Read-Code $p
    $windowPattern = '(?ms)^func _rental_window\([^\n]*\n.*?(?=^func |\z)'
    $fabricPattern = '(?ms)^func _make_window_fabric\([^\n]*\n.*?(?=^func |\z)'
    $window = (Get-OneMatch $remote $windowPattern).Value
    $fabric = (Get-OneMatch $remote $fabricPattern).Value
    # This installer also works if the preceding bed upgrade is absent.
    if (-not $local.Contains('func _natural_bed_material(')) {
        $window = $window.Replace('_natural_bed_material(Color("#d9d1bc"),true)','_window_fabric_material()')
        $fabric += $nl + @'
func _window_fabric_material() -> StandardMaterial3D:
	var mat := StandardMaterial3D.new()
	mat.albedo_color = Color("#d9d1bc")
	var img := Image.create(128,128,false,Image.FORMAT_RGB8)
	for y in range(128):
		for x in range(128):
			var v := .91+.045*sin(float(x)*PI*.5)*sin(float(y)*PI*.5)
			img.set_pixel(x,y,Color(v,v,v))
	img.generate_mipmaps()
	mat.albedo_texture = ImageTexture.create_from_image(img)
	mat.texture_filter = BaseMaterial3D.TEXTURE_FILTER_LINEAR_WITH_MIPMAPS
	return mat
'@ + $nl + $nl
    }
    $local = Replace-Section $local $windowPattern $window
    if ($local.Contains('func _make_window_fabric(')) {
        # A previous install may already have added the fallback helper.
        if ($local.Contains('func _window_fabric_material(')) {
            $fallback = '(?ms)^func _window_fabric_material\([^\n]*\n.*?(?=^func |\z)'
            $local = Replace-Section $local $fallback ''
        }
        $local = Replace-Section $local $fabricPattern $fabric
    } else {
        $local = Replace-Section $local $windowPattern ($window+$fabric)
    }
    # Keep local furniture configuration except for the two intended entries.
    $layoutPattern = '(?m)^const RENTAL_FIXED_LAYOUT[^\n]*'
    $layout = (Get-OneMatch $local $layoutPattern).Value
    $layout = Replace-Section $layout '"cama"\s*:\s*\[[^\]]+\]' '"cama":[-4.5,0,-4.75]'
    $layout = Replace-Section $layout '"armario"\s*:\s*\[[^\]]+\]' '"armario":[-1.7,0,-5.50]'
    $local = Replace-Section $local $layoutPattern $layout
    # Only move decorative objects if their old coordinates still match.
    $local = $local.Replace('var bedside := _rental_root(decor,Vector3(-6.40,0,-4.60))','var bedside := _rental_root(decor,Vector3(-6.50,0,-5.45))')
    $local = $local.Replace('for x in [-6.76,6.76]:'+$nl+[char]9+[char]9+'_rental_part(decor','for x in [-6.773,6.773]:'+$nl+[char]9+[char]9+'_rental_part(decor')
    $local = $local.Replace('Vector3(0,.077,-5.76),Vector3(13.6,.15,.055)','Vector3(0,.077,-5.773),Vector3(13.6,.15,.055)')
    $local = $local.Replace('Vector3(seg.x,.077,5.76),Vector3(seg.y,.15,.055)','Vector3(seg.x,.077,5.773),Vector3(seg.y,.15,.055)')
    $local = $local.Replace('Vector3(-3.4,1.9,-2.18)','Vector3(-3.4,1.9,-2.196)').Replace('Vector3(-2.72,1.9,-2.18)','Vector3(-2.72,1.9,-2.196)')
    Copy-Item -LiteralPath $p -Destination $backup
    $written = $true
    [IO.File]::WriteAllText($p,$local,$utf8)
    $exe = (Get-Command godot -CommandType Application | Select-Object -First 1).Source
    $game = Join-Path $Repo 'game'
    $out = Join-Path $work 'godot-out.txt'
    $err = Join-Path $work 'godot-error.txt'
    $argsLine = '--headless --path "'+$game+'" --check-only --script res://home_garage.gd'
    $proc = Start-Process -FilePath $exe -ArgumentList $argsLine -Wait -PassThru -NoNewWindow -RedirectStandardOutput $out -RedirectStandardError $err
    $logs = (Get-Content -LiteralPath $out -Raw)+$nl+(Get-Content -LiteralPath $err -Raw)
    Write-Host $logs
    if ($proc.ExitCode -ne 0 -or $logs -match 'Parse Error|SCRIPT ERROR|Failed to load script') { throw 'Godot script validation failed.' }
    Write-Host "Window update installed. Original file: $backup"
    exit 0
} catch {
    if ($written) {
        Copy-Item -LiteralPath $backup -Destination $p -Force
        Write-Host "Original file restored: $backup"
    }
    Write-Host $_.Exception.Message
    exit 1
}
