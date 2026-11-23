#!/usr/bin/env bash
# Builds libps4compat.a (shims for musl/libkernel mismatches, see docs/NOTES.md) and its .pc file.
# Run by build-deps.sh; can be re-run on its own after editing compat/*.c.
set -euo pipefail
HERE="$(cd "$(dirname "$0")/.." && pwd)"
export OPENORBIS="${OPENORBIS:-/opt/pacbrew/ps4/openorbis}"
source "$OPENORBIS/ps4vars.sh"
P="$OPENORBIS/usr"
LOG="${LOG:-$HOME/ps4/logs/mkxp-deps}"
mkdir -p "$LOG/ps4compat" && rm -f "$LOG/ps4compat"/*.o
for f in "$HERE"/compat/*.c; do $CC $CFLAGS -Wall -Werror -c "$f" -o "$LOG/ps4compat/$(basename "${f%.c}").o"; done
rm -f "$P/lib/libps4compat.a" && $AR rcs "$P/lib/libps4compat.a" "$LOG"/ps4compat/*.o
# Raw ld.lld flags (the PS4 link calls ld.lld directly, not through clang):
#  --wrap: Linux->FreeBSD clock IDs + fixed timer_create/clock_nanosleep (compat/clock_ids.c),
#          signal numbers/flags/masks (compat/abi_signals.c), sysconf/rlimit/fcntl (compat/abi_misc.c),
#          tracked cwd for chdir/getcwd + userspace realpath + fstatat(AT_FDCWD), relative paths made
#          absolute for every path-taking libkernel call (compat/cwd.c)
#  -u __cxa_thread_atexit_impl: only weak refs exist, which never pull an archive member
WRAP=""
for s in clock_gettime clock_getres clock_settime clock_nanosleep pthread_condattr_setclock \
         pthread_condattr_getclock timer_create \
         sigaction signal kill raise pthread_kill sigaddset sigdelset sigismember sigprocmask \
         pthread_sigmask sigaltstack \
         sysconf getrlimit setrlimit fcntl \
         chdir getcwd realpath fstatat \
         open stat lstat access mkdir rmdir unlink rename chmod truncate utimes; do WRAP="$WRAP --wrap=$s"; done
printf 'prefix=%s\nlibdir=${prefix}/lib\nincludedir=${prefix}/include\n\nName: ps4compat\nDescription: ps4compat (PS4 static)\nVersion: 5\nRequires: \nLibs: -L${libdir} -lps4compat%s -u __cxa_thread_atexit_impl\nCflags: -I${includedir}\n' \
  "$P" "$WRAP" > "$P/lib/pkgconfig/ps4compat.pc"
echo ">>> ps4compat built"
