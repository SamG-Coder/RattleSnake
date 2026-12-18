param([string]$Distro = 'Ubuntu-24.04')
$ErrorActionPreference = 'Stop'
Push-Location $PSScriptRoot
try {
    # Windows cannot materialize several filenames in the full compiler tree.
    $rev = git rev-parse HEAD:compiler
    if ($LASTEXITCODE) { throw 'Missing compiler pin' }
    git submodule init compiler
    if ($LASTEXITCODE) { throw 'Cannot initialize compiler' }
    if (!(Test-Path compiler/.git)) {
        $url = git config --get submodule.compiler.url
        git clone --no-checkout $url compiler
        if ($LASTEXITCODE) { throw 'Compiler clone failed' }
    }
    git -C compiler cat-file -e $rev 2>$null
    if ($LASTEXITCODE) {
        git -C compiler fetch origin $rev
        if ($LASTEXITCODE) { throw 'Compiler fetch failed' }
    }
    wsl.exe -d $Distro --exec git -C compiler sparse-checkout set --no-cone /rattle/compiler/backend/windows/ /rattle/compiler/backend/spirv/
    if ($LASTEXITCODE) { throw 'Sparse checkout failed' }
    wsl.exe -d $Distro --exec git -C compiler checkout --detach $rev
    if ($LASTEXITCODE) { throw 'Compiler checkout failed' }
} finally { Pop-Location }
