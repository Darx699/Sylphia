[CmdletBinding()]
param(
    [string]$Redot = $env:REDOT,
    [string]$Destination = (Join-Path $PSScriptRoot 'build\ranked')
)
$ErrorActionPreference = 'Stop'
if (!$Redot) { throw 'Supply the Redot editor with -Redot.' }
$Destination = $ExecutionContext.SessionState.Path.GetUnresolvedProviderPathFromPSPath($Destination)
$server = Join-Path $Destination 'Server'
$zip = Join-Path $Destination 'Sylphia-Lobby-Windows-v0.7.7.zip'
if ((Test-Path -LiteralPath $server) -or (Test-Path -LiteralPath $zip)) { throw 'Use a fresh destination.' }
Push-Location $PSScriptRoot
try {
    New-Item -ItemType Directory -Path "$server\maps" -Force | Out-Null
    & nim c -d:release --hints:off --parallelBuild:6 --passL:-static-libgcc --nimcache:.cache/serverwin "--out:$server\SylphiaLobby.exe" src/lobbyserver.nim
    if ($LASTEXITCODE -ne 0) { throw 'Server build failed' }
    Copy-Item -LiteralPath LICENSE.txt,docs\Nim-license.txt,docs\Basil-MIT.txt,launch\SERVER.txt -Destination $server
    '# Approved chart and audio hashes from --list' | Set-Content -Encoding ascii "$server\approved.txt"
    '# Only approved hashes with permission to distribute' | Set-Content -Encoding ascii "$server\share.txt"
    Add-Type -AssemblyName System.IO.Compression.FileSystem
    [IO.Compression.ZipFile]::CreateFromDirectory($server,$zip,[IO.Compression.CompressionLevel]::Optimal,$false)
    $hash = (Get-FileHash -LiteralPath $zip -Algorithm SHA256).Hash.ToLowerInvariant()
    "$hash  $(Split-Path -Leaf $zip)" | Set-Content -Encoding ascii -LiteralPath "$zip.sha256"
    Write-Output "Ready $zip"
    & "$PSScriptRoot\package-itch.ps1" -RankedPreview -Redot $Redot -Destination $Destination
} finally { Pop-Location }
