#requires -Version 7.0
[CmdletBinding()]
param(
    [string]$GameDir = $env:BALATRO_DIR,
    [switch]$TestOnly
)
$ErrorActionPreference = 'Stop'
$root = Split-Path -Parent $PSScriptRoot

if (-not $GameDir) {
    $candidates = [System.Collections.Generic.List[string]]::new()
    try {
        $steamPath = (Get-ItemProperty -Path 'HKCU:\Software\Valve\Steam' -Name 'SteamPath' -ErrorAction SilentlyContinue).SteamPath
        if ($steamPath) {
            $candidates.Add((Join-Path $steamPath 'steamapps/common/Balatro'))
            $vdf = Join-Path $steamPath 'steamapps/libraryfolders.vdf'
            if (Test-Path -LiteralPath $vdf) {
                foreach ($m in [regex]::Matches((Get-Content -LiteralPath $vdf -Raw), '"path"\s+"([^"]+)"')) {
                    $lib = $m.Groups[1].Value -replace '\\\\', '\'
                    $candidates.Add((Join-Path $lib 'steamapps/common/Balatro'))
                }
            }
        }
    } catch {}
    $candidates.Add('C:\Program Files (x86)\Steam\steamapps\common\Balatro')
    foreach ($candidate in $candidates) {
        if (Test-Path -LiteralPath "$candidate/lua51.dll") {
            $GameDir = $candidate
            break
        }
    }
}

$lua = Get-Command luajit, lua5.1, lua -CommandType Application -ErrorAction SilentlyContinue |
    Select-Object -First 1
if ($lua) {
    & $lua.Source "$root/tests/balatrobot_tests.lua" "$root/src/" "$root/../joker-weights/src/JokerWeights.lua"
    if ($LASTEXITCODE -ne 0) { throw 'BalatroBot tests failed.' }
} elseif ($GameDir -and (Test-Path -LiteralPath "$GameDir/lua51.dll")) {
    & "$PSScriptRoot/test-lua.ps1" -GameDir $GameDir
} else {
    throw 'Install Lua 5.1/LuaJIT or supply the Balatro directory via -GameDir or BALATRO_DIR.'
}

if ($TestOnly) { return }

Add-Type -AssemblyName System.IO.Compression
Add-Type -AssemblyName System.IO.Compression.FileSystem

$artifacts = Join-Path $root 'artifacts'
New-Item -ItemType Directory -Path $artifacts -Force | Out-Null
$archive = Join-Path $artifacts 'BalatroBot-1.0.0-Public.zip'
$temp = Join-Path $artifacts ([Guid]::NewGuid().ToString() + '.tmp')

$srcRoot = (Get-Item -LiteralPath (Join-Path $root 'src')).FullName
$srcFiles = Get-ChildItem -LiteralPath $srcRoot -Recurse -File | Sort-Object FullName

try {
    $zip = [IO.Compression.ZipFile]::Open($temp, 'Create')
    try {
        $expected = [System.Collections.Generic.List[string]]::new()
        foreach ($f in $srcFiles) {
            $rel = $f.FullName.Substring($srcRoot.Length).TrimStart('\', '/') -replace '\\', '/'
            $entryName = "BalatroBot/$rel"
            [IO.Compression.ZipFileExtensions]::CreateEntryFromFile($zip, $f.FullName, $entryName) | Out-Null
            $expected.Add($entryName)
        }
        [IO.Compression.ZipFileExtensions]::CreateEntryFromFile(
            $zip, (Join-Path $root 'README.md'), 'BalatroBot/README.md') | Out-Null
        $expected.Add('BalatroBot/README.md')
        [IO.Compression.ZipFileExtensions]::CreateEntryFromFile(
            $zip, (Join-Path $root 'docs/BalatroBot.txt'), 'BalatroBot/docs/BalatroBot.txt') | Out-Null
        $expected.Add('BalatroBot/docs/BalatroBot.txt')
        foreach ($pyScript in @('agent.py', 'cpp_factory.py')) {
            [IO.Compression.ZipFileExtensions]::CreateEntryFromFile(
                $zip, (Join-Path $root "scripts/$pyScript"), "BalatroBot/scripts/$pyScript") | Out-Null
            $expected.Add("BalatroBot/scripts/$pyScript")
        }
    } finally {
        $zip.Dispose()
    }

    $zip = [IO.Compression.ZipFile]::OpenRead($temp)
    try {
        foreach ($entry in $zip.Entries) {
            if ($entry.FullName -notmatch '^BalatroBot/[A-Za-z0-9_./-]+$' -or $entry.FullName -match '\.\.') {
                throw "Invalid archive path: $($entry.FullName)"
            }
        }
        if (Compare-Object ($expected | Sort-Object) ($zip.Entries.FullName | Sort-Object) -CaseSensitive) {
            throw 'Unexpected Vortex archive layout.'
        }
        foreach ($mustHave in @(
            'BalatroBot/balatrobot.json',
            'BalatroBot/balatrobot.lua',
            'BalatroBot/settings.lua',
            'BalatroBot/core/server.lua',
            'BalatroBot/core/dispatcher.lua',
            'BalatroBot/endpoints/achievements.lua',
            'BalatroBot/endpoints/weights.lua',
            'BalatroBot/endpoints/step.lua',
            'BalatroBot/utils/joker_weights.lua',
            'BalatroBot/utils/achievements.lua',
            'BalatroBot/utils/solver.lua',
            'BalatroBot/scripts/agent.py',
            'BalatroBot/scripts/cpp_factory.py'
        )) {
            if ($mustHave -notin $zip.Entries.FullName) {
                throw "Missing required entry in ZIP: $mustHave"
            }
        }
    } finally {
        $zip.Dispose()
    }

    Move-Item -LiteralPath $temp -Destination $archive -Force
} finally {
    if (Test-Path -LiteralPath $temp) { Remove-Item -LiteralPath $temp }
}
Write-Output $archive
