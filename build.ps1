[CmdletBinding()]
param(
    [string]$Redot = $env:REDOT,
    [switch]$Tests,
    [switch]$Smoke,
    [switch]$Export,
    [string]$Destination = (Join-Path $PSScriptRoot 'build\windows')
)
$ErrorActionPreference = 'Stop'
function Invoke-Checked {
    param([string]$Tool, [string[]]$Arguments)
    & $Tool @Arguments
    if ($LASTEXITCODE -ne 0) { throw "$Tool failed with code $LASTEXITCODE" }
}
function Test-Client {
    param([string]$Tool, [string[]]$Base)
    $log = & $Tool @Base --headless --quit-after 6000 -- --verify 2>&1
    $log | Write-Output
    if ($LASTEXITCODE -ne 0 -or !($log -match 'QA COMPLETE songs=3 input=true') -or
        !($log -match 'QA SAVED true true') -or ($log -match 'SYLPHIA ERROR|QA FAILED|QA TIMEOUT|instances leaked|still in use|^ERROR: (?!Failed to read the root certificate store)')) {
        throw 'Redot runtime verification failed'
    }
}
Push-Location $PSScriptRoot
try {
    New-Item -ItemType Directory -Force bin,.cache | Out-Null
    if ($Tests) {
        foreach ($suite in Get-ChildItem -LiteralPath tests -Filter 'test_*.nim' -File) {
            $name = $suite.BaseName
            Invoke-Checked 'nim' @('c','-r','-d:release','--parallelBuild:6','--hints:off',"--nimcache:.cache/$name","-o:.cache/$name.exe",$suite.FullName)
        }
    }
    Invoke-Checked 'nim' @('c','-d:release','--opt:speed','--parallelBuild:6','--app:lib','--passL:-static-libgcc','--nimcache:.cache/nim','--out:bin/sylphia.dll','--hints:off','src/client.nim')
    if (!$Redot) {
        if ($Export -or $Smoke) { throw 'Set REDOT or pass -Redot with the path to the Redot 26.2 console editor.' }
        return
    }
    Invoke-Checked $Redot @('--headless','--editor','--path','.','--import')
    if ($Smoke) { Test-Client $Redot @('--path','.') }
    if ($Export) {
        New-Item -ItemType Directory -Force -Path $Destination | Out-Null
        $Destination = (Resolve-Path -LiteralPath $Destination).Path
        $exe = Join-Path $Destination 'Sylphia.exe'
        Invoke-Checked $Redot @('--headless','--path','.','--export-release','Windows Desktop',$exe)
        New-Item -ItemType Directory -Force -Path "$Destination\songs" | Out-Null
        Copy-Item -Path 'songs\*' -Destination "$Destination\songs" -Exclude '*.import'
        Copy-Item -LiteralPath LICENSE.txt,README.md,ROADMAP.md -Destination $Destination
        Copy-Item -LiteralPath docs -Destination $Destination -Recurse -Force
        Copy-Item -LiteralPath fonts\OFL.txt -Destination "$Destination\Lato-OFL.txt"
        if ($Smoke) { Test-Client "$Destination\Sylphia.console.exe" @() }
    }
} finally { Pop-Location }
