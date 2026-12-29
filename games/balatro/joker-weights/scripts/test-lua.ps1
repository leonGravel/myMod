# Use the game's LuaJIT DLL without starting the game or loading player data.
param([Parameter(Mandatory)][string]$GameDir)
$ErrorActionPreference = 'Stop'
$root = Split-Path -Parent $PSScriptRoot
$library = (Get-Item -LiteralPath "$GameDir/lua51.dll").FullName
$hostType = Add-Type -PassThru -TypeDefinition @"
using System;
using System.Runtime.InteropServices;
public static class LuaTestHost {
    const string DLL = @"$library";
    [DllImport(DLL)] public static extern IntPtr luaL_newstate();
    [DllImport(DLL)] public static extern void luaL_openlibs(IntPtr state);
    [DllImport(DLL)] public static extern int luaL_loadstring(IntPtr state, [MarshalAs(UnmanagedType.LPUTF8Str)] string code);
    [DllImport(DLL)] public static extern int lua_pcall(IntPtr state, int args, int results, int handler);
    [DllImport(DLL)] public static extern IntPtr lua_tolstring(IntPtr state, int index, IntPtr length);
    [DllImport(DLL)] public static extern void lua_close(IntPtr state);
}
"@
$state = $hostType::luaL_newstate()
if (!$state) { throw 'Unable to start Lua.' }
try {
    $hostType::luaL_openlibs($state)
    $source = [IO.File]::ReadAllText("$root/src/JokerWeights.lua")
    $tests = [IO.File]::ReadAllText("$root/tests/weights.lua")
    # Feed source as UTF-8 in memory so non-ASCII checkout paths also work.
    $script = "local function dofile()`n$source`nend`n$tests"
    if ($hostType::luaL_loadstring($state, $script) -or $hostType::lua_pcall($state, 0, 0, 0)) {
        throw [Runtime.InteropServices.Marshal]::PtrToStringUTF8($hostType::lua_tolstring($state, -1, 0))
    }
} finally {
    $hostType::lua_close($state)
}
