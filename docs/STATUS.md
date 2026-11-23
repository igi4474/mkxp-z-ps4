# Status / handoff (update at every save)

Last update: 2026-11-23 (session 2)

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
Session 2: run 1 crashed after 1/3 (ruby_vsnprintf before ruby_init, see NOTES); fixed, pkg rebuilt
(same name/path). Run 2 output is appended to klog-rubytest.txt after line 1053.
Install + launch the rubytest package with klog capture running. Expected notifications:
"RUBYTEST 1/3: started", "2/3: clock tests done, starting Ruby", "3/3: Ruby script ALL OK" (or N FAILED).
Session 1 left a klog capture writing to ~/ps4/logs/klog-rubytest.txt (it ends with the session).
If it's missing/empty, restart capture: tools/klog.sh YOUR_PS4_IP ~/ps4/logs/klog-rubytest.txt
Look for lines "<RBTEST> ...".

## Next
1. Read the rubytest klog. Key question: clock IDs (musl CLOCK_MONOTONIC=1 = Linux value; libkernel
   is FreeBSD: 1 = CLOCK_VIRTUAL, 4 = MONOTONIC). If confirmed wrong: fix (header values or
   ps4compat wrappers) and rebuild everything that uses clock_gettime / condattr_setclock /
   std::chrono::steady_clock (libc++, OpenAL Soft, Ruby). See NOTES "OPEN QUESTION".
2. Fix any Ruby FAILs, then Phase 5: meson cross file + build mkxp-z (window/clear-color test, then
   RGSS boot), Piglet with modules from /data/mkxp-z/modules/ (SDL_HINT_PS4_PIGLET_MODULES_PATH).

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
