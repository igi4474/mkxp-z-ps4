#!/usr/bin/env bash
# Cross-compiles the extra dependencies mkxp-z needs for PS4 into $OPENORBIS/usr, on top of
# easyrpg-ps4's toolchain and dependencies (run its build-toolchain.sh and build-deps.sh first:
# they provide zlib, libpng, freetype, ogg, vorbis, SDL2 (PacBrew), pixman, expat, ...).
#
# Versions and source tarballs are the ones pinned by mkxp-z's own meson wraps
# (subprojects/*.wrap), checked against the sha256 recorded there.
set -euo pipefail

HERE="$(cd "$(dirname "$0")/.." && pwd)"
SRC="${SRC:-$HOME/ps4/src}"
MKXPZ="${MKXPZ:-$SRC/mkxp-z}"
export OPENORBIS="${OPENORBIS:-/opt/pacbrew/ps4/openorbis}"
source "$OPENORBIS/ps4vars.sh"
D="$SRC/mkxp-deps"
P="$OPENORBIS/usr"
LOG="${LOG:-$HOME/ps4/logs/mkxp-deps}"
mkdir -p "$D/dl" "$LOG"
"$HERE/scripts/fix-stub-sonames.sh"
"$HERE/scripts/fix-toolchain-headers.sh"

[ -d "$MKXPZ" ] || git clone -q https://github.com/mkxp-z/mkxp-z "$MKXPZ"
git -C "$MKXPZ" checkout -q ae7e0c1d

wrapval() { sed -n "s/^$2 *= *//p" "$MKXPZ/subprojects/$1.wrap" | head -1; }

fetch() { # wrap-name -> prints extracted source dir
  local w=$1 url file hash dir
  url=$(wrapval "$w" source_url); file=$(wrapval "$w" source_filename)
  hash=$(wrapval "$w" source_hash); dir=$(wrapval "$w" directory)
  [ -n "$file" ] || file=$(basename "$url")
  if [ ! -f "$D/dl/$file" ]; then curl -sSfL -o "$D/dl/$file.part" "$url" && mv "$D/dl/$file.part" "$D/dl/$file"; fi
  echo "$hash  $D/dl/$file" | sha256sum -c --quiet - >&2 || { echo "sha256 mismatch: $file" >&2; exit 1; }
  [ -d "$D/$dir" ] || tar -xf "$D/dl/$file" -C "$D"
  echo "$D/$dir"
}

pat() { # apply patches/<file> to srcdir once
  patch -d "$1" -p1 -N --dry-run -s < "$HERE/patches/$2" > /dev/null 2>&1 && patch -d "$1" -p1 -N -s < "$HERE/patches/$2" || true
}

done_or() { # skip a library that already built (FORCE=1 rebuilds everything)
  [ -z "${FORCE:-}" ] && [ -f "$LOG/$1.done" ] && { echo ">>> $1 (already built)"; return 0; }
  return 1
}

cm() { # cmake build: name srcdir [extra args...]
  local name=$1 src=$2; shift 2
  done_or "$name" && return 0
  echo ">>> $name"
  rm -rf "$src/build-ps4" && mkdir -p "$src/build-ps4" && cd "$src/build-ps4"
  openorbis-cmake -G Ninja -DCMAKE_INSTALL_PREFIX="$P" -DCMAKE_BUILD_TYPE=Release \
    -DBUILD_SHARED_LIBS=OFF -DCMAKE_POLICY_VERSION_MINIMUM=3.5 "$@" .. > "$LOG/$name-cfg.log" 2>&1 \
    || { echo "configure failed: $name (see $LOG/$name-cfg.log)"; exit 1; }
  ninja > "$LOG/$name-build.log" 2>&1 || { echo "build failed: $name (see $LOG/$name-build.log)"; exit 1; }
  ninja install > "$LOG/$name-install.log" 2>&1 && touch "$LOG/$name.done"
}

at() { # autotools build: name srcdir [extra configure args...]
  local name=$1 src=$2; shift 2
  done_or "$name" && return 0
  echo ">>> $name"
  cd "$src"
  ./configure --host=x86_64-pc-freebsd --prefix="$P" --disable-shared --enable-static "$@" \
    > "$LOG/$name-cfg.log" 2>&1 || { echo "configure failed: $name (see $LOG/$name-cfg.log)"; exit 1; }
  make -j"$(nproc)" > "$LOG/$name-build.log" 2>&1 || { echo "build failed: $name (see $LOG/$name-build.log)"; exit 1; }
  make install > "$LOG/$name-install.log" 2>&1 && touch "$LOG/$name.done"
}

S=$(fetch libffi);      at libffi "$S" --disable-docs --disable-multi-os-directory ac_cv_func_memfd_create=no
S=$(fetch libyaml);     cm libyaml "$S" -DBUILD_TESTING=OFF
S=$(fetch uchardet);    sed -i '/add_subdirectory(test)/d' "$S/CMakeLists.txt"   # C test exe can't link the C++ lib here
                        cm uchardet "$S" -DBUILD_BINARY=OFF -DBUILD_STATIC=ON
S=$(fetch physfs);      pat "$S" physfs-ps4.patch
                        CFLAGS="$CFLAGS -DPHYSFS_NO_CDROM_SUPPORT=1" cm physfs "$S" -DPHYSFS_BUILD_SHARED=OFF -DPHYSFS_BUILD_TEST=OFF -DPHYSFS_BUILD_DOCS=OFF
S=$(fetch theora)
if ! done_or theora; then   # library + headers only: the helper program vp3huff can't link here
  echo ">>> theora"; cd "$S"
  ./configure --host=x86_64-pc-freebsd --prefix="$P" --disable-shared --enable-static --disable-examples \
    --disable-encode --disable-oggtest --disable-vorbistest --disable-sdltest > "$LOG/theora-cfg.log" 2>&1
  make -C lib -j"$(nproc)" libtheoradec.la libtheoraenc.la libtheora.la > "$LOG/theora-build.log" 2>&1 \
    || { echo "build failed: theora (see $LOG/theora-build.log)"; exit 1; }
  make -C lib install-libLTLIBRARIES > "$LOG/theora-install.log" 2>&1 && make -C include install >> "$LOG/theora-install.log" 2>&1
  make install-pkgconfigDATA >> "$LOG/theora-install.log" 2>&1 && touch "$LOG/theora.done"
fi
S=$(fetch openal-soft); cm openal-soft "$S" -DLIBTYPE=STATIC -DALSOFT_UTILS=OFF -DALSOFT_EXAMPLES=OFF \
  -DALSOFT_TESTS=OFF -DALSOFT_INSTALL_CONFIG=OFF -DALSOFT_INSTALL_HRTF_DATA=OFF -DALSOFT_INSTALL_AMBDEC_PRESETS=OFF \
  -DALSOFT_BACKEND_SDL2=ON -DALSOFT_REQUIRE_SDL2=ON -DALSOFT_BACKEND_WAVE=OFF -DALSOFT_BACKEND_ALSA=OFF \
  -DALSOFT_BACKEND_OSS=OFF -DALSOFT_BACKEND_PULSEAUDIO=OFF -DALSOFT_BACKEND_PIPEWIRE=OFF -DALSOFT_BACKEND_JACK=OFF \
  -DALSOFT_BACKEND_PORTAUDIO=OFF -DALSOFT_BACKEND_SNDIO=OFF -DALSOFT_BACKEND_SOLARIS=OFF -DALSOFT_RTKIT=OFF
S=$(fetch sdl2_sound);  cm sdl2_sound "$S" -DSDLSOUND_BUILD_SHARED=OFF -DSDLSOUND_BUILD_STATIC=ON -DSDLSOUND_BUILD_TEST=OFF
S=$(fetch sdl2_ttf);    cm sdl2_ttf "$S" -DCMAKE_PROJECT_INCLUDE="$HERE/scripts/cmake/freetype-deps.cmake" -DSDL2TTF_SAMPLES=OFF -DSDL2TTF_VENDORED=OFF -DSDL2TTF_HARFBUZZ=OFF

echo ">>> sdl2_image (git wrap)"
[ -d "$D/SDL_image" ] || git clone -q "$(wrapval sdl2_image url)" "$D/SDL_image"
git -C "$D/SDL_image" checkout -q "$(wrapval sdl2_image revision)"
cm sdl2_image "$D/SDL_image" -DSDL2IMAGE_SAMPLES=OFF -DSDL2IMAGE_VENDORED=OFF -DSDL2IMAGE_DEPS_SHARED=OFF \
  -DSDL2IMAGE_BACKEND_STB=ON -DSDL2IMAGE_PNG=ON -DSDL2IMAGE_JPG=ON -DSDL2IMAGE_BMP=ON \
  -DSDL2IMAGE_TIF=OFF -DSDL2IMAGE_WEBP=OFF -DSDL2IMAGE_JXL=OFF -DSDL2IMAGE_AVIF=OFF

# FluidSynth: mkxp-z links it statically (its SHARED_FLUID define) for MIDI; same options as its meson.
# gcem is header-only (compile-time math); embedded osal = no glib, no threads.
G=$(fetch gcem)
S=$(fetch fluidsynth)
sed -i 's/ -Wl,--as-needed//' "$S/CMakeLists.txt"   # the PS4 link calls ld.lld directly
cm fluidsynth "$S" -DGCEM_INCLUDE_DIR="$G/include" -Denable-alsa=OFF -Denable-aufile=OFF -Denable-dbus=OFF \
  -Denable-ipv6=OFF -Denable-jack=OFF -Denable-ladspa=OFF -Denable-libinstpatch=OFF -Denable-libsndfile=OFF \
  -Denable-midishare=OFF -Denable-opensles=OFF -Denable-oboe=OFF -Denable-network=OFF -Denable-oss=OFF \
  -Denable-dsound=OFF -Denable-wasapi=OFF -Denable-waveout=OFF -Denable-winmidi=OFF -Denable-sdl3=OFF \
  -Denable-pulseaudio=OFF -Denable-pipewire=OFF -Denable-readline=OFF -Denable-threads=OFF -Denable-openmp=OFF \
  -Denable-unicode=OFF -Denable-native-dls=OFF -Denable-systemd=OFF -Denable-portaudio=OFF -Dosal=embedded

echo ">>> pkg-config files under the names mkxp-z looks up"
pc() { # name version requires libs
  printf 'prefix=%s\nlibdir=${prefix}/lib\nincludedir=${prefix}/include\n\nName: %s\nDescription: %s (PS4 static)\nVersion: %s\nRequires: %s\nLibs: -L${libdir} %s\nCflags: -I${includedir} -I${includedir}/SDL2\n' \
    "$P" "$1" "$1" "$2" "$3" "$4" > "$P/lib/pkgconfig/$1.pc"
}
pc sdl2_sound 2.0.4 "sdl2" "-lSDL2_sound -lm"
pc sdl2_ttf 2.0.18 "sdl2 freetype2" "-lSDL2_ttf"
pc sdl2_image 2.6.3 "sdl2" "-lSDL2_image"
pc yaml-0.1 0.2.5 "" "-lyaml"
# The PS4 link goes straight to ld.lld: no -pthread, no libstdc++/libdl; libpng's .pc says -lpng18.
sed -i 's/^Libs.private: -pthread -ldl /Libs.private: -lpthread /' "$P/lib/pkgconfig/openal.pc"
sed -i 's/-lstdc++/-lc++/' "$P/lib/pkgconfig/uchardet.pc"
ln -sf libpng.a "$P/lib/libpng18.a"
sed -i 's/^Libs.private: -l_libs-NOTFOUND */Libs.private: -lm/' "$P/lib/pkgconfig/fluidsynth.pc"
# mkxp-z needs dependency('gl') but only includes <SDL_opengl.h> and loads every GL function through
# SDL_GL_GetProcAddress; Piglet (libScePigletv2VSH) is already linked by sdl2.pc.
printf 'Name: gl\nDescription: GL placeholder for mkxp-z (PS4: Piglet via SDL)\nVersion: 2.0\nLibs:\nCflags:\n' > "$P/lib/pkgconfig/gl.pc"

echo ">>> ps4compat"
"$HERE/scripts/build-compat.sh"
sed -i '/-lps4compat/!s/^Libs: -L${libdir} -lopenal *$/Libs: -L${libdir} -lopenal -lps4compat/' "$P/lib/pkgconfig/openal.pc"

echo "mkxp-z dependencies ready in $P"
