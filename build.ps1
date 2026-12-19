[CmdletBinding()]
param(
    [string[]]$Source,
    [ValidatePattern('^[a-zA-Z0-9_-]+$')][string]$Name = 'RattleSnake',
    [string]$Distro = 'Ubuntu-24.04',
    [switch]$Console
)
$ErrorActionPreference = 'Stop'
Push-Location $PSScriptRoot
try {
    $compiler = (Get-Command 'clang.exe').Source
    if (!(Test-Path -LiteralPath out)) { New-Item -ItemType Directory -Path out | Out-Null }
    if (!$Source) {
        $Source = @(Get-Content engine/sources.txt) + 'tests/renderer.rt'
    }
    foreach ($unit in $Source) {
        if ($unit -notmatch '^[a-zA-Z0-9_/.-]+\.rt$' -or !(Test-Path -LiteralPath $unit -PathType Leaf)) {
            throw "Expected a relative .rt source path, got $unit"
        }
    }
    wsl.exe -d $Distro --exec bash compiler/rattle/compiler/backend/windows/build.sh @Source
    if ($LASTEXITCODE) { throw "Rattle compilation failed ($LASTEXITCODE)" }
    $flags = @('-mwindows')
    if ($Console) { $flags = @('-mconsole') }
    & $compiler -x c -std=gnu17 -O3 -ffp-contract=fast -fno-strict-aliasing -fwrapv -fno-builtin -Wall -Wextra -Werror -Wno-unused-function -Wno-unused-const-variable -Wno-parentheses-equality -Wno-unused-parameter -Wno-unused-value -Wno-sign-compare -Wno-missing-field-initializers '-Wl,--no-insert-timestamp' @flags out/windows.i -o "out/$Name.exe" -luser32 -lgdi32 -lopengl32 -lkernel32 "-L$env:VULKAN_SDK/Lib" -lvulkan-1 -ld3d12 -ldxgi -loleaut32 -ld3dcompiler_47 -lspirv-cross-c-shared
    if ($LASTEXITCODE) { throw "Win64 code generation failed ($LASTEXITCODE)" }
    Write-Host "Built $PSScriptRoot\out\$Name.exe"
} finally { Pop-Location }
