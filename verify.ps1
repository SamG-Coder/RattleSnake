$ErrorActionPreference = 'Stop'
Set-Location -LiteralPath $PSScriptRoot
./build.ps1 -Source compiler/rattle/compiler/backend/windows/tests/smoke.rt -Name smoke -Console
& ./out/smoke.exe
if ($LASTEXITCODE) { throw 'Smoke failed' }
./build.ps1
Push-Location out
try {
    $run = Start-Process -FilePath .\RattleSnake.exe -ArgumentList '--bench' -Wait -PassThru -WindowStyle Hidden
    if ($run.ExitCode) { throw "Benchmark failed $($run.ExitCode)" }
    Get-Item timings.bin
} finally { Pop-Location }
