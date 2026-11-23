#!/usr/bin/env bash
# Builds Ruby 3.1.3 for mkxp-z on PS4:
#   1. a host Ruby (same version) used as BASERUBY, in ~/ps4/tools/hostruby
#   2. the PS4 Ruby: static libruby + statically linked extensions, with mkxp-z's Ruby patches
#
# Uses the official ruby-lang.org release tarball (it ships the generated parse.c and configure, so
# no bison/host ruby is needed to bootstrap), then overlays mkxp-z's packagefiles (their patched,
# regenerated configure) exactly like mkxp-z's ruby-3.1 meson wrap does.
set -euo pipefail

HERE="$(cd "$(dirname "$0")/.." && pwd)"
SRC="${SRC:-$HOME/ps4/src}"
MKXPZ="${MKXPZ:-$SRC/mkxp-z}"
TOOLS="${TOOLS:-$HOME/ps4/tools}"
HOSTRUBY="$TOOLS/hostruby"
R="$SRC/ruby"
LOG="${LOG:-$HOME/ps4/logs/ruby}"
VER=3.1.3
SHA=5ea498a35f4cd15875200a52dde42b6eb179e1264e17d78732c3a57cd1c6ab9e
mkdir -p "$R/dl" "$LOG"

TAR="$R/dl/ruby-$VER.tar.gz"
[ -f "$TAR" ] || curl -sSfL -o "$TAR" "https://cache.ruby-lang.org/pub/ruby/3.1/ruby-$VER.tar.gz"
echo "$SHA  $TAR" | sha256sum -c --quiet -

# ---------------------------------------------------------------- 1. host Ruby
if [ ! -x "$HOSTRUBY/bin/ruby" ]; then
  echo ">>> host ruby $VER -> $HOSTRUBY"
  rm -rf "$R/host" && mkdir -p "$R/host" && tar -xzf "$TAR" -C "$R/host" --strip-components=1
  cd "$R/host"
  env -u CFLAGS -u CXXFLAGS -u CPPFLAGS -u LDFLAGS -u LIBS CC=clang CXX=clang++ \
    ./configure --prefix="$HOSTRUBY" --disable-install-doc --disable-shared > "$LOG/host-cfg.log" 2>&1
  make -j"$(nproc)" > "$LOG/host-build.log" 2>&1 || { echo "host ruby build failed ($LOG/host-build.log)"; exit 1; }
  make install > "$LOG/host-install.log" 2>&1
fi
"$HOSTRUBY/bin/ruby" -v

echo "host ruby ready"

# ---------------------------------------------------------------- 2. PS4 Ruby
export OPENORBIS="${OPENORBIS:-/opt/pacbrew/ps4/openorbis}"
source "$OPENORBIS/ps4vars.sh"
P="$OPENORBIS/usr"
PKGF="$MKXPZ/subprojects/packagefiles"
RS="$R/ps4-src"; RB="$R/ps4-build"; RD="$R/ps4-dist"

if [ ! -f "$RS/.mkxpz-patched" ]; then
  echo ">>> PS4 ruby sources: release tarball + mkxp-z overlay + patches"
  rm -rf "$RS" && mkdir -p "$RS" && tar -xzf "$TAR" -C "$RS" --strip-components=1
  rm -rf "$RS/.bundle"   # release tarball ships unpacked bundled gems (debug, rbs); mkxp-z's git source has none
  cp -r "$PKGF/ruby-3.1/." "$RS/"                     # patch_directory overlay (incl. regenerated configure)
  for p in $(sed -n '/^diff_files/,/end-of-diff-files/p' "$MKXPZ/subprojects/ruby-3.1.wrap" \
             | grep -oE '[a-z0-9.-]+\.patch' | grep -v end-of-diff-files); do
    patch -d "$RS" -p1 -s -N < "$PKGF/$p" > "$LOG/patch-$p.log" 2>&1 || { echo "patch failed: $p"; cat "$LOG/patch-$p.log"; exit 1; }
  done
  for p in "$HERE"/patches/ruby-3.1-ps4-*.patch; do
    [ -e "$p" ] || continue
    patch -d "$RS" -p1 -s -N < "$p" > "$LOG/patch-$(basename "$p").log" 2>&1 || { echo "patch failed: $p"; exit 1; }
  done
  touch "$RS/.mkxpz-patched"
fi

if [ ! -f "$RB/config.status" ] || [ -n "${RECONFIGURE:-}" ]; then
  echo ">>> PS4 ruby configure"
  rm -rf "$RB" && mkdir -p "$RB" && cd "$RB"
  PS4_RUBY_CACHE=(
    rb_cv_enable_pthread_default=yes   # configure's FreeBSD branch reads <osreldate.h>, which PS4 lacks
    # Linux-only syscalls musl's libc.a provides but the PS4 (FreeBSD 9 based) kernel doesn't:
    ac_cv_func_memfd_create=no ac_cv_func_eventfd=no ac_cv_header_sys_eventfd_h=no
    ac_cv_func_getrandom=no ac_cv_header_sys_random_h=no ac_cv_func_copy_file_range=no
    ac_cv_func_pipe2=no ac_cv_func_dup3=no ac_cv_func_accept4=no ac_cv_func_ppoll=no
    ac_cv_header_sys_prctl_h=no ac_cv_func_posix_fadvise=no
    # musl's fstatat is an ENOSYS stub on PS4; with it Dir.glob uses openat+fdopendir+fstatat(dirfd).
    # Without it (USE_OPENDIR_AT 0) glob uses opendir/stat/lstat on full paths.
    ac_cv_func_fstatat=no
    # musl's <ucontext.h> is the Linux register layout; the PS4 kernel hands signal handlers the
    # FreeBSD one. Without it Ruby detects stack overflow from the fault address only.
    ac_cv_header_ucontext_h=no ac_cv_header_sys_ucontext_h=no ac_cv_func_getcontext=no ac_cv_func_setcontext=no
    # USE_ELF only enables addr2line.c (crash backtrace symbolizer; needs sysctl.h on FreeBSD).
    # We symbolize crashes on the PC from klog instead (llvm-symbolizer, see docs/NOTES.md).
    rb_cv_binary_elf=no
    # musl's malloc_usable_size reads musl's own chunk header, but PS4 musl's malloc is Sony's
    # sceLibcMspace: it returns junk, Ruby's malloc_increase explodes -> a GC on nearly every
    # allocation (~500x slower script loading). Without it Ruby counts requested sizes.
    ac_cv_func_malloc_usable_size=no ac_cv_func_malloc_size=no
  )
  # Cache overrides: the first block is mkxp-z's (ruby-3.1 meson.build); the second is PS4-specific,
  # for things musl's libc.a defines but the PS4 kernel does not provide (see docs/NOTES.md).
  env CONFIG_SITE=" " \
  ac_cv_func___builtin_setjmp=no ac_cv_func_crypt=no ac_cv_func_crypt_r=no ac_cv_header_crypt_h=no \
  ac_cv_lib_crypt_crypt=no ac_cv_lib_z_uncompress=yes rb_cv_broken_crypt=no rb_cv_gcc_atomic_builtins=yes \
  rb_cv_gcc_sync_builtins=no rb_cv_prog_gnu_ld=no rb_cv_symbol_prefix=NONE MKXP_LIBGCC= MKXP_DISABLE_LTO_FOR_LINK_TESTS=no \
  "${PS4_RUBY_CACHE[@]}" \
  "$RS/configure" --host=x86_64-pc-freebsd12 --srcdir="$RS" --prefix="$RD" \
    --with-baseruby="$HOSTRUBY/bin/ruby" --with-soname=ruby --disable-shared --disable-install-doc \
    --with-out-ext=openssl,readline,dbm,gdbm,pty,syslog,io/console,socket --with-static-linked-ext --disable-rubygems \
    --without-gmp --disable-jit-support --enable-mkmf-verbose \
    --enable-pthread \
    CC="$CC" CXX="$CXX" AR="$AR" RANLIB="$RANLIB" AS=false LD=false NM="$NM" OBJCOPY=false OBJDUMP=false STRIP=false \
    CFLAGS="$CFLAGS -fno-omit-frame-pointer" CXXFLAGS="$CXXFLAGS" \
    LDFLAGS="$LDFLAGS $OPENORBIS/lib/crt1.o $OPENORBIS/lib/crti.o $OPENORBIS/lib/crtn.o" \
    > "$LOG/ps4-cfg.log" 2>&1 || { echo "configure failed ($LOG/ps4-cfg.log)"; tail -20 "$LOG/ps4-cfg.log"; exit 1; }
fi
[ -n "${CONFIGURE_ONLY:-}" ] && { echo "configured: $RB"; exit 0; }

echo ">>> PS4 ruby build (libruby-static + static extensions)"
cd "$RB"
make -j"$(nproc)" > "$LOG/ps4-build.log" 2>&1 || { echo "build failed ($LOG/ps4-build.log)"; grep -E "error" "$LOG/ps4-build.log" | head -20; exit 1; }
make install-nodoc > "$LOG/ps4-install.log" 2>&1 || { echo "install failed ($LOG/ps4-install.log)"; tail -20 "$LOG/ps4-install.log"; exit 1; }

echo ">>> static extension archives + ruby-3.1.pc"
# With --with-static-linked-ext the extensions stay in the build tree (ext/**/*.a + ext/extinit.a);
# collect them next to libruby-static.a and describe the whole set in a pkg-config file.
EXTDIR="$RD/lib/ruby-static-ext"
rm -rf "$EXTDIR" && mkdir -p "$EXTDIR"
( cd "$RB/ext" && find . -name '*.a' ! -name extinit.a | sort ) | while read -r a; do
  cp "$RB/ext/$a" "$EXTDIR/$(echo "${a#./}" | tr / _)"
done
cp "$RB/ext/extinit.a" "$RD/lib/libruby-extinit.a"
# Encodings + transcoders: libruby-static.a only has dmyenc.o's dummy Init_enc, so without these only
# UTF-8/ASCII/binary exist (run 6: "unknown encoding name - Windows-1252", no Shift_JIS converter).
# They must come before libruby-static.a so encinit.a's Init_enc wins (same order as mkxp-z's meson).
for a in encinit libenc libtrans; do cp "$RB/enc/$a.a" "$RD/lib/libruby-$a.a"; done
EXTLIBS=$(cd "$EXTDIR" && ls *.a | sed 's#^#${libdir}/ruby-static-ext/#' | tr '\n' ' ')
ARCHHDR=$(cd "$RD/include/ruby-3.1.0" && ls -d x86_64-* | head -1)
mkdir -p "$P/lib/pkgconfig"
cat > "$P/lib/pkgconfig/ruby-3.1.pc" <<EOPC
prefix=$RD
libdir=\${prefix}/lib
includedir=\${prefix}/include/ruby-3.1.0
Name: Ruby
Description: Ruby 3.1.3 for PS4 (static, statically linked extensions)
Version: 3.1.3
Requires: zlib libffi yaml-0.1
Libs: \${libdir}/libruby-extinit.a $EXTLIBS \${libdir}/libruby-encinit.a \${libdir}/libruby-libenc.a \${libdir}/libruby-libtrans.a \${libdir}/libruby-static.a -lm
Cflags: -I\${includedir} -I\${includedir}/$ARCHHDR
EOPC
echo "    $(ls "$EXTDIR" | wc -l) extension archives; pkg-config: ruby-3.1"
echo "PS4 ruby ready in $RD"
