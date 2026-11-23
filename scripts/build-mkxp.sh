#!/usr/bin/env bash
# Builds mkxp-z for PS4 with meson against the dependencies from build-deps.sh/build-ruby.sh
# (all found through pkg-config: default_system=enabled, no vendored subprojects except theoraplay).
# Output: $BUILD/mkxp-z.x86_64 (ELF) -> $BUILD/eboot.bin (fake-signed SELF).
# usage: build-mkxp.sh [--reconfigure]
set -euo pipefail

HERE="$(cd "$(dirname "$0")/.." && pwd)"
SRC="${SRC:-$HOME/ps4/src}"
MKXPZ="${MKXPZ:-$SRC/mkxp-z}"
BUILD="${BUILD:-$MKXPZ/build-ps4}"
MESON="${MESON:-$HOME/ps4/tools/meson}"
export OPENORBIS="${OPENORBIS:-/opt/pacbrew/ps4/openorbis}"
OO="$OPENORBIS"
export PKG_CONFIG_PATH="$OO/usr/lib/pkgconfig"
export PKG_CONFIG_LIBDIR="$OO/usr/lib/pkgconfig"

# ps4compat's link flags (ld --wrap list) go into every link, like rubytest's pkg-config ps4compat.
compat_libs=$("$OO/usr/bin/openorbis-pkg-config" --libs ps4compat)
link_args=""
for f in $compat_libs; do
  case "$f" in --wrap=*) f="-Wl,$f" ;; esac
  link_args+="'$f', "
done
link_args+="'-u', '__cxa_thread_atexit_impl', '-lSceSysmodule', '-lSceSystemService', '-lSceNet'"

CROSS="$BUILD-cross.ini"
flags="'--target=x86_64-pc-freebsd12-elf', '-D__PS4__', '-D__OPENORBIS__', '-D__ORBIS__', '-DPS4', '-D__BSD_VISIBLE', '-D_BSD_SOURCE', '-fPIC', '-funwind-tables', '-fdeclspec', '-isysroot', '$OO', '-isystem', '$OO/include', '-I$OO/usr/include'"
cat > "$CROSS" <<EOF
[binaries]
c = '$HERE/scripts/ps4-cc'
cpp = '$HERE/scripts/ps4-c++'
ar = '$OO/bin/llvm-ar'
ranlib = '$OO/bin/llvm-ranlib'
strip = '$OO/bin/llvm-strip'
pkg-config = '$OO/usr/bin/openorbis-pkg-config'
cmake = 'false'

[built-in options]
c_args = [$flags]
cpp_args = ['-isystem', '$OO/include/c++/v1', $flags]
c_link_args = [$link_args]
cpp_link_args = [$link_args]

[properties]
needs_exe_wrapper = true
pkg_config_libdir = '$OO/usr/lib/pkgconfig'

[host_machine]
system = 'freebsd'
cpu_family = 'x86_64'
cpu = 'x86_64'
endian = 'little'
EOF

cd "$MKXPZ"
if [ ! -f "$BUILD/build.ninja" ] || [ "${1:-}" = "--reconfigure" ]; then
  "$MESON" setup "$BUILD" --cross-file "$CROSS" ${1:+--wipe} \
    -Ddefault_system=enabled -Dgfx_backend=gles -Dopenssl=disabled -Dangle=disabled -Dextra_shaders=disabled \
    -Duse_miniffi=false -Dbuildtype=release -Db_staticpic=true -Db_asneeded=false -Db_lundef=true
fi
ninja -C "$BUILD" ${NINJAFLAGS:-}
cd "$BUILD"
OO_PS4_TOOLCHAIN="$OO" "$OO/bin/create-fself" -in=mkxp-z.x86_64 -out=mkxp-z.oelf --eboot eboot.bin \
  --paid 0x3800000000000035 \
  --authinfo 000000000000000000000000001C004000FF000000000080000000000000000000000000000000000000008000400040000000000000008000000000000000080040FFFF000000F000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000
ls -la "$BUILD/eboot.bin"
