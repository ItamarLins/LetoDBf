param([switch]$SkipBuild)
$ErrorActionPreference = 'Stop'
$root = Split-Path $PSScriptRoot -Parent
$work = Join-Path $env:TEMP ('LetoBatch-' + [guid]::NewGuid().ToString('N'))
$oldOption = $env:LETO_LOCAL_INCREMENTAL
New-Item -ItemType Directory $work | Out-Null
Push-Location $root
try {
    $ErrorActionPreference = 'Continue'
    if (!$SkipBuild) {
        & hbmk2 rddleto.hbp -comp=zig -rebuild
        if ($LASTEXITCODE -ne 0) { throw 'RDD build failed' }
    }
    $client = Join-Path $work 'client.exe'
    & hbmk2 tests\test_sql_local_batch.prg letodb.hbc -comp=zig -mt -gtstd ("-o" + $client)
    if ($LASTEXITCODE -ne 0) { throw 'Client build failed' }
    $ErrorActionPreference = 'Stop'
    $env:LETO_LOCAL_INCREMENTAL = '1'
    foreach ($step in @('seed','commit','rollback','interrupt','recover')) {
        & $client $step --disposable
        if ($LASTEXITCODE -ne 0) { throw "$step failed" }
        if ($step -eq 'interrupt' -and !(Test-Path (Join-Path $work '.letodb-tx-active'))) {
            throw 'Snapshot journal missing'
        }
    }
    if (Test-Path (Join-Path $work '.letodb-tx-active')) { throw 'Journal not retired' }
    Write-Host 'Managed local SQL batch: PASS'
} finally {
    $env:LETO_LOCAL_INCREMENTAL = $oldOption
    Pop-Location
    for ($i = 0; $i -lt 40; $i++) {
        try { Remove-Item $work -Recurse -Force; break }
        catch { if ($i -eq 39) { throw }; Start-Sleep -Milliseconds 500 }
    }
}
