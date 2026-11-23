# Status / handoff (update at every save)

Last update: 2026-11-23 (session 3, after run 4)

## Done
- Phase 1: easyrpg-ps4 toolchain reproduced in WSL; smoke test + EasyRPG confirmed on PS4 (klog).
- Phase 2: research (docs/NOTES.md). Decisions: mkxp-z master @ ae7e0c1d; new repo mkxp-z-ps4
  (local only, not on GitHub yet); meson 1.6.1 from git checkout at ~/ps4/tools/meson.
- Phase 3: scripts/build-deps.sh builds all extra deps; tools/linktest links + passes create-fself.
- Piglet/Shacc devkit modules uploaded to the PS4: /data/mkxp-z/modules/ (sizes verified).
- Phase 4 (built, NOT yet tested on hardware): scripts/build-ruby.sh -> static Ruby 3.1.3 for PS4
  (~/ps4/src/ruby/ps4-dist, pkg-config ruby-3.1). Test app tools/rubytest, package:
  Desktop\ps4-builds\phase4\IV0001-RBTS00001_00-MKXPZRUBYTEST000.pkg ("mkxp-z Ruby Test").

## Waiting on the user
Run 5 of rubytest (same pkg path, rebuilt 15:57). Run 4 result: clocks ALL OK; ruby_setup failed in
Init_Cont because sysconf(_SC_PAGESIZE) used Linux numbering against FreeBSD libkernel. Session 3
audited all musl-constant vs libkernel mismatches (NOTES "Run 4 + musl constants" table) and added
wrappers: compat/abi_signals.c (SA_SIGINFO was BSD SA_RESETHAND, SIG_BLOCK invalid, signal numbers,
stack_t) and compat/abi_misc.c (sysconf, rlimit, F_DUPFD_CLOEXEC). Ruby patch: FiberError defined early.
Run 5 output starts after line 3506 of ~/ps4/logs/klog-rubytest.txt.

## Next
1. Read run 5's klog: "<RBTEST> PASS/FAIL" for the ABI stages, then ruby_setup and the Ruby script
   (Fiber, Thread, GC, encodings...). Fix FAILs.
2. Phase 5: meson cross file + build mkxp-z (window/clear-color test, then RGSS boot). Every final link
   must use pkg-config ps4compat (wraps). Piglet with modules from /data/mkxp-z/modules/
   (SDL_HINT_PS4_PIGLET_MODULES_PATH).

## Rebuild from scratch (order)
easyrpg-ps4/scripts/build-toolchain.sh, build-deps.sh (SRC=~/ps4/src), then
mkxp-z-ps4/scripts/build-deps.sh (also runs fix-stub-sonames.sh + fix-toolchain-headers.sh),
mkxp-z-ps4/scripts/build-ruby.sh, then tools/rubytest (openorbis-cmake + ninja).

## Layout on this PC
- ~/ps4/src: all sources (mkxp-z, deps, toolchain sources); ~/ps4/src/mkxp-deps, ~/ps4/src/ruby
- /opt/pacbrew/ps4/openorbis: toolchain + libs (usr/)
- ~/ps4/tools: pkgtool (PkgTool.Core v0.2, .NET 8), meson, hostruby, pack-pkg.sh, klog.sh
- ~/ps4/logs: build logs, klog captures; ~/ps4/out: package folders + pkg
- Desktop\ps4-builds\: packages for the user

## Rules from the user (keep)
Ask before: pushing/creating GitHub repos, publishing, sudo installs, anything on the PS4 beyond
uploading into /data/ and launching apps. Never touch PS4 settings/firmware. Never commit Sony files.
Commit locally ("saves") regularly; don't push.
