param([Parameter(Mandatory)][string]$Preview, [switch]$Render, [switch]$Solo)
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
    New-Item -ItemType Directory -Force -Path "$testDir\host\songs","$testDir\guest","$testDir\maps",$env:APPDATA | Out-Null
    foreach($role in @('host','guest')) {
        Copy-Item -Path "$Preview\Sylphia-Ranked-Windows-v0.7.5\Sylphia.*" -Destination "$testDir\$role"
    }
    foreach($map in @('First','Second')) {
        Copy-Item -LiteralPath "$PSScriptRoot\..\launch\sfx\new_best.wav" -Destination "$testDir\maps\$map.wav"
        $notes = if($map -eq 'First'){'1|1|250,1|1|375,1|1|500,1|1|600'}else{'1|1|150,1|1|230,1|1|310,1|1|390,1|1|470'}
        "Preview - $map,$notes" | Set-Content -NoNewline -Encoding ascii "$testDir\maps\$map.txt"
    }
    if ($Solo -or !$Render) {
        Copy-Item -Path "$testDir\maps\*" -Destination "$testDir\host\songs"
        Copy-Item -LiteralPath "$PSScriptRoot\..\art\sylphia.png" -Destination "$testDir\host\songs\cover.png"
    }
    & $server --list | Set-Content -Encoding ascii "$testDir\approved.txt"
    Copy-Item -LiteralPath "$testDir\approved.txt" -Destination "$testDir\share.txt"
    $service = Start-Process -FilePath $server -WorkingDirectory $testDir -RedirectStandardOutput "$testDir\lobby.log" -RedirectStandardError "$testDir\lobby.err" -WindowStyle Hidden -PassThru
    Start-Sleep -Milliseconds 400
    if ($service.HasExited) { throw "Local port unavailable or server failed. Check $testDir\lobby.err" }
    $participants = if ($Solo) { @('host') } else { @('host','guest') }
    foreach($role in $participants) {
        $display = if ($Render -and $role -eq 'host') {'--windowed','--resolution','1280x720'} else {'--headless'}
        $mode = if ($Solo) { '--rank-solo' } else { "--rank-$role" }
        $arguments = @($display) + @('--audio-driver','Dummy','--quit-after','35000','--','--verify',$mode)
        $players += Start-Process -FilePath "$testDir\$role\Sylphia.exe" -WorkingDirectory "$testDir\$role" -ArgumentList $arguments -RedirectStandardOutput "$testDir\$role.log" -RedirectStandardError "$testDir\$role.err" -WindowStyle Hidden -PassThru
    }
    foreach ($p in $players) { $p.WaitForExit(55000) | Out-Null }
    if ($Solo) {
        Get-Content "$testDir\host.err","$testDir\lobby.err" | Select-Object -Last 12
        $log = Get-Content "$testDir\host.log"
        $log | Select-String 'READY|LIBRARY|PLAY|QA|RESULT|EXIT|CAPTURE|Sylphia:'
        if (!($log -match 'QA SOLO verified=true score=[1-9]\d* pp=[1-9]')) { throw 'Solo verification failed' }
        return
    }
    Get-Content "$testDir\host.err","$testDir\guest.err","$testDir\lobby.err" | Select-Object -Last 12
    foreach($role in @('host','guest')) {
        $log = Get-Content "$testDir\$role.log"
        $log | Select-String 'READY|LIBRARY|PLAY|QA|RESULT|EXIT|Sylphia:'
        if (@($log -match 'QA RANK verified=true score=[1-9]\d* pp=[1-9]').Count -ne 2 -or !($log -match 'maps=2$') -or !($log -match 'QA RANK standings=2')) { throw "$role verification failed" }
        if (($role -eq 'guest' -or $Render) -and @($log -match 'QA RANK fetching').Count -ne 2) {throw 'Expected two downloads'}
        if ($role -eq 'host' -and $Render -and !($log -match 'QA CREATE clicked')) {throw 'Create room click failed'}
    }
    $files = @(Get-ChildItem "$testDir\scores\*.json")
    if ($files.Count -ne 2) {throw 'Expected two map boards'}
    foreach ($file in $files) {
        $board = Get-Content -LiteralPath $file.FullName -Raw | ConvertFrom-Json
        if ($board.Count -ne 2 -or 'Guest' -notin $board.name -or 'Host' -notin $board.name) {throw 'Expected two verified players'}
        $board | Select-Object name,score,pp
    }
} finally {
    foreach ($p in $players) { if (!$p.HasExited) { $p.Kill() } }
    if ($service -and !$service.HasExited) { $service.Kill() }
    $env:SYLPHIA_DATA = $oldData
    $env:SERVER_PORT = $oldPort
    $env:SYLPHIA_BIND = $oldBind
    $env:APPDATA = $oldApp
}
