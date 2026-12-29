#requires -Version 7.0
[CmdletBinding()]
param(
    [string]$GameDir = $env:BALATRO_DIR,
    [switch]$TestOnly
)
$ErrorActionPreference = 'Stop'
$root = Split-Path -Parent $PSScriptRoot
$lua = Get-Command luajit, lua5.1, lua -CommandType Application -ErrorAction SilentlyContinue |
    Select-Object -First 1
if ($lua) {
    & $lua.Source "$root/tests/weights.lua" "$root/src/JokerWeights.lua"
    if ($LASTEXITCODE -ne 0) { throw 'JokerWeights tests failed.' }
} elseif ($GameDir -and (Test-Path -LiteralPath "$GameDir/lua51.dll")) {
    & "$PSScriptRoot/test-lua.ps1" -GameDir $GameDir
} else {
    throw 'Install Lua 5.1/LuaJIT or supply the Balatro directory via -GameDir or BALATRO_DIR.'
}
if ($TestOnly) { return }

$artifacts = Join-Path $root 'artifacts'
New-Item -ItemType Directory -Path $artifacts -Force | Out-Null
$archive = Join-Path $artifacts 'JokerWeights-1.0.2-Public.zip'
$temp = Join-Path $artifacts ([Guid]::NewGuid().ToString() + '.tmp')
try {
    $zip = [IO.Compression.ZipFile]::Open($temp, 'Create')
    try {
        foreach ($name in 'JokerWeights.lua', 'lovely/weights.toml') {
            [IO.Compression.ZipFileExtensions]::CreateEntryFromFile(
                $zip, (Join-Path $root "src/$name"), "JokerWeights/$name") | Out-Null
        }
        [IO.Compression.ZipFileExtensions]::CreateEntryFromFile(
            $zip, (Join-Path $root 'README.md'), 'JokerWeights/README.md') | Out-Null
    } finally {
        $zip.Dispose()
    }
    $zip = [IO.Compression.ZipFile]::OpenRead($temp)
    try {
        $expected = 'JokerWeights/JokerWeights.lua', 'JokerWeights/lovely/weights.toml', 'JokerWeights/README.md'
        if (Compare-Object $expected $zip.Entries.FullName -CaseSensitive) {
            throw 'Unexpected Vortex archive layout.'
        }
    } finally {
        $zip.Dispose()
    }
    Move-Item -LiteralPath $temp -Destination $archive -Force
} finally {
    if (Test-Path -LiteralPath $temp) { Remove-Item -LiteralPath $temp }
}
Write-Output $archive
