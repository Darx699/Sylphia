[CmdletBinding()]
param(
    [string]$Redot = $env:REDOT,
    [string]$Destination = (Join-Path $PSScriptRoot 'build\itch'),
    [switch]$RankedPreview
)
$ErrorActionPreference = 'Stop'
if (!$Redot) { throw 'Supply the Redot 26.2 editor path with -Redot.' }
$Redot = (Resolve-Path -LiteralPath $Redot).Path
$version = (Select-String -LiteralPath "$PSScriptRoot\project.godot" -Pattern '^config/version="([\d.]+)"$').Matches.Groups[1].Value
if (!$version) { throw 'Missing version' }
$flags = @('--nimcache:.cache/itch-library')
$dir = Join-Path $Destination "Sylphia-Windows-v$version"
if ($RankedPreview) {
    $version = '0.7.6'
    $dir = Join-Path $Destination "Sylphia-Ranked-Windows-v$version"
    $flags = @('-d:rankedPreview','--nimcache:.cache/ranked-library')
}
$zip = "$dir.zip"
if ((Test-Path -LiteralPath $dir) -or (Test-Path -LiteralPath $zip)) { throw "Use a fresh destination. $dir already exists." }
$staging = Join-Path $PSScriptRoot ('.cache\itch-project-' + [guid]::NewGuid().ToString('N'))
New-Item -ItemType Directory -Force -Path $staging,"$staging\bin","$staging\art","$staging\sfx" | Out-Null
Push-Location $PSScriptRoot
try {
    # Use a clean allowlist so old imports, songs and development covers cannot enter the PCK.
    Copy-Item -LiteralPath project.godot,main.tscn,sylphia.gdextension,sylphia.gdextension.uid,export_presets.cfg -Destination $staging
    if ($RankedPreview) {
        $project = Get-Content "$staging\project.godot" -Raw
        ($project -replace 'config/version="[\d.]+"', ('config/version="' + $version + '"')) | Set-Content "$staging\project.godot" -Encoding utf8
        $preset = Get-Content "$staging\export_presets.cfg" -Raw
        ($preset -replace 'version="[\d.]+"', ('version="' + $version + '.0"')) | Set-Content "$staging\export_presets.cfg" -Encoding utf8
    }
    Copy-Item -LiteralPath fonts,meshes -Destination $staging -Recurse
    Copy-Item -LiteralPath art\icons -Destination "$staging\art" -Recurse
    Get-ChildItem -LiteralPath art -File | Copy-Item -Destination "$staging\art"
    Copy-Item -Path 'launch\sfx\*.wav' -Destination "$staging\sfx"
    if ((Get-ChildItem "$staging\sfx" -File).Count -ne 4) {throw 'Expected four menu and feedback sounds'}
    & nim c -d:release -d:itchRelease --opt:speed --parallelBuild:6 --app:lib --passL:-static-libgcc @flags "--out:$staging\bin\sylphia.dll" --hints:off src/client.nim
    if ($LASTEXITCODE -ne 0) {throw 'Nim compilation failed'}
    & $Redot --headless --editor --path $staging --import
    if ($LASTEXITCODE -ne 0) {
        Write-Warning 'Retrying the initial Redot asset import in the same project.'
        & $Redot --headless --editor --path $staging --import
    }
    if ($LASTEXITCODE -ne 0) {throw 'Redot import failed'}
    & $Redot --headless --path $staging --export-release 'Windows Desktop' "$staging\Sylphia.exe"
    if ($LASTEXITCODE -ne 0) {throw 'Redot export failed'}
    New-Item -ItemType Directory -Path "$dir\notices" -Force | Out-Null
    foreach ($file in 'Sylphia.exe','sylphia.dll','Sylphia.pck') {
        Copy-Item -LiteralPath "$staging\$file" -Destination $dir
    }
    Copy-Item -LiteralPath LICENSE.txt -Destination $dir
    if ($RankedPreview) {
        Copy-Item -LiteralPath launch\RANKED.txt -Destination "$dir\PLAY.txt"
    } else {
        Copy-Item -LiteralPath launch\PLAY.txt,launch\.itch.toml -Destination $dir
    }
    Copy-Item -LiteralPath docs\Basil-MIT.txt,docs\Nim-license.txt,docs\Phosphor-LICENSE.txt,docs\Redot-notices.txt,fonts\OFL.txt,launch\CREDITS.txt -Destination "$dir\notices"
    Add-Type -AssemblyName System.IO.Compression.FileSystem
    [IO.Compression.ZipFile]::CreateFromDirectory($dir,$zip,[IO.Compression.CompressionLevel]::Optimal,$false)
    $hash = (Get-FileHash -LiteralPath $zip -Algorithm SHA256).Hash.ToLowerInvariant()
    "$hash  $(Split-Path -Leaf $zip)" | Set-Content -Encoding ascii -LiteralPath "$zip.sha256"
    Write-Output "Ready $zip"
} finally { Pop-Location }
