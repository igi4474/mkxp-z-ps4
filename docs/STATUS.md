# Status / handoff (update at every save)

Last update: 2026-11-23

## Done
- Phase 1: easyrpg-ps4 toolchain reproduced in WSL; smoke test + EasyRPG confirmed on PS4 (klog).
- Phase 2: research (docs/NOTES.md). Decisions: mkxp-z master @ ae7e0c1d; new repo mkxp-z-ps4
  (local only, not on GitHub yet); meson 1.6.1 from git checkout at ~/ps4/tools/meson.
- Phase 3: scripts/build-deps.sh builds all extra deps; tools/linktest links + passes create-fself.
- Piglet/Shacc devkit modules uploaded to the PS4: /data/mkxp-z/modules/ (sizes verified).

## Next
- Phase 4 (in progress): Ruby 3.1.3 for PS4 builds (scripts/build-ruby.sh). Hardware test package
  tools/rubytest -> Desktop\ps4-builds\phase4\IV0001-RBTS00001_00-MKXPZRUBYTEST000.pkg (clock IDs + Ruby boot).

## Layout on this PC
- ~/ps4/src: all sources (mkxp-z, deps, toolchain sources); ~/ps4/src/mkxp-deps: phase 3 tarballs
- /opt/pacbrew/ps4/openorbis: toolchain + libs (usr/)
- ~/ps4/tools: pkgtool (PkgTool.Core v0.2, .NET 8), meson, pack-pkg.sh, klog.sh
- ~/ps4/logs: build logs, klog captures
- Desktop\ps4-builds\: packages for the user

## Rules from the user (keep)
Ask before: pushing/creating GitHub repos, publishing, sudo installs, anything on the PS4 beyond
uploading into /data/ and launching apps. Never touch PS4 settings/firmware. Never commit Sony files.
