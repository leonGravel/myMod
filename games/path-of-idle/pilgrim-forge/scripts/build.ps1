# Run from any directory with PowerShell 7 and the .NET 8 SDK.
[CmdletBinding()]
param(
    [string]$GameDir = $env:PATH_OF_IDLE_DIR,
    [switch]$TestOnly
)
$ErrorActionPreference = 'Stop'
$root = Split-Path -Parent $PSScriptRoot

foreach ($project in 'tests/Rules/RulesTests.csproj', 'tests/Scenarios/ScenarioTests.csproj') {
    dotnet run --project (Join-Path $root $project) -c Release
    if ($LASTEXITCODE -ne 0) { throw "Tests failed in $project" }
}
if ($TestOnly) { return }

if ([string]::IsNullOrWhiteSpace($GameDir)) {
    throw 'Pass -GameDir or set PATH_OF_IDLE_DIR to the directory containing PathOfIdle.exe.'
}
$game = (Resolve-Path -LiteralPath $GameDir).Path
dotnet build (Join-Path $root 'src/PilgrimForge.csproj') -c Release "-p:GameDir=$game"
if ($LASTEXITCODE -ne 0) { throw 'Compilation failed.' }

$dll = Join-Path $root 'src/bin/Release/net6.0/PilgrimForge.dll'
$version = [Reflection.AssemblyName]::GetAssemblyName($dll).Version.ToString(3)
$artifacts = Join-Path $root 'artifacts'
New-Item -ItemType Directory -Path $artifacts -Force | Out-Null
$archive = Join-Path $artifacts "PilgrimForge-$version-Public.zip"
$temp = Join-Path $artifacts ([Guid]::NewGuid().ToString() + '.tmp')
try {
    $zip = [IO.Compression.ZipFile]::Open($temp, 'Create')
    try {
        # Only distribute the plugin and README. The root README also preserves the
        # BepInEx directory when a mod manager strips a single top-level folder.
        [IO.Compression.ZipFileExtensions]::CreateEntryFromFile(
            $zip, $dll, 'BepInEx/plugins/PilgrimForge/PilgrimForge.dll') | Out-Null
        [IO.Compression.ZipFileExtensions]::CreateEntryFromFile(
            $zip, (Join-Path $root 'docs/PilgrimForge.txt'), 'PilgrimForge.txt') | Out-Null
    } finally {
        $zip.Dispose()
    }
    Move-Item -LiteralPath $temp -Destination $archive -Force
} finally {
    if (Test-Path -LiteralPath $temp) { Remove-Item -LiteralPath $temp }
}
Write-Output "Created $archive"
Get-FileHash -LiteralPath $archive -Algorithm SHA256
