# mkxp-z PS4 port — running log of fixes and workarounds

## Phase 1 log (toolchain reproduction) — 2026-11-23

Environment: WSL Ubuntu 24.04, clang 18.1.3, .NET SDK 8.0.134 (Ubuntu repo). Sources in ~/ps4/src
(SRC=~/ps4/src passed to the easyrpg-ps4 scripts), toolchain in /opt/pacbrew/ps4/openorbis.

- easyrpg-ps4 @ 1b867d0: build-toolchain.sh, build-deps.sh, build-easyrpg.sh all ran unmodified, EXIT 0.
- pthread type fix verified in installed headers (static_assert: mutexattr/condattr/barrierattr/spinlock 8, once 16).
- PkgTool.Core: LibOrbisPkg tag v0.2 (72370ca). netcoreapp3.0 -> net8.0 in PkgTool.Core.csproj and
  LibOrbisPkg.Core.csproj (passing -p:TargetFramework on the CLI breaks restore: NETSDK1005).
  Needs DOTNET_SYSTEM_GLOBALIZATION_INVARIANT=1. Wrapper: ~/ps4/tools/pack-pkg.sh.
  Output verified: pkg_validate all OK, extracted eboot.bin byte-identical, SFO entries correct.
- Smoke test (tools/toolchain_test.cpp) had no build recipe: ~/ps4/smoketest/CMakeLists.txt using
  PacBrew add_self(), links SDL2::SDL2-static + SceSystemService. Title ID TCTS00001.
  Package layout copied from the OpenOrbis piglet sample (sce_module/libc.prx, libSceFios2.prx,
  sce_sys/about/right.sprx), same as EasyRPG's package.
- sudo gotcha: a leading "!" typed in a normal shell negates the first command, so the && chain stops.

## Phase 2 research — 2026-11-23

### mkxp-z version
- Pin: master @ ae7e0c1d (2026-11-01). v2.4.2 is from 2023-05 (1102 commits behind).
- License GPLv2+. Build: meson >= 1.4 (Ubuntu 24.04 apt has 1.3.2). Upstream CI builds FreeBSD.
- Ruby: subproject ruby-3.1 (3.1.3 + ~28 patches incl. bsd), --disable-shared --with-static-linked-ext,
  host miniruby via build-miniruby.py. Ext list: bigdecimal, date, digest, etc, fcntl, fiddle, io/*,
  json, monitor, nkf, pathname, psych(libyaml), ripper, socket, stringio, strscan, zlib ...
- GL: GL 2.0 / GLES 2.0 minimum (FBO required, VAO optional, #define GLSLES path). ~30 GLSL shaders
  compiled at runtime (shader/*.frag|vert).
- Deps: SDL2, SDL2_image, SDL2_ttf, SDL2_sound, OpenAL Soft, PhysFS, pixman, freetype, ogg, vorbis,
  zlib, fmt, uchardet, iconv (musl has it), libyaml, libffi; optional: theora/theoraplay (movies),
  fluidsynth (MIDI, XP RTP), openssl (HTTP), steamshim, ANGLE, Mesa.

### PS4 graphics: the shader compiler problem
- Retail Piglet (libScePigletv2VSH) has NO runtime GLSL compiler. PacBrew SDL's GLES2 renderer uses
  precompiled shader binaries (src/video/ps4/shaders/*.c, magic 71 bc 91 e8, GLSL source embedded),
  so EasyRPG working proves nothing about runtime compilation.
- Runtime compile: PacBrew SDL supports SDL_HINT_PS4_PIGLET_MODULES_PATH -> loads
  libScePigletv2VSH.sprx + libSceShaccVSH.sprx from DEVKIT firmware
  and patches Piglet in memory (offsets for that exact module). Used by RetroArch PS4, LÖVE PS4
  (/data/love/modules/), Mari0 PS4. Files are Sony's, not redistributable; users supply them.
- Piglet exports glGetProgramBinary/glProgramBinary/glShaderBinary/glBlitFramebuffer/glGenVertexArrays
  -> a program-binary cache is possible (compile once, reuse; or ship binaries made on a console).
- Other ports ship precompiled shaders (ioQuake3-PS4, 2ship2harkinian-ps4).

### Console precedents
- LISA-Vita (Pinol0, GPL-2.0, mkxp-z 826929e): static Ruby 3.1.6, no dlopen/fork, Fibers on pthreads
  (Vita lacks asm coroutines; PS4 x86_64 SysV can use Ruby's amd64 coroutine), vitaGL shader cache.
- No HardRPG/Switch mkxp-z source found.

### libc/libkernel checks
- musl libc.a: iconv_open, posix_memalign. libkernel: pthread_attr_get_np, sigaction, sigaltstack,
  mmap/mprotect, socketpair, clock_gettime, nanosleep, dlopen (Sony's).

## Phase 3: extra dependencies (scripts/build-deps.sh) — 2026-11-23

Versions/tarballs are mkxp-z's own wraps (sha256-checked): libffi 3.5.2, libyaml 0.2.5, uchardet 0.0.8,
PhysFS 3.2.0, libtheora 1.2.0, OpenAL Soft 1.24.3 (SDL2 backend only), SDL2_sound 2.0.4, SDL2_ttf 2.0.18,
SDL2_image 2.6.3 (stb backend for PNG/JPG). PacBrew SDL 2.0.18 kept: every SDL function mkxp-z calls exists
in it (the rest are macros or mkxp-z's own helpers). meson 1.6.1 runs from a git checkout
(~/ps4/tools/meson): python3-venv isn't installed and would need sudo.

Fixes and workarounds:
- **libffi**: configure finds memfd_create (musl's libc.a has it) but the PS4 kernel has no such
  syscall, and the header hides it -> `ac_cv_func_memfd_create=no`. General rule: autoconf link tests
  pass for anything musl defines, even when the PS4 kernel lacks the syscall.
- **uchardet**: the C test program can't link the C++ library here; `add_subdirectory(test)` removed.
- **PhysFS** (`patches/physfs-ps4.patch`): `__FreeBSD__` is defined, but there is no sys/ucred.h
  (CD-ROM detection: `-DPHYSFS_NO_CDROM_SUPPORT=1`) and no sys/sysctl.h (KERN_PROC_PATHNAME base dir:
  skipped on __PS4__, PhysFS falls back to argv[0]). TODO hardware: check PHYSFS_getBaseDir().
- **libtheora**: only the library + headers are built; the helper program vp3huff can't link.
- **SDL2_ttf**: freetype's installed CMake config links ZLIB::ZLIB/BZip2::BZip2/PNG::PNG without
  importing them; `scripts/cmake/freetype-deps.cmake` (CMAKE_PROJECT_INCLUDE) imports them first.
  CMAKE_PROJECT_INCLUDE_BEFORE is too early (no compiler/search paths yet); the toolchain file forces
  CMAKE_FIND_PACKAGE_PREFER_CONFIG back on, so turning it off doesn't work.
- **pkg-config**: mkxp-z looks up lowercase names (sdl2_sound, sdl2_ttf, sdl2_image, yaml-0.1) -> .pc
  files written by the script. The link goes straight to ld.lld, so: openal.pc `-pthread -ldl` ->
  `-lpthread`; uchardet.pc `-lstdc++` -> `-lc++`; easyrpg-ps4's libpng.pc says `-lpng18` but only
  libpng.a exists -> symlink libpng18.a.
- **C11 tss_* (CRITICAL, same class as the pthread-size bug)**: OpenAL Soft uses tss_create/get/set.
  musl's tss_set writes into musl's own struct pthread via __pthread_self(), but on PS4 the thread
  pointer belongs to libkernel -> memory corruption; tss_get is missing. `compat/c11_tss.c` maps all four
  to libkernel pthread_*specific (libps4compat.a, added to openal.pc). musl's thrd_*/mtx_*/cnd_* are
  built on musl internals too: do not use them on PS4.
- **__cxa_thread_atexit_impl**: libc++abi references it weakly (glibc hook) for thread_local
  destructors; the weak undefined symbol lands in the dynamic symbol table and create-fself fails
  ("missing library for symbol"). lld 18 has no -z nodynamic-undefined-weak. Sony's libc.sprx exports
  one, but we use musl, not Sony's libc. `compat/cxa_thread_atexit.c` implements it (per-thread
  destructor list on a pthread key). Weak refs never pull archive members: the final link needs
  `-u __cxa_thread_atexit_impl`. Main-thread thread_local destructors don't run at exit (unneeded).
- **Stub SONAMEs** (`scripts/fix-stub-sonames.sh`): easyrpg-ps4's system-library stubs have no SONAME,
  so a stub passed by full path (CMake pkg-config imported targets, meson) puts the absolute host path in
  DT_NEEDED. The 468 orbis-lib-gen stubs are rebuilt with -soname (libSceLibcInternal.so is PacBrew's
  prebuilt one; always linked by -l name). Verified: smoke-test eboot.bin is byte-identical afterwards.
  Worth upstreaming into easyrpg-ps4's build-toolchain.sh.
- **struct stat**: fstat/lstat now bind to libkernel. Checked: musl's arch/ps4 header has the FreeBSD
  amd64 layout (sizeof 120, st_size at 72, 16-bit mode_t), so that is safe.
- Link test (`tools/linktest/`): calls into every new library; links and passes create-fself.
  Sony-bound libc imports vs. smoke test: + fstat, lstat, socket.

## Piglet runtime shader compiler modules (user-supplied, never in this repo)

Checked 2026-11-23 (files from the user, devkit; both start with the signed-SELF magic 4f 15 3d 1d):


Console location: /data/mkxp-z/modules/ (upload with GoldHEN FTP). For comparison, retail 11.02 has
/system/common/lib/libScePigletv2VSH.sprx = 354,717 bytes (no runtime compiler) and no libSceShaccVSH.
A read-only FTP search of /data, /user/app, /user/data, /mnt/usb0-1 found no other .sprx files.
Uploaded to /data/mkxp-z/modules/ (sizes on the console match). Note: GoldHEN's FTP server decrypts
SELF/SPRX files on download (the copy starts with 7f 45 4c 46 and is larger), so a download can't be
used to check the upload; compare the sizes in the FTP listing instead. Downloaded copies were deleted.
