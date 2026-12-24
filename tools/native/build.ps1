<#
.SYNOPSIS
Builds gmsv_marauth, the optional native accelerator for the Marauth loader, for Windows and Linux, 32 and 64 bit.

.DESCRIPTION
The Windows builds use MSVC (any Visual Studio with the C++ x86/x64 toolset). The Linux builds are cross-compiled
with Zig (https://ziglang.org), targeting glibc 2.17 so they load on every distribution a Garry's Mod server runs
on; on a Linux machine, build.sh does the same with g++. The only dependency is the Garry's Mod Lua headers
(include/GarrysMod/Lua/*.h from garrysmod_common or Facepunch's gmod-module-base).

Copy the result for your server into garrysmod/lua/bin. The framework picks it up on the next boot, and runs
exactly as before when it is absent.

.PARAMETER Headers
A garrysmod_common or gmod-module-base checkout (the folder holding include/GarrysMod/Lua/Interface.h). Defaults to the
GARRYSMOD_COMMON environment variable.

.PARAMETER Targets
Which builds to produce: any of win32, win64, linux, linux64. Defaults to all four.

.PARAMETER Zig
Path to zig.exe for the Linux builds. Defaults to zig on PATH; the Linux targets are skipped with a warning when none is found.

.PARAMETER Install
Optional garrysmod folder; the Windows builds are copied into its lua/bin.

.EXAMPLE
./build.ps1 -Headers D:\Github\garrysmod_common -Install "S:\Garry's Mod Servers\project-resilience\garrysmod"
#>
param(
    [string]$Headers = $env:GARRYSMOD_COMMON,
    [string[]]$Targets = @( "win32", "win64", "linux", "linux64" ),
    [string]$Zig = "",
    [string]$Install = ""
)

$ErrorActionPreference = "Stop"

$include = Join-Path $Headers "include"
if ( -not $Headers -or -not ( Test-Path ( Join-Path $include "GarrysMod\Lua\Interface.h" ) ) ) {
    throw "Point -Headers (or GARRYSMOD_COMMON) at a garrysmod_common or gmod-module-base checkout."
}

$source = Join-Path $PSScriptRoot "marauth_native.cpp"
$buildDir = Join-Path $PSScriptRoot "build"
New-Item -ItemType Directory -Force $buildDir | Out-Null

function Build-Windows( [string]$target ) {
    $installer = "${env:ProgramFiles(x86)}\Microsoft Visual Studio\Installer"
    $vsPath = & "$installer\vswhere.exe" -latest -products * -requires Microsoft.VisualStudio.Component.VC.Tools.x86.x64 -property installationPath
    if ( -not $vsPath ) {
        throw "No Visual Studio installation with the C++ x86/x64 toolset was found."
    }

    $arch = if ( $target -eq "win32" ) { "x86" } else { "x64" }
    $vcvars = Join-Path $vsPath "VC\Auxiliary\Build\vcvarsall.bat"
    $objDir = Join-Path $buildDir "obj_$target"
    $output = Join-Path $buildDir "gmsv_marauth_$target.dll"
    New-Item -ItemType Directory -Force $objDir | Out-Null

    $compile = "cl.exe /nologo /LD /O2 /MT /EHsc /std:c++17 /W4 /I`"$include`" /D_CRT_SECURE_NO_WARNINGS `"$source`" /Fo`"$objDir\\`" /Fe`"$output`" /link /NOIMPLIB /NOEXP"

    $env:PATH = "$installer;$env:PATH"
    cmd.exe /c "`"$vcvars`" $arch >nul && $compile"
    if ( $LASTEXITCODE -ne 0 ) {
        throw "The $target build failed."
    }

    Write-Host "Built $output"
    return $output
}

function Build-Linux( [string]$target, [string]$zigPath ) {
    $triple = if ( $target -eq "linux" ) { "x86-linux-gnu.2.17" } else { "x86_64-linux-gnu.2.17" }
    $output = Join-Path $buildDir "gmsv_marauth_$target.dll"

    & $zigPath c++ -target $triple -shared -fPIC -O2 -std=c++17 -fvisibility=hidden -s "-I$include" $source -o $output
    if ( $LASTEXITCODE -ne 0 ) {
        throw "The $target build failed."
    }

    Write-Host "Built $output"
    return $output
}

$zigPath = $Zig
if ( -not $zigPath ) {
    $found = Get-Command zig -ErrorAction SilentlyContinue
    if ( $found ) { $zigPath = $found.Source }
}

$built = @()
foreach ( $target in $Targets ) {
    switch ( $target ) {
        { $_ -in "win32", "win64" } { $built += Build-Windows $target }
        { $_ -in "linux", "linux64" } {
            if ( -not $zigPath ) {
                Write-Warning "Skipping ${target}: no zig.exe found (pass -Zig, or run build.sh on Linux)."
            } else {
                $built += Build-Linux $target $zigPath
            }
        }
        default { throw "Unknown target '$target'." }
    }
}

if ( $Install ) {
    $binDir = Join-Path $Install "lua\bin"
    New-Item -ItemType Directory -Force $binDir | Out-Null

    foreach ( $file in $built ) {
        if ( $file -like "*_win*.dll" ) {
            Copy-Item $file $binDir -Force
            Write-Host "Installed $( Split-Path $file -Leaf ) into $binDir"
        }
    }
}
