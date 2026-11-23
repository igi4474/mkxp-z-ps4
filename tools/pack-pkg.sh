#!/usr/bin/env bash
# Packs a PS4 package folder (containing app.gp4) into a .pkg with LibOrbisPkg PkgTool.Core v0.2
# (built for .NET 8 in WSL). Same as tools/build-pkg.bat on Windows.
# usage: pack-pkg.sh <package-folder> <output-dir>
set -euo pipefail
dir="$(cd "$1" && pwd)"; out="$(mkdir -p "$2" && cd "$2" && pwd)"
export DOTNET_SYSTEM_GLOBALIZATION_INVARIANT=1
cd "$dir" && "$(dirname "$(readlink -f "$0")")/pkgtool/PkgTool.Core" pkg_build app.gp4 "$out"
