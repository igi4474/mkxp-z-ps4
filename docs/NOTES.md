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

## Phase 4: embedded Ruby (scripts/build-ruby.sh) — 2026-11-23

- Host Ruby 3.1.3 (BASERUBY) built from the ruby-lang.org release tarball into ~/ps4/tools/hostruby
  (sha256 5ea498a3..., from the ruby-lang.org release announcement). No bison/ruby on the host and no sudo:
  the release tarball ships parse.c and configure.
- PS4 Ruby: same tarball + mkxp-z's ruby-3.1 overlay (their regenerated configure) + all 28 mkxp-z
  patches in wrap order (none touch parse.y, all apply cleanly). `.bundle/` removed: the release tarball
  ships unpacked bundled gems (debug, rbs with C extensions); mkxp-z's git-based source has none.
  --host=x86_64-pc-freebsd12 (matches libkernel's FreeBSD ABI) -> coroutine/amd64 (Fibers in asm),
  thread_pthread, pthread_attr_get_np for stack bounds, RUBY_PLATFORM x86_64-freebsd12.
- configure "something wrong with LDFLAGS": Ruby treats any linker stderr as failure; ps4vars.sh's
  LDFLAGS has crt1.o commented out -> lld warns "cannot find entry symbol _start". Fixed by adding
  crt1.o crti.o crtn.o (what the CMake toolchain links) to LDFLAGS for configure's link tests.
- "thread model is missing": configure's FreeBSD branch decides pthread support from <osreldate.h>,
  which PS4 doesn't have, and it overrides --enable-pthread -> rb_cv_enable_pthread_default=yes.
  libpthread.a is musl's empty placeholder, so pthread_* resolve to libkernel.
- Linux-only features musl's libc.a has but the PS4 kernel doesn't, forced off: memfd_create, eventfd,
  getrandom, copy_file_range, pipe2, dup3, accept4, ppoll, prctl, posix_fadvise. (The PS4 musl uses
  FreeBSD syscall numbers and has no entries for these, so they'd return ENOSYS; Ruby has fallbacks
  for most, but nothing should depend on that.)
- musl's <ucontext.h> describes the Linux register layout, the PS4 kernel delivers FreeBSD's ->
  ucontext disabled; stack overflow is detected from the fault address only.
- rb_cv_binary_elf=no: USE_ELF only enables addr2line.c (crash symbolizer; FreeBSD path needs
  sys/sysctl.h). Crashes are symbolized on the PC from klog.
- Toolchain header fixes (scripts/fix-toolchain-headers.sh, ABI-neutral): signal.h's sa_sigaction
  macro named a non-existent union member; added <pthread_np.h> declaring FreeBSD _np functions
  that libkernel exports (pthread_getthreadid_np etc.).
- Extensions left out: io/console (termios winsize), socket (getipnodebyname, tcp_info), plus
  openssl/readline/dbm/gdbm/pty/syslog. io/wait doesn't configure. Built: bigdecimal, cgi/escape,
  continuation, coverage, date, digest/*, etc, fcntl, fiddle, io/nonblock, json, monitor, nkf,
  objspace, pathname, psych, racc/cparse, rbconfig/sizeof, ripper, stringio, strscan, zlib.

### ANSWERED (run 2, see below): clock IDs
musl's <time.h> defines CLOCK_MONOTONIC = 1 (Linux value). On PS4 musl doesn't implement
clock_gettime (src/time/clock_gettime.c is #ifndef PS4), so calls go to libkernel, whose IDs are
FreeBSD's: 1 = CLOCK_VIRTUAL, 4 = CLOCK_MONOTONIC. Same for pthread_condattr_setclock (libkernel).
If confirmed, Ruby's timers/condvar timeouts and libc++ std::chrono::steady_clock (OpenAL Soft) use the
wrong clock. SDL (gettimeofday) and EasyRPG (sceKernelGetProcessTime) don't use clock_gettime, so
nothing proven on hardware covers this. tools/rubytest checks it.

## 2026-11-23 session 2: rubytest run 1 crashed after "1/3"
SIGSEGV in ruby_xmalloc (read 0x450 off NULL ruby_current_vm_ptr) <- BSD_vfprintf/cvt <- ruby_vsnprintf
<- klog(). Cause: <ruby.h> (subst.h) #defines vsnprintf -> ruby_vsnprintf; its %f path allocates via
ruby_xmalloc and needs the VM, and the clock tests log floats before ruby_init(). Test bug, not a port bug.
Fix: #define RUBY_DONT_SUBST before <ruby.h> in rubytest.cpp. Lesson for mkxp-z: never call printf-family
with %f before ruby_init() in a TU that includes ruby.h without RUBY_DONT_SUBST.
Symbolizing PS4 crash addresses: eboot is ET_DYN at base 0, loaded at 0x400000 -> subtract 0x400000
and run llvm-symbolizer --obj=build/<elf> on the unstripped ELF.
Result of run 1: compile-time CLOCK_REALTIME=0 CLOCK_MONOTONIC=1 (musl values, as expected).

## 2026-11-23 session 2: rubytest run 2 -> clock IDs CONFIRMED WRONG
Hung (black screen after "1/3") in the condvar test with pthread_condattr_setclock(1): FreeBSD clock 1 is
CLOCK_VIRTUAL (user CPU time), which doesn't advance while the thread waits. Measured via libkernel:
id 0 = epoch time, 1 = 0.001 s (CPU), 2 = 1.29 s (CLOCK_PROF), 4 = 57179 s (uptime = real MONOTONIC),
5 = UPTIME. std::chrono::steady_clock count = 1003000 ns and did not advance across a 200 ms sleep.
(Run 2's "delta" column was a test bug: sceKernelClockGettime overwrote the first sample.)

Fix (now): compat/clock_ids.c + ld --wrap flags in ps4compat.pc (scripts/build-compat.sh):
clock_gettime, clock_getres, clock_settime, pthread_condattr_setclock (Linux -> FreeBSD IDs),
pthread_condattr_getclock (maps back), clock_nanosleep and timer_create (replaced, see below).
Coverage audit: every static archive (libc.a, libc++.a, all usr/lib deps, Ruby + exts) references only
the plain names (musl's clock_gettime is compiled out on PS4, so no __clock_gettime alias exists);
*clockwait / clocklock variants exist in neither musl nor libkernel; the timed waits follow the condattr
clock. Verified in the linked rubytest ELF: all callers (libc++ steady/system_clock, musl clock/time/
__randname, Ruby hrtime/GC/Process.clock_gettime/timer thread/Init_native_thread) go through __wrap_*.
Not covered (unused): clock_getcpuclockid (musl encodes Linux-style CPU clock IDs; FreeBSD differs).
Gotcha: CMake caches pkg_check_modules results; after changing a .pc file, delete the build dir.

Two more musl PS4 bugs found while auditing (fixed in the wrappers):
- timer_create: builds a Linux-layout ksigevent (value, signo, notify) with Linux SIGEV_* values
  (SIGNAL=0, NONE=1) for libkernel's FreeBSD ktimer_create (notify, signo, value; NONE=0, SIGNAL=1).
  Ruby's UBF timer (timer_create(CLOCK_MONOTONIC, SIGEV_SIGNAL, SIGVTALRM)) hit this.
- __clock_nanosleep ignores clk and TIMER_ABSTIME (always a relative nanosleep): an absolute
  MONOTONIC deadline would sleep for the whole uptime. musl's own nanosleep/thrd_sleep use
  REALTIME + relative, which is fine (and they call __clock_nanosleep, which --wrap doesn't catch).

PROPER FIX (for upstream PacBrew musl; not done because it means rebuilding the toolchain, i.e. musl and
libc++, then Ruby and all deps): set the CLOCK_* values in musl's PS4 <time.h> to FreeBSD's numbers
(REALTIME 0, VIRTUAL 1, PROF 2, MONOTONIC 4, UPTIME 5, REALTIME_PRECISE 9, REALTIME_FAST 10,
MONOTONIC_PRECISE 11, MONOTONIC_FAST 12, THREAD_CPUTIME_ID 14, PROCESS_CPUTIME_ID 15; MONOTONIC_RAW -> 4,
BOOTTIME -> 5, *_COARSE -> the _FAST ones). That fixes every caller including libkernel-direct ones,
but timer_create (FreeBSD sigevent + SIGEV_* values) and __clock_nanosleep (honour clk/TIMER_ABSTIME)
still need source patches in musl. Check that PS4's kernel supports 14/15 first (run 3 logs id 14).

## 2026-11-23 session 2: rubytest run 3 -> clocks ALL OK on hardware; ruby_init fails
All 17 clock checks PASS with compat/clock_ids.c: REALTIME/MONOTONIC(_RAW/_COARSE)/BOOTTIME advance 0.200 s
over a 200 ms sleep, CPU clocks don't; steady_clock 0.201 s; condvars on clocks -1/0/1 time out after
0.200 s and getclock maps back; clock_nanosleep relative + TIMER_ABSTIME 0.201 s; timer_create(MONOTONIC,
SIGEV_SIGNAL, SIGVTALRM) delivers 10 ticks / 0.5 s. libkernel supports FreeBSD id 14 (THREAD_CPUTIME_ID).
(The watchdog's "HUNG" notification was a false alarm: SIGVTALRM cut its sleeps short; now blocked there.)
Then SIGSYS in the Ruby thread: ruby_init() -> ruby_setup() returned nonzero -> exit(1) -> _exit, and
libkernel kills apps that call the exit syscall with SIGSYS. Lessons: (1) an exception is raised during
rb_call_inits/ruby_prog_init, not printed (ruby_debug off, stderr goes nowhere); (2) mkxp-z must never
reach exit()/_exit: route Ruby's exit paths to sceSystemServiceLoadExec("EXIT"). Run 4 calls ruby_setup()
itself, logs errinfo (class/message/backtrace) and pipes stderr into klog. Run 4 starts after klog line 2747.

## Run 4 + musl constants vs libkernel audit — 2026-11-23 (session 3)

Run 4 (klog lines 2748-3506 of ~/ps4/logs/klog-rubytest.txt): clocks ALL OK, then
`ruby_setup FAILED, tag state=6 / TypeError: wrong argument type false (expected Class)`.
Cause: Init_Cont -> fiber_pool_initialize -> rb_raise(rb_eFiberError, ...) before Init_Cont defines
FiberError (still 0 = Qfalse), so rb_exc_new's Check_Type(T_CLASS) raised the TypeError instead.
The real failure: Ruby's page size `sysconf(_SC_PAGESIZE)`. musl's header says 30 (Linux numbering),
libkernel's sysconf is FreeBSD's, where 30 = _SC_MEMLOCK -> garbage page size -> stacks/guard pages fail.
`patches/ruby-3.1-ps4-fibererror.patch` defines FiberError first so such errors show their message.

That made me audit every constant family whose functions bind to libkernel (imports of the linked
rubytest ELF vs. `-E -dM` of the real compile flags; note `include/sys/mman.h` alone says MAP_ANON 0x20,
but `bits/mman.h` redefines it to 0x1000 — check the effective value, not one header).

| family | header values | effect | status |
|---|---|---|---|
| O_*, MAP_*, PROT_*, MADV_*, MS_*, errno, PTHREAD_MUTEX_*, PTHREAD_CANCEL_*, DT_*, SEEK_*, WNOHANG, F_GETFD..F_SETLKW numbers | FreeBSD | ok | — |
| struct sigaction / sigset_t (16 B) / siginfo_t (si_addr @24) / struct stat | FreeBSD layout | ok | — |
| _SC_* | Linux | sysconf garbage (page size!) | wrapped (abi_misc.c) |
| signal numbers (BUS USR1 USR2 CHLD CONT STOP TSTP URG IO SYS) | Linux | wrong signals | wrapped (abi_signals.c) |
| SA_* | Linux | SA_SIGINFO(4) = BSD SA_RESETHAND: every Ruby handler reset after 1st signal | wrapped |
| SIG_BLOCK/UNBLOCK/SETMASK 0/1/2 | Linux (BSD 1/2/3) | SIG_BLOCK -> EINVAL (= run 3/4 watchdog false "HUNG"), SETMASK acts as UNBLOCK | wrapped |
| stack_t field order, SS_DISABLE 2 | Linux (BSD: ss_size before ss_flags, SS_DISABLE 4) | sigaltstack garbage | wrapped |
| RLIMIT_* (NPROC NOFILE MEMLOCK AS), RLIM_INFINITY ~0 | Linux | wrong limits | wrapped |
| F_DUPFD_CLOEXEC 1030 | Linux (BSD 17) | EINVAL (Ruby falls back) | wrapped |
| SIGEV_* | Linux | — | already wrapped (timer_create), now also translates sigev_signo |
| F_RDLCK/F_WRLCK + struct flock, F_GETOWN/F_SETOWN | Linux | record locks broken | NOT wrapped (unused; File#flock uses flock(2)) |
| POLLWRNORM 0x100, POLLWRBAND 0x200, POLLRDHUP | Linux | extra bits requested; POLLIN/OUT/ERR/HUP fine | NOT wrapped |
| MSG_*, SOCK_NONBLOCK/CLOEXEC, AT_SYMLINK_NOFOLLOW/AT_REMOVEDIR | Linux | sockets/*at flags | NOT wrapped (socket ext not built; only openat imported) |
| SIGSTKSZ 8192 | Linux (BSD 34816) | only a size hint | — |

Wrappers (ld --wrap, list in scripts/build-compat.sh, ps4compat.pc Version 3): sigaction (flags,
numbers, trampoline so handlers get musl numbers in the argument and si_signo, oldact reports the
program's handler), signal, kill, raise, pthread_kill, sigaddset/sigdelset/sigismember,
sigprocmask/pthread_sigmask, sigaltstack, sysconf (_SC_PAGESIZE -> getpagesize()), getrlimit/setrlimit,
fcntl. Verified in the linked ELF: all callers (Ruby, libc.a, libc++) call __wrap_*; Init_Cont calls
__wrap_sysconf and defines FiberError before fiber_pool_expand. sigpending's result is a FreeBSD set:
query it with (wrapped) sigismember. Not translated: sigwait/sigtimedwait return values, sigqueue.
CMake caches pkg-config results: after changing ps4compat.pc, delete the build dir (rubytest needed it).
PROPER FIX (upstream PacBrew musl): FreeBSD values in arch/ps4 bits/signal.h, unistd.h _SC_*,
sys/resource.h, fcntl.h, poll.h, sys/socket.h — then drop these wrappers (they'd double-translate).

rubytest run 5 adds "ABI" stages: sysconf values (+ the unwrapped sysconf(30) Ruby used to get),
the fiber-pool mmap/mprotect pattern, SIGUSR1 SA_SIGINFO delivery + handler kept, SIGUSR2
block/pending/unblock, signal() return, sigaltstack round trip, getrlimit, F_DUPFD_CLOEXEC.
sleep_ms() now resumes after EINTR.

### Run 5 result (klog lines 3507-4123)
- ABI probes: all PASS except F_DUPFD_CLOEXEC. Measured: page size 16384 (getpagesize, sysconf(47)),
  8 CPUs, CLK_TCK 128, OPEN_MAX/RLIMIT_NOFILE 13952, RLIMIT_STACK 2 MB, PHYS_PAGES 157844; the unwrapped
  sysconf(30) Ruby used to get returns -1. Fiber-pool pattern (32 x 672 KB + PROT_NONE guards) works.
  The FreeBSD sysconf numbers in abi_misc.c are confirmed for PAGESIZE/NPROCESSORS/CLK_TCK/OPEN_MAX.
- F_DUPFD_CLOEXEC (17) -> EOPNOTSUPP: the PS4 kernel predates it; now emulated (F_DUPFD + F_SETFD).
- **ruby_setup done.** The script then failed: `undefined method 'pack'` / `'class'`. Ruby 3.1 defines
  those in builtin .rb features (pack.rb, kernel.rb, ...) that ruby_options loads; rubytest now does
  ruby_options({"rubytest", "-e "}) + ruby_exec_node + UTF-8 default encodings, exactly as mkxp-z.
- Exit crash (also in run 4): `sceSystemServiceLoadExec` unresolved (PRX_NOT_RESOLVED_FUNCTION,
  "Call to unpatched function", NID 0x26806A490B75CB20). libSceSystemService is NEEDED but not loaded
  automatically; it needs sceSysmoduleLoadModuleInternal(ORBIS_SYSMODULE_INTERNAL_SYSTEM_SERVICE)
  (SDL2's PS4 video init does that for mkxp-z). rubytest loads it at startup now.
- Symbolizing klog addresses: use build/rubytest.oelf with address - 0x400000 (eboot load base);
  readelf shows garbage DT_NEEDED strings for .oelf files (also the working smoke test): ignore that.

### Run 6 result (klog lines 4124-4734)
- Clock + ABI tests: 0 failed (F_DUPFD_CLOEXEC emulation works). ruby_setup + ruby_options OK,
  default_external UTF-8. Ruby script 20/23 PASS: bignum, floats, rational, exceptions, Struct,
  pack, regexp, Marshal, Zlib, StringIO, Fiber (x1000), Thread, Mutex/Queue, ObjectSpace, GC stress
  (300k strings), deep recursion, SystemStackError, sleep/Thread#join timeouts. Clean exit (LoadExec).
- FAILs, all encodings: (1) "string utf-8" / "ASCII-8BIT to Shift_JIS": rb_eval_string source is
  ASCII-8BIT, so literals were binary -> test script now starts with "# encoding: utf-8". (2)
  "unknown encoding name - Windows-1252": libruby-static.a only has dmyenc.o's dummy Init_enc; the
  real encinit.a + libenc.a + libtrans.a weren't in ruby-3.1.pc. Now copied to ps4-dist/lib as
  libruby-{encinit,libenc,libtrans}.a and listed before libruby-static.a (mkxp-z's meson order).
  eboot 5.5 -> 8.4 MB. Added checks: Encoding.name_list > 50, SJIS bytes -> UTF-8.
- Watchdog false "HUNG" during the Ruby part (no stages there): watchdog now stops after the C tests.

### Run 7 result (klog lines 4797-5371): PHASE 4 PASSED
All clock + ABI tests and all 25 Ruby checks PASS (incl. Shift_JIS, Windows-1252, SJIS->UTF-8, >50
encodings), no stderr output from Ruby (no warnings), no kernel complaints, clean exit. ShellCore memory
report during the run: eboot.bin FMEM 23.3 MB of a 2655.5 MB budget. Ruby `sleep 0.2` = 0.211 s wall.

## Phase 5: building mkxp-z (scripts/build-mkxp.sh) — 2026-11-23 (session 4)

- **FluidSynth 2.5.0** added to build-deps.sh (+ gcem 1.18.0 headers): mkxp-z's `SHARED_FLUID` define
  means "linked statically" (no dlopen). Options = mkxp-z's meson (osal embedded, no threads, no
  drivers). Its CMake adds `-Wl,--as-needed` to exe links, which ld.lld (called directly) rejects: removed.
  Its .pc had `Libs.private: -l_libs-NOTFOUND` -> `-lm`.
- **gl.pc** placeholder: mkxp-z only includes <SDL_opengl.h> and gets every GL function through
  SDL_GL_GetProcAddress; Piglet comes with sdl2.pc.
- **scripts/ps4-cc / ps4-c++** (meson's c/cpp): compiles with OpenOrbis clang unchanged; links by calling
  ld.lld directly with the same line as PacBrew's ps4.cmake (crt1/crti/crtn, -lkernel -lc
  -lclang_rt.builtins -lSceLibcInternal -lc++, link.x, all in one --start-group). clang's FreeBSD driver
  would add FreeBSD crt files and a dynamic linker. Compile-and-link commands (meson's link checks) are
  split: sources compiled to temp objects first. `-Wl,--version` -> meson detects ld.lld.
- Cross file is generated by build-mkxp.sh (host system 'freebsd'): all deps from pkg-config
  (`-Ddefault_system=enabled`), only theoraplay is a vendored subproject (meson downloads its wrap).
  Options: gfx_backend=gles, openssl/angle off, use_miniffi=false (for now), b_asneeded=false.
  ps4compat's --wrap list + `-u __cxa_thread_atexit_impl` + SceSysmodule/SceSystemService/SceNet go into
  c/cpp_link_args. SceNet: musl's resolver (getaddrinfo, used by mkxp-z's HTTP code) imports
  sceNetGetDnsInfo.
- **libc++ `<__config>` does `#undef __FreeBSD__` on __PS4__**: C++ files see no OS macro after any
  libc++ header. mkxp-z source changes (branch `ps4` in ~/ps4/src/mkxp-z, exported to
  patches/mkxp-z/*.patch): system.h treats __PS4__ as BSD; ghc/filesystem.hpp GHC_OS_BSD on __PS4__
  (musl's sys/param.h has no BSD macro); no Wayland/X11 probe on PS4; SDL 2.0.18's
  SDL_SetTextInputRect takes a non-const rect.
- **SDL_ttf 2.0.18 TTF_Font tag**: meson's test `TTF_Font *font` compiles with both old and new
  SDL_ttf, so it picked TTF_Font and font.h's `struct TTF_Font;` clashed with
  `typedef struct _TTF_Font TTF_Font`. Tests now use `struct TTF_Font *` / `struct _TTF_Font *` in C++
  (upstreamable).
- First full build: 110/110, eboot.bin 19 MB, create-fself OK.
- **PS4 entry point** (`src/ps4/ps4.cpp` in the mkxp-z branch): the real main() loads SystemService
  first (LoadExec needs it), pipes stdout+stderr into klog (`<mkxp-z> | ...`), refuses to start
  without the Piglet/Shacc modules in /data/mkxp-z/modules (notification), sets
  SDL_HINT_PS4_PIGLET_MODULES_PATH, passes argv {"/app0/eboot.bin"} and never returns:
  mkxpz_ps4_exit() = LoadExec("EXIT"). exit/_exit/_Exit are --wrap'ed to it for the final link only
  (src/meson.build; crt1.o calls exit, so meson's link checks can't have the wrap). Verified: 0 direct
  calls to exit left in the ELF. Debug() writes straight to klog. Window is always 1920x1080 (the PS4
  SDL driver sizes the EGL surface from the window); RGSS thread gets a 16 MB stack
  (SDL_CreateThreadWithStackSize). SDL has no message boxes on PS4: init errors and RGSS msgbox go to
  klog + a notification (TODO: an in-game dialog).
- Package: scripts/make-pkg.sh -> title ID MKXZ00001, ~/ps4/out/MkxpZ + .pkg; ships package/mkxp.json
  as /app0/mkxp.json (gameFolder /data/mkxp-z/game, dataPathOrg mkxp-z, vsync, smoothScaling).
  icon0.png = mkxp-z's icon scaled 2x by scripts/png2x.py (no PIL/ImageMagick here).
- **Test game** tools/testgame (make-testgame.py writes Game.ini + Data/Scripts.rvdata2 by hand-encoding
  Ruby Marshal 4.8 + zlib; host Ruby has no zlib): no RTP, ~22 checks of shader-backed features (hue,
  blur, tone, wave, transition...), save/load, SE/BGM (generated WAVs), then an interactive screen.

### musl functions that are ENOSYS stubs on PS4 (audit, session 4)
Intersected musl's PS4 `ENOSYS` branches with the libc.a members linked into mkxp-z (link map):
getcwd (always ENOSYS: __getcwd is exported only by libkernel_sys, and the PS4 musl makes no direct
syscalls), fstatat, readlink, umask, uname, times, chown/fchown/lchown, link/symlink, faccessat,
fchmodat, utimensat, mknod, getpgid/setsid/..., mremap, sched affinity, dup3, getrandom, chroot.
realpath isn't a stub but needs /proc/self/fd (O_PATH + readlink) -> always fails.
Fixed (compat/cwd.c, ps4compat Version 4): chdir wrapped to track the absolute normalized cwd
(process starts assumed at "/", mkxp-z chdirs to /app0/ then gameFolder), getcwd from it (NULL-buf
malloc + ERANGE semantics), realpath lexical + stat (no symlinks on /data or /app0), fstatat for
AT_FDCWD/absolute. Host unit test of the normalization passes. Ruby rebuilt with
ac_cv_func_fstatat=no so Dir.glob (VX Ace save screens) uses opendir/stat instead of
openat+fdopendir+fstatat(dirfd). Verified in the ELF: all getcwd/realpath/chdir callers -> __wrap_*.
Left alone (rare in RGSS): umask, uname, times, chown, links, utime, access via faccessat.

### mkxp-z run 1 (klog-mkxp.txt lines 574-650): abort in Config::read
`<mkxp-z> mkxp-z PS4 starting` then SIGABRT (kill(pid, 6) from abort): std::terminate <-
ghc::filesystem::status <- filesystemImpl::fileExists("mkxp.json") <- readConfFile <- Config::read.
ghc throws when lstat fails with anything but ENOENT/ENOTDIR, so lstat of the *relative* path right
after chdir("/app0/") failed with another errno (not logged: libc++abi prints to stderr and aborts
before the stderr pump thread runs). Fixes for run 2: ps4compat v5 makes relative paths absolute
(tracked cwd) for every path-taking libkernel import (open stat lstat access mkdir rmdir unlink rename
chmod truncate utimes); std::set_terminate handler logs the exception type + what() and exits
cleanly; a startup probe logs what raw libkernel chdir/lstat/open do with relative paths, and readdir.

### mkxp-z run 2 (klog-mkxp.txt lines ~1291-1350)
Probe: raw libkernel chdir("/app0") = 0, but lstat/open of a *relative* path -> EINVAL (22); absolute
paths fine; readdir works (d_type set). So the PS4 kernel rejects relative paths outright: the v5
absolute-path wrappers are required, not just a workaround. With them: config read OK, Piglet +
Shacc loaded and patched, window + GLES context ("OpenGL ES 2.0 Piglet", GLSL ES 2.0), OpenAL device
(ALC_SOFT_pause_device), RGSS 3 detected, clean LoadExec exit. Then "Error initializing PhysFS:
unknown error": no $HOME, so PhysFS's user dir uses getpwuid() (no /etc/passwd). ps4.cpp now sets
HOME=/data/mkxp-z and USER=ps4. Harmless: glGenerateTextureMipmap missing in Piglet; "[PIG] destroyed
context while still current" at exit (now MakeCurrent(NULL) first).

### mkxp-z run 3 (klog-mkxp.txt ~1807-1990): SIGSEGV inside Shacc compiling xBRZ
PhysFS OK with HOME set. Then on the rgss thread: SIGSEGV (write to 0x10) at 0x806a3925 = inside
libSceShaccVSH (text 0x800b4000-0x80934000), deep recursion in Shacc, called from
Shader::init <- XbrzShader <- ShaderSet <- SharedState::initInstance; libkernel printed
"[ScePthread/System] Internal Memory is running out" several times meanwhile. The libc heap isn't it
(musl's PS4 crt already sets sceLibcHeapExtendedAlloc=1, sceLibcHeapSize=unlimited). xbrz.frag is
13.9 KB (all other shaders <= 3 KB, mostly < 2 KB): Shacc runs out of memory on it. Built with
-Dextra_shaders=disabled now (xBRZ is the only "extra" shader; also keeps the build GPLv2-only).
Shader::init logs each program name on PS4 so any further Shacc failure is attributable.

### mkxp-z run 4: FIRST WORKING RUN (klog-mkxp.txt ~2339-)
All 32 shaders compile with Shacc (xBRZ disabled), path cache OK, Ruby script runs: test game
22/22 checks PASS (hue/blur/radial blur/stretch_blt/get_pixel/fonts/tone/zoom+angle/wave/flash/blend/
viewport tone/Plane/Window/snap_to_bitmap/transition/brightness/save+load/SE/BGM/Zlib). On screen (user
photo): gradient, plane tiling, anti-aliased outlined text, rotating+waving sprite, BGM loops, Cross
beeps, Triangle transition, d-pad/stick move. 54-56 fps (vsync on). "Primary font not found: VL Gothic"
-> embedded Liberation fallback (fine).
Bug: every draw_text line showed the *last* line's text, each clipped to its own width. GLES2 has no
GL_UNPACK_ROW_LENGTH, so draw_text uploads into the shared scratch TEXFBO and blits from it; Piglet
does not keep queued draws on the old texture contents when TexSubImage2D overwrites it (desktop GL
guarantees this). Vertex buffers are fine (lines were at the right y). Fix: glFinish() before every
TexImage2D/TexSubImage2D on PS4 (TEX::syncBeforeUpload in gl-util.h, the only upload helpers).
TODO if it costs too much: a ring of scratch textures instead of a full finish.
Test-script bugs: help line overlapped the square; box.update missing (flash never ran).

### mkxp-z run 5: text correct, but 39-42 fps with frequent hitches (was 56)
glFinish on Piglet waits for roughly a whole frame (it drains up to the vsync'd swap): the test redraws
~15 text lines every 30 frames -> ~15 lost frames per 30. Replaced by SharedState::uploadScratch():
a ring of 64 scratch TEXFBOs (PS4 only) used for every CPU upload that is then drawn from: the
bitmap blt-from-surface intermediary (draw_text) and ensureTexSize()+bindTex() (tainted-area text path
and the XP tilemap atlas lanes, which had the same hazard via globalTex). glFinish only when a slot is
reused within 150 ms (a single frame doing > 64 uploads). The TEX helper glFinish is gone.
Also logs "Screen: drawable WxH game WxH -> scaled WxH at x,y" (user sees ~25-30 game px missing on
the left and the bottom line touching the bottom edge; pillarboxing should make that impossible).

### mkxp-z run 6: PHASE 5 TEST PASSED
22/22 checks, 55-60 fps, smooth (user), no crash, clean exit(0) via LoadExec. Screen: drawable
1920x1080, game 544x416 -> scaled 1412x1080 at 254,0 (correct pillarbox), so the "cut-off left edge"
in the photos is not the render (photo framing / TV).

## Session 5 (2026-11-23): first real game - BigGame (VX Ace)
Detailed run-by-run log: STATUS.md "Session 5 log". Fixes, in the order hardware found them:
1. Win32API missing (use_miniffi=false): package/scripts/ps4_win32api.rb (MiniFFI whose native part
   fails) + mkxp-z win32_wrap.rb (preloadScript). win32_wrap fixes: DLL paths like 'System/WFExit'
   are not constant names; log once per dll:func in a class hash (games freeze Win32API objects).
2. Ruby GC thrash (~1000x slow): PS4 musl malloc = Sony sceLibcMspace but malloc_usable_size.c reads
   musl's own chunk header -> junk -> malloc_increase explodes. Ruby built with
   ac_cv_func_malloc_usable_size=no; compat/malloc_usable_size.c forwards to
   sceLibcMspaceMallocUsableSize (resolved at runtime via sceKernelDlsym: PacBrew's stub lacks it).
   Allocator audit: everything else (malloc/free/calloc/realloc/memalign/posix_memalign/new/delete)
   resolves to the mspace; musl lite_malloc linked but dead.
3. GL context lost on Graphics.resize_screen: SDL PS4_SetWindowSize recreates the EGL surface on the
   event thread. Patch 0009: never resize/fullscreen-toggle on PS4, just re-post the window size.
4. Piglet segfault on glBufferSubData(size 0, NULL) into a VBO without storage (empty map). Patch 0010.
5. Runtime-created files (BigGame writes a "tmp" PNG for >4M px bitmaps) not found via the path cache:
   patch 0011 falls back to PHYSFS_enumerate.
6. Startup GC: RUBY_GC_* env set in ps4.cpp (INIT_SLOTS 4M, OLDOBJECT_LIMIT_FACTOR 4, malloc limits).
   85 GCs/23 major/16 s -> 15/6/9.6 s. A full GC costs ~1.6 s with BigGame's heap.
7. First-time SE loads 100-600 ms: PhysFS files are unbuffered, stb_vorbis reads bytes -> one kernel
   read each. Patch 0013: PHYSFS_setBuffer(64 KB) in initReadOps.
8. ISeq cache (patch 0015/0016): compile once, to_binary to /data/mkxp-z/cache/<game>/<ruby>-rbgenN-
   <hash>-<time>/NNN-crc-size.iseq (tmp+fsync+rename), load_from_binary later. Scripts 41 s -> 20 s.
   Cleanup hardened against "..", ".", symlinks (only deletes strictly inside cache/<game>/).
9. Diagnostics added: per-script load log (0008), SE load timing (0012), GL buffer checks (0014,
   temporary), malloc/calloc self-checks (0017), ps4_hitch.rb (frame hitches, slow loads, GC stress
   switch /data/mkxp-z/debug-gc-stress = forced minor GC every 30 frames + GC.verify_internal_
   consistency every 300 frames (9-13 s each!)), ps4_errlog.rb (postload: [fatal] class/message/
   backtrace before WF-RGSS MessageBox.fatalerror), ps4_visdiag.rb (temporary).
Facts worth remembering:
- Crash symbolization: eboot base 0x400000. Ruby [BUG] output and Ruby warnings reach klog with the
  "<mkxp-z> | " prefix (stderr). WF-RGSS games also write errors.txt into the game folder.
- DataEx.rvdata2 (109 MB) Marshal.load ~30 s, GC 12-24% of it -> not an allocator problem.
- PS4 bytecode can be checked on the PC: patch the platform tag in the .iseq header and
  load_from_binary with the host Ruby 3.1.3 (tools/debug/iseq-cache-compare.rb).
- SceShellUI itself sometimes crashes (.NET IndexOutOfRange in DefocusFromGameLayer) after our app
  exits cleanly via the in-game quit - Sony's bug, not ours.
- Open: crafting TypeError (obj.select reaches private Kernel#select instead of method_missing),
  one battle-entry abort in vm_ccs_push. See STATUS handoff.
