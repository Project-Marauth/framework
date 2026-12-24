<#
.SYNOPSIS
    Compiles the HUD surface shaders in this folder and installs them into content/shaders/fxc.

.DESCRIPTION
    Every `*_ps2x.hlsl` file beside this script is one shader. A source that contains the marker
    MARAUTH_PS30 is built for shader model 3 whatever -Version says, and every `*_vs2x.hlsl` is a
    vertex shader for one of those, which is always vs_3_0. ShaderCompile substitutes the -ver
    value for the `2x` in the filename, so `marauth_hud_crt_ps2x.hlsl` compiles to
    `marauth_hud_crt_ps20b.vcs`, which is the name `marauth.hud:RegisterShader` passes as `pixshader`.

    ShaderCompile writes its output relative to the working directory, while -shaderpath is only the
    #include base, so this script runs with both set to the shader source folder and then relocates the
    results. It exits non-zero when any shader fails, so CI can gate on it.

    Files are installed into content/shaders/fxc, which ships to players as the Workshop content
    item. Garry's Mod loads a custom .vcs from there, from a folder addon and from the content/
    directory of the gamemode being played; marauth.hud:ResolveShader covers a client that has the
    file somewhere else.

.PARAMETER Name
    Compile only the shader with this base name (with or without the `_ps2x.hlsl` suffix), along with the vertex
    shader of the same name if it has one.

.PARAMETER Version
    Shader model to target. Defaults to 20b, which is what the HUD shaders are written against.

.PARAMETER NoInstall
    Compile and leave the output in the staging folder without copying it into content/shaders/fxc.

.EXAMPLE
    .\tools\shaders\build_shaders.ps1

.EXAMPLE
    .\tools\shaders\build_shaders.ps1 -Name marauth_hud_crt
#>
[CmdletBinding()]
param(
    [string] $Name = "",
    [ValidateSet( "20b", "30" )]
    [string] $Version = "20b",
    [switch] $NoInstall
)

$ErrorActionPreference = "Stop"

function Write-Step( [string] $Message ) {
    Write-Host "==> $Message" -ForegroundColor Cyan
}

$sourceDir = $PSScriptRoot
$compiler = Join-Path $sourceDir "bin\ShaderCompile.exe"
$stagingDir = Join-Path $sourceDir "shaders\fxc"
$installDir = Join-Path ( Split-Path ( Split-Path $sourceDir -Parent ) -Parent ) "content\shaders\fxc"

if ( -not ( Test-Path $compiler ) ) {
    throw "ShaderCompile.exe is missing from $( Split-Path $compiler -Parent ). See tools/shaders/README.md."
}

$sources = Get-ChildItem -Path $sourceDir -Filter "*.hlsl" | Where-Object { $_.Name -match "_[pv]s2x\.hlsl$" } | Sort-Object Name

if ( $Name ) {
    $wanted = $Name -replace "_[pv]s2x(\.hlsl)?$", ""
    $sources = @( $sources | Where-Object { ( $_.BaseName -replace "_[pv]s2x$", "" ) -eq $wanted } )

    if ( -not $sources ) {
        throw "No shader source named $wanted in $sourceDir."
    }
}

if ( -not $sources ) {
    throw "No shader sources found in $sourceDir."
}

if ( Test-Path $stagingDir ) {
    Remove-Item -Recurse -Force $stagingDir
}

$failed = @()

Push-Location $sourceDir
try {
    foreach ( $source in $sources ) {
        $target = $Version
        if ( $source.Name -match "_vs2x\.hlsl$" -or ( Select-String -Path $source.FullName -Pattern "MARAUTH_PS30" -SimpleMatch -Quiet ) ) {
            $target = "30"
        }

        Write-Step "Compiling $( $source.Name ) ($target)"

        $output = & $compiler /O 3 -ver $target -shaderpath $sourceDir $source.FullName | Out-String
        $compiledName = ( $source.BaseName -replace "2x$", $target ) + ".vcs"
        $compiled = Join-Path $stagingDir $compiledName

        # ShaderCompile reports a failed compile on stderr and still exits 0, so the output file is the
        # only reliable success signal.
        if ( -not ( Test-Path $compiled ) ) {
            Write-Host $output
            $failed += $source.Name
        }
    }
}
finally {
    Pop-Location
}

if ( $failed.Count -gt 0 ) {
    throw "Failed to compile: $( $failed -join ', ' )"
}

if ( $NoInstall ) {
    Write-Step "Compiled to $stagingDir (install skipped)"
    exit 0
}

New-Item -ItemType Directory -Force $installDir | Out-Null

foreach ( $vcs in Get-ChildItem -Path $stagingDir -Filter "*.vcs" ) {
    Copy-Item -Force $vcs.FullName ( Join-Path $installDir $vcs.Name )
    Write-Host "    $( $vcs.Name ) -> content/shaders/fxc"
}

Remove-Item -Recurse -Force ( Join-Path $sourceDir "shaders" )

Write-Step "Installed $( $sources.Count ) shader(s) into content/shaders/fxc"
