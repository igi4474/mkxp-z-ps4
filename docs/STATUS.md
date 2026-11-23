# Status / handoff (update at every save)

Last update: 2026-11-23 (session 4, phase 5: mkxp-z RUNS on PS4 - test game 22/22; run 5 pending)

## Done
- Phase 1: easyrpg-ps4 toolchain reproduced in WSL; smoke test + EasyRPG confirmed on PS4 (klog).
- Phase 2: research (docs/NOTES.md). Decisions: mkxp-z master @ ae7e0c1d; new repo mkxp-z-ps4
  (local only, not on GitHub yet); meson 1.6.1 from git checkout at ~/ps4/tools/meson.
- Phase 3: scripts/build-deps.sh builds all extra deps; tools/linktest links + passes create-fself.
- Piglet/Shacc devkit modules uploaded to the PS4: /data/mkxp-z/modules/ (sizes verified).
- Phase 4 DONE (rubytest run 7 all PASS on hardware, see NOTES): scripts/build-ruby.sh -> static Ruby 3.1.3 for PS4
  (~/ps4/src/ruby/ps4-dist, pkg-config ruby-3.1). Test app tools/rubytest, package:
  Desktop\ps4-builds\phase4\IV0001-RBTS00001_00-MKXPZRUBYTEST000.pkg ("mkxp-z Ruby Test").
- Phase 5 (in progress): mkxp-z builds (scripts/build-mkxp.sh, meson + scripts/ps4-cc), patches in
  patches/mkxp-z (branch `ps4` of ~/ps4/src/mkxp-z), package scripts/make-pkg.sh (MKXZ00001), test game
  tools/testgame -> /data/mkxp-z/game. See NOTES "Phase 5".

## Waiting on the user
Run 5 of the test game (checks the glFinish-before-upload text fix; klog ~/ps4/logs/klog-mkxp.txt
from line 3220). Then the user should try a real VX Ace game in /data/mkxp-z/game.

## Next
After run 1: fix what klog shows; then a real VX Ace game; then XP/VX (RTP, MIDI soundfont), in-game
message dialog, Win32API/MiniFFI stubs, game picker, controller/menu bindings (no F1/F12).

## Rebuild from scratch (order)
easyrpg-ps4/scripts/build-toolchain.sh, build-deps.sh (SRC=~/ps4/src), then
mkxp-z-ps4/scripts/build-deps.sh (also runs fix-stub-sonames.sh + fix-toolchain-headers.sh),
mkxp-z-ps4/scripts/build-ruby.sh, then tools/rubytest (openorbis-cmake + ninja);
mkxp-z: build-mkxp.sh (applies nothing itself: ~/ps4/src/mkxp-z must be on branch ps4 = ae7e0c1d +
patches/mkxp-z), then make-pkg.sh.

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
