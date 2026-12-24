#!/usr/bin/env bash
# Builds gmsv_marauth_linux.dll (32-bit) and gmsv_marauth_linux64.dll (64-bit) with g++ on a Linux machine.
#
#   ./build.sh /path/to/garrysmod_common [linux|linux64 ...]
#
# The argument is a garrysmod_common or gmod-module-base checkout (the folder holding
# include/GarrysMod/Lua/Interface.h); it defaults to $GARRYSMOD_COMMON. The 32-bit build needs g++-multilib.
# Copy the result into garrysmod/lua/bin on the server. From Windows, build.ps1 cross-compiles the same
# targets with Zig instead.
set -euo pipefail

headers="${1:-${GARRYSMOD_COMMON:-}}"
shift || true
targets=("$@")
if [ ${#targets[@]} -eq 0 ]; then
    targets=(linux linux64)
fi

if [ -z "$headers" ] || [ ! -f "$headers/include/GarrysMod/Lua/Interface.h" ]; then
    echo "Pass a garrysmod_common or gmod-module-base checkout (or set GARRYSMOD_COMMON)." >&2
    exit 1
fi

here="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
mkdir -p "$here/build"

for target in "${targets[@]}"; do
    case "$target" in
        linux) arch=-m32 ;;
        linux64) arch=-m64 ;;
        *) echo "Unknown target '$target'." >&2; exit 1 ;;
    esac

    g++ "$arch" -shared -fPIC -O2 -std=c++17 -fvisibility=hidden -static-libstdc++ -static-libgcc -s \
        -I"$headers/include" "$here/marauth_native.cpp" -o "$here/build/gmsv_marauth_$target.dll" -ldl
    echo "Built $here/build/gmsv_marauth_$target.dll"
done
