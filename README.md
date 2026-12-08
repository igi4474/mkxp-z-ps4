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
| `patches/mkxp-z/0001-0020` | Patch series on mkxp-z master @ `ae7e0c1d` (PS4 entry point, klog, Piglet GL workarounds, filesystem fixes, GC tuning, RubyVM bytecode cache, diagnostics behind a dev flag, launcher for the game picker, `PS4` Ruby module) |
| `patches/ruby-3.1-ps4-*.patch` | Ruby 3.1.3 patches (FiberError fix, backport of Ruby Bug #19880, private builtin calls -> `method_missing`) |
| `patches/physfs-ps4.patch` | PhysFS platform patch |
| `compat/` | `libps4compat`: shims for musl/libkernel ABI mismatches (clock IDs, signals, sysconf, relative-path handling/cwd, `malloc_usable_size`, TLS dtors) |
| `scripts/` | `build-deps.sh`, `build-compat.sh`, `build-ruby.sh`, `build-mkxp.sh`, `make-pkg.sh`, compiler wrappers (`ps4-cc`, `ps4-c++`) |
| `package/` | `mkxp.json` (clean) / `mkxp.dev.json` (dev), `scripts/` (Win32API stub/emulation, error logging, in-game menu), `picker/` (game picker), `dev-scripts/` (probes, dev package only) |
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

Install the package, copy each game folder (the one with `Game.ini`) to
`/data/mkxp-z/games/<name>/` over FTP, and launch. (The older single `/data/mkxp-z/game/` is
listed too.) RTPs, for games that need one, go to `/data/mkxp-z/rtp/<RTP name>/` (e.g. `RPGVXAce`,
`RPGVX`, `Standard`). A bytecode cache is written to `/data/mkxp-z/cache/` (safe to delete). Logs
go to GoldHEN klog.

- **Game picker** (at app start): every XP / VX / VX Ace game, sorted by last played, with warnings
  for empty/broken folders and missing RTPs. Cross: start, Circle: quit, Triangle: refresh.
  Starting a game writes `/data/mkxp-z/launch.json` and restarts the app into it. If the restart
  fails, close and reopen the app: the chosen game starts.
- **In-game menu**: touchpad click. Resume, button layout (Cross or Circle confirms, per game),
  screen (fit smooth/sharp, integer scale, stretch), music and sound volume, FPS counter (off or a
  corner of your choice), quit to the game list, quit. Saved in `/data/mkxp-z/settings.ini` and `/data/mkxp-z/settings/<game>.ini`
  (game folders are never written to).

### Packages

`FLAVOR=clean scripts/make-pkg.sh` (default) builds what players get. `FLAVOR=dev` builds
"mkxp-z dev" (title ID `MKXZ00002`, installs next to the clean one): same eboot, plus
`/app0/ps4-dev`, which turns on the C++ diagnostics (allocator self-checks, filesystem probe, GL
buffer checks, shader/SE/per-script logs), and the probe scripts (`private-mm-test.rb`,
`ps4_hitch.rb` with the GC-stress switch, `ps4_visdiag.rb`).

### Configuration (`mkxp.json`)

The package ships `/app0/mkxp.json`; a game's own `mkxp.json` in `/data/mkxp-z/<Game Title>/`
overrides it per game. PS4-specific option:

| Option | Default | Meaning |
|---|---|---|
| `ps4PrivateCallsToMethodMissing` | `true` | Upstream mkxp-z turns off Ruby's private/protected checks. With this on, a call with an explicit receiver (`obj.select(0)`) that would land in one of Ruby's **own** private methods (C-implemented or built-in methods of `Kernel`, `Object`, `BasicObject`: `select`, `puts`, `format`, `sleep`, ...) goes to the receiver's `method_missing` instead, but only if its class defines its own `method_missing`. That is what Ruby 1.9 (RGSS3) did, and games that forward calls through `method_missing` depend on it (BigGame crafting). Private methods that game scripts define keep mkxp-z's loose behaviour. Set it to `false` for upstream mkxp-z behaviour if a game breaks. |

The Ruby side is `patches/ruby-3.1-ps4-0002-private-calls-to-method-missing.patch`; the test is
`tools/private-mm-test.rb` (runs on PC Ruby built from the patched source, or as a preload script).

## Known issues

- Fixed (confirmed on hardware 2026-12-08): BigGame crafting crashed because upstream mkxp-z's Ruby
  ignores `private`, so `obj.select(0)` reached `Kernel#select` instead of the game's
  `method_missing` (see `ps4PrivateCallsToMethodMissing` above).
- BigGame crafting window: text garbled once on first open (fine after re-entering; not seen again).
- One-off use-after-free in Ruby's method cache seen once entering a battle.
- Full GCs take ~1.6 s with a very large heap (rare freezes); first boot after a new build ~70 s.

## Planned

On-console log file, error screen instead of exiting, CJK font for the picker, game icons, full
button remapping. See `docs/PLAN-picker-menu.md`.

## Credits and license

- [mkxp-z](https://github.com/mkxp-z/mkxp-z) (GPL-2.0-or-later); `package/scripts/win32_wrap.rb`
  is a modified copy from mkxp-z. The patches in `patches/mkxp-z/` are derivative works of mkxp-z.
- The picker bundles mkxp-z's WenQuanYi Micro Hei font (Apache-2.0 / GPL-3.0 with font exception)
  for CJK game titles.
- Toolchain: OpenOrbis, PacBrew, and the easyrpg-ps4 build scripts. LISA-Vita (Pinol0) as a
  console-port reference.
- No Sony SDK files, firmware modules or game data are part of this repository.

Licensed under **GPL-2.0-or-later** (see `LICENSE`), like mkxp-z. The `.pkg` links many
third-party libraries under their own licences: see `THIRD_PARTY_NOTICES.md`.
