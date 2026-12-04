# mkxp-z for PS4

A homebrew port of [mkxp-z](https://github.com/mkxp-z/mkxp-z) (an open-source runtime for RPG Maker
XP / VX / VX Ace games) to jailbroken PlayStation 4 consoles running GoldHEN.

**Status: work in progress, VX Ace games run.** A very large VX Ace game (BigGame:
316 script sections, ~70 MB of Ruby) is playable on a PS4 Pro (firmware 11.02, GoldHEN): title, maps,
events, battles, sound, D-pad + analog stick, mostly 60 fps. XP and VX are untested.
("BigGame" is the codename the notes use for that test game; `YOUR_PS4_IP` stands for your
console's address on your network.)

This repository holds no mkxp-z source and no binaries. It holds the build scripts, the patch series
on top of upstream mkxp-z, PS4 compatibility shims, packaging files and detailed development notes.

## What's here

| Path | Contents |
|---|---|
| `patches/mkxp-z/0001-0017` | Patch series on mkxp-z master @ `ae7e0c1d` (PS4 entry point, klog, Piglet GL workarounds, filesystem fixes, GC tuning, RubyVM bytecode cache, diagnostics) |
| `patches/ruby-3.1-ps4-*.patch` | Ruby 3.1.3 patches (FiberError fix, backport of Ruby Bug #19880) |
| `patches/physfs-ps4.patch` | PhysFS platform patch |
| `compat/` | `libps4compat`: shims for musl/libkernel ABI mismatches (clock IDs, signals, sysconf, relative-path handling/cwd, `malloc_usable_size`, TLS dtors) |
| `scripts/` | `build-deps.sh`, `build-compat.sh`, `build-ruby.sh`, `build-mkxp.sh`, `make-pkg.sh`, compiler wrappers (`ps4-cc`, `ps4-c++`) |
| `package/` | `mkxp.json` shipped in the package + Ruby preload scripts (Win32API stub/emulation, error logging, temporary probes) |
| `tools/` | `rubytest` (embedded Ruby test app), `linktest`, `testgame` (tiny RGSS test game), `klog.sh`, `pack-pkg.sh`, `debug/` helpers |
| `docs/` | `STATUS.md` (current state + open bugs), `NOTES.md` (full log of every fix), `PLAN-picker-menu.md` (next feature) |

## Requirements

- A PS4 with GoldHEN (homebrew enabled; klog on TCP 3232 and FTP on 2121 are used for development).
- **Piglet + Shacc shader compiler modules** (`libScePigletv2VSH.sprx`, `libSceShaccVSH.sprx`, from
  devkit firmware), placed in `/data/mkxp-z/modules/` on the console. mkxp-z compiles GLSL at
  runtime and retail Piglet can't. These are Sony files: **not included, not redistributable**,
  supply your own.
- Linux build host (developed on WSL Ubuntu 24.04, clang 18) with the OpenOrbis/PacBrew toolchain
  from [easyrpg-ps4](https://github.com/igi4474/easyrpg-ps4), meson >= 1.4, .NET 8 (for PkgTool).

## Build (order)

1. `easyrpg-ps4/scripts/build-toolchain.sh` and `build-deps.sh` (toolchain + base libraries into
   `/opt/pacbrew/ps4/openorbis`).
2. `scripts/build-deps.sh` (extra mkxp-z deps; also runs `fix-stub-sonames.sh`,
   `fix-toolchain-headers.sh`, `build-compat.sh`).
3. `scripts/build-ruby.sh` (static Ruby 3.1.3 + mkxp-z's Ruby overlay + `patches/ruby-3.1-ps4-*`).
4. Clone mkxp-z, check out `ae7e0c1d`, `git am patches/mkxp-z/*.patch`, then `scripts/build-mkxp.sh`.
5. `scripts/make-pkg.sh` -> `.pkg` (title ID `MKXZ00001`).

Scripts assume sources in `~/ps4/src` and outputs in `~/ps4/out`; see `docs/STATUS.md`
("Rebuild from scratch", "Layout") and `docs/NOTES.md` for details.

## Running

Install the package, copy a game folder (the one with `Game.ini`, unpacked `Data/`) to
`/data/mkxp-z/game` over FTP, and launch. A bytecode cache is written to `/data/mkxp-z/cache/`
(safe to delete). Logs go to GoldHEN klog.

## Known issues

- A crafting screen in BigGame fails deterministically: `obj.select(0)` reaches private
  `Kernel#select` instead of the game's `method_missing` (works on desktop Ruby 3.1.3). Under
  investigation, see `docs/STATUS.md`.
- One-off use-after-free in Ruby's method cache seen once entering a battle.
- Full GCs take ~1.6 s with a very large heap (rare freezes); first boot after a new build ~70 s.
- Temporary diagnostic scripts/patches are still in the package (`ps4_visdiag.rb`, `ps4_hitch.rb`,
  patch 0014).

## Planned

Game picker for `/data/mkxp-z/games/`, in-game overlay menu (touchpad), on-console log file,
error screen instead of exiting. See `docs/PLAN-picker-menu.md`.

## Credits and license

- [mkxp-z](https://github.com/mkxp-z/mkxp-z) (GPL-2.0-or-later); `package/scripts/win32_wrap.rb`
  is a modified copy from mkxp-z. The patches in `patches/mkxp-z/` are derivative works of mkxp-z.
- Toolchain: OpenOrbis, PacBrew, and the easyrpg-ps4 build scripts. LISA-Vita (Pinol0) as a
  console-port reference.
- No Sony SDK files, firmware modules or game data are part of this repository.
