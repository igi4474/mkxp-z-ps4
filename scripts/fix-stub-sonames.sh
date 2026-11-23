#!/usr/bin/env bash
# Rebuilds the system-library stubs made by easyrpg-ps4's build-toolchain.sh (orbis-lib-gen) with a
# SONAME. Without one, any build tool that passes a stub by full path (CMake pkg-config imported
# targets, meson) records the absolute host path in DT_NEEDED. Linking with -lfoo gives the same
# DT_NEEDED as before, so existing builds (EasyRPG) are unaffected. Idempotent.
set -euo pipefail
SRC="${SRC:-$HOME/ps4/src}"
OO="${OPENORBIS:-/opt/pacbrew/ps4/openorbis}"
if llvm-readelf -d "$OO/lib/libkernel.so" | grep -q SONAME; then echo ">>> stub SONAMEs already set"; exit 0; fi
echo ">>> rebuilding system-library stubs with SONAME"
cd "$SRC/orbis-lib-gen/build"
n=0
for c in *.c; do
  b="${c%.c}"
  case "$b" in libc|libSceLibcInternal) continue;; esac   # same exclusions as build-toolchain.sh
  clang -ffreestanding -nostdlib -fno-builtin -fPIC -shared -w -Wl,-soname,"$b.so" -o "$OO/lib/$b.so" "$c"
  n=$((n+1))
done
echo "    $n stubs rebuilt"
