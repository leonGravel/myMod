# Use Balatro's LuaJIT DLL (lua51.dll) to run unit & simulation tests without starting the game or touching saves.
param([Parameter(Mandatory)][string]$GameDir)
$ErrorActionPreference = 'Stop'
$root = Split-Path -Parent $PSScriptRoot
$library = (Get-Item -LiteralPath "$GameDir/lua51.dll").FullName

$typeName = 'BalatroBotLuaHost_' + [Guid]::NewGuid().ToString('N')
$hostType = Add-Type -PassThru -TypeDefinition @"
using System;
using System.Runtime.InteropServices;
public static class $typeName {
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
if (!$state) { throw 'Unable to start Lua state.' }
try {
    $hostType::luaL_openlibs($state)
    $srcRoot = ($root -replace '\\', '/') + '/src/'
    $jwFile = ((Split-Path -Parent $root) -replace '\\', '/') + '/joker-weights/src/JokerWeights.lua'
    $testCode = [IO.File]::ReadAllText("$root/tests/balatrobot_tests.lua")
    $prelude = "MOD_SRC_ROOT = '$srcRoot'`nJOKER_WEIGHTS_SRC = '$jwFile'`n"
    $fullScript = $prelude + $testCode
    if ($hostType::luaL_loadstring($state, $fullScript) -or $hostType::lua_pcall($state, 0, 0, 0)) {
        throw [Runtime.InteropServices.Marshal]::PtrToStringUTF8($hostType::lua_tolstring($state, -1, 0))
    }
} finally {
    $hostType::lua_close($state)
}
