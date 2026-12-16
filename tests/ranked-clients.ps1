param([Parameter(Mandatory)][string]$Preview)
$ErrorActionPreference='Stop'
$Preview = (Resolve-Path -LiteralPath $Preview).Path
$server = "$Preview\Server\SylphiaLobby.exe"
$testDir = Join-Path $env:TEMP ('sylphia-rank-'+[guid]::NewGuid().ToString('N'))
Write-Output $testDir
$oldData = $env:SYLPHIA_DATA
$oldPort = $env:SERVER_PORT
$oldBind = $env:SYLPHIA_BIND
$oldApp = $env:APPDATA
$service = $null
$players = @()
try {
    $env:SYLPHIA_DATA = $testDir
    $env:SERVER_PORT = '38472'
    $env:SYLPHIA_BIND = '127.0.0.1'
    $env:APPDATA = "$testDir\testdata"
    New-Item -ItemType Directory -Force -Path "$testDir\songs","$testDir\maps",$env:APPDATA | Out-Null
    Copy-Item -Path "$Preview\Sylphia-Windows-v0.7.0\Sylphia.*" -Destination $testDir
    Copy-Item -LiteralPath "$PSScriptRoot\..\launch\sfx\new_best.wav" -Destination "$testDir\songs\fixture.wav"
    'fixture,1|1|250,1|1|375,1|1|500,1|1|600' | Set-Content -NoNewline -Encoding ascii "$testDir\songs\fixture.txt"
    Copy-Item -Path "$testDir\songs\*" -Destination "$testDir\maps"
    & $server --list | Set-Content -Encoding ascii "$testDir\approved.txt"
    $service = Start-Process -FilePath $server -WorkingDirectory $testDir -RedirectStandardOutput "$testDir\lobby.log" -RedirectStandardError "$testDir\lobby.err" -WindowStyle Hidden -PassThru
    Start-Sleep -Milliseconds 400
    if ($service.HasExited) { throw "Local port unavailable or server failed. Check $testDir\lobby.err" }
    foreach($role in @('host','guest')) {
        $players += Start-Process -FilePath "$testDir\Sylphia.exe" -WorkingDirectory $testDir -ArgumentList '--headless','--audio-driver','Dummy','--quit-after','5000','--','--verify',"--rank-$role" -RedirectStandardOutput "$testDir\$role.log" -RedirectStandardError "$testDir\$role.err" -WindowStyle Hidden -PassThru
    }
    foreach ($p in $players) { $p.WaitForExit(45000) | Out-Null }
    Get-Content "$testDir\host.err","$testDir\guest.err","$testDir\lobby.err" | Select-Object -Last 12
    foreach($role in @('host','guest')) {
        $log = Get-Content "$testDir\$role.log"
        $log | Select-String 'READY|LIBRARY|PLAY|QA|RESULT|EXIT|Sylphia:'
        if (!($log -match 'QA RANK verified=true score=[1-9]\d* pp=[1-9]')) { throw "$role verification failed" }
    }
    $board = Get-Content "$testDir\scores\*.json" -Raw | ConvertFrom-Json
    if ($board.Count -ne 2 -or 'Guest' -notin $board.name -or 'Host' -notin $board.name) {throw 'Expected two verified players'}
    $board | Select-Object name,score,pp
} finally {
    foreach ($p in $players) { if (!$p.HasExited) { $p.Kill() } }
    if ($service -and !$service.HasExited) { $service.Kill() }
    $env:SYLPHIA_DATA = $oldData
    $env:SERVER_PORT = $oldPort
    $env:SYLPHIA_BIND = $oldBind
    $env:APPDATA = $oldApp
}
