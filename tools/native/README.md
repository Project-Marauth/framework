# gmsv_marauth

Optional native module for the Marauth server. The framework runs without it; with it, the server boots and
refreshes Lua faster.

## What it does

- **Puts the gamemodes folder first on the Lua search path.** Without it, every `include` and `AddCSLuaFile`
  looks through each mounted addon's `lua/` folder before it reaches `gamemodes/`. On a server with a dozen
  folder addons that is the better part of a millisecond per file, for every one of the ~2,600 files the
  framework and a schema load. Measured on the Project Resilience server: `AddCSLuaFile` went from ~0.5 ms to
  ~13 us per call, a 64-bit boot from ~5.9 s to ~2 s of Lua, and a 32-bit boot from 28 s to 4 s.
- **Scans gamemode folders natively** so a Lua refresh checks every file's timestamp in one directory walk
  instead of thousands of `file.Time` calls.

It changes nothing it cannot verify. Before touching the search path it proves the engine's filesystem
interface is laid out the way it expects (by matching two small methods' machine code on Windows, and the
exported method names on Linux) and refuses otherwise. If a Garry's Mod update ever trips that check, the
boot log says so (`Native module loaded, Lua search path left alone (...)`) and everything keeps working the
slow way; `marauth.native.GetFileSystemStatus()` prints what it found so the check can be updated.

## Install

Copy the build for your server's platform into `garrysmod/lua/bin/`:

| Server | File |
|---|---|
| Windows, 64-bit (`srcds_win64`) | `gmsv_marauth_win64.dll` |
| Windows, 32-bit (`srcds`) | `gmsv_marauth_win32.dll` |
| Linux, 64-bit | `gmsv_marauth_linux64.dll` |
| Linux, 32-bit | `gmsv_marauth_linux.dll` |

Restart the server. The boot log shows `[MARAUTH] Native module loaded, Lua search path prioritised (...)`.
To keep the module but leave the search path alone, set `marauth_native_lua_path 0` and restart. Clients never
need it.

## Build

You need the Garry's Mod Lua headers: a checkout of
[garrysmod_common](https://github.com/danielga/garrysmod_common) or
[gmod-module-base](https://github.com/Facepunch/gmod-module-base) (anything with
`include/GarrysMod/Lua/Interface.h`).

- **Windows** (Visual Studio with the C++ toolset; [Zig](https://ziglang.org) for the Linux builds):
  `./build.ps1 -Headers <checkout> -Zig <path\to\zig.exe>` builds all four into `build/`.
  `-Targets win64` limits it, `-Install <garrysmod folder>` copies the Windows builds into `lua/bin`.
- **Linux** (g++, plus g++-multilib for 32-bit): `./build.sh <checkout>`.

The Linux builds target glibc 2.17, so they load on any distribution a Garry's Mod server runs on.
