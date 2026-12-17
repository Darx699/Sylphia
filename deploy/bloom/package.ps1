[CmdletBinding()]
param([string]$Destination = (Join-Path $PSScriptRoot '..\..\build\bloom'),
      [switch]$Upgrade, [switch]$IncludeLegacy)
$ErrorActionPreference = 'Stop'
$Destination = $ExecutionContext.SessionState.Path.GetUnresolvedProviderPathFromPSPath($Destination)
$zip = Join-Path $Destination 'sylphia.zip'
if ($Upgrade) { $zip = Join-Path $Destination 'discord074.zip' }
if (Test-Path -LiteralPath $zip) { throw 'Use a fresh destination.' }
Push-Location (Join-Path $PSScriptRoot '..\..')
try {
    $stage = Join-Path $PWD ('.cache\bloom-' + [guid]::NewGuid().ToString('N'))
    $cache = Join-Path $stage 'nim'
    $files = Join-Path $stage 'payload'
    New-Item -ItemType Directory -Force -Path $Destination,$cache,$files | Out-Null
    & nim c --compileOnly -d:release --os:linux --cpu:amd64 --cc:clang "--nimcache:$cache" --hints:off "--out:$files\SylphiaLobby" src/lobbyserver.nim
    if ($LASTEXITCODE) { throw 'Nim compilation failed' }
    $plan = Get-Content -LiteralPath "$cache\SylphiaLobby.json" -Raw | ConvertFrom-Json
    $sources = (Get-ChildItem -LiteralPath $cache -Filter '*.c').FullName
    $headers = $plan.compile[0][1] | Select-String -Pattern '-I"?([^"]*?\\lib)"?\s' | ForEach-Object { $_.Matches[0].Groups[1].Value }
    if (!$headers -or !(Test-Path -LiteralPath "$headers\nimbase.h")) { throw 'Cannot find Nim headers' }
    & zig cc -target x86_64-linux-musl -static -w -fno-strict-aliasing -pthread -O2 -s "-I$headers" "-I$PWD\src" @sources -o "$files\SylphiaLobby" -lm -lrt -ldl
    if ($LASTEXITCODE) { throw 'Linux linking failed' }
    if ($Upgrade) {
        Rename-Item -LiteralPath "$files\SylphiaLobby" -NewName 'SylphiaLobby074'
        $launcher = [IO.File]::ReadAllText("$PSScriptRoot\main.py").Replace('"SylphiaLobby"', '"SylphiaLobby074"')
        [IO.File]::WriteAllText("$files\discord074.py", $launcher)
    } else {
        Copy-Item -LiteralPath "$PSScriptRoot\main.py" -Destination "$files\app.py"
        Copy-Item -LiteralPath LICENSE.txt,docs\Nim-license.txt,docs\Basil-MIT.txt -Destination $files
    }
    if ($IncludeLegacy) {
        $catalogue = Join-Path $PWD '.cache\legacy\legacy074.dat'
        if (!(Test-Path -LiteralPath $catalogue)) { throw 'Build the verified legacy archive first.' }
        Copy-Item -LiteralPath $catalogue -Destination $files
    }
    Add-Type -AssemblyName System.IO.Compression.FileSystem
    [IO.Compression.ZipFile]::CreateFromDirectory($files,$zip)
    Write-Output "Ready $zip"
} finally { Pop-Location }
