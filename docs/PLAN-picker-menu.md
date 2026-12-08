# Planned feature: game picker + in-game menu (user spec, 2026-11-23)

**Status 2026-12-08 (session 6): v1 BUILT, not yet tested on hardware.** mkxp-z patches 0019 (dev
flag) + 0020 (launcher, `PS4` Ruby module), package/picker/picker.rb, package/scripts/ps4_menu.rb.
Differences from the spec below, and why:
- Relaunch: no LoadExec args (the PS4 crt passes no usable argv). The picker writes
  /data/mkxp-z/launch.json (config entries: gameFolder, rgssVersion, RTP) and LoadExecs
  /app0/eboot.bin; ps4.cpp reads + deletes it at start. If LoadExec(self) fails, reopening the app
  starts the game (fallback message shown).
- Settings: /data/mkxp-z/settings.ini (global) + /data/mkxp-z/settings/<game folder>.ini (button
  layout) instead of games/<game>/ps4.ini, so game folders are never written to.
- Button mapping: two layouts (Cross or Circle confirms), not full remapping yet.
- Not yet: icon.png, sections 4-5. CJK titles: picker/Fonts/wqymicrohei.ttf (copied by make-pkg.sh).
- HW run 1 (23:00): relaunch both ways WORKS, touchpad menu works, scaling works. Fixed after it:
  picker was drawn 960x540 on a 544x416 screen (defScreenW only sizes the window -> resize_screen),
  translucent fill_rect punched holes (fill_rect replaces pixels -> separate sprites), FPS counter
  too small and over the game's top-right text (bigger, corner selectable, default top-left).

Start AFTER the current hitch/controller fixes; keep it a separate patch series (don't mix).

## 1. Game picker (shown at app start)
- Scan /data/mkxp-z/games/; list every subfolder that is an RPG Maker XP/VX/VX Ace game.
  Version from Game.rgssad/.rgss2a/.rgss3a or Data/Scripts.rxdata/.rvdata/.rvdata2.
- Display name from Title= in Game.ini (often Shift-JIS), fallback folder name.
- Show name, engine (XP/VX/Ace), last-played time; sort by last played. Optional icon.png in the game folder.
- Warn (don't crash) when a needed RTP isn't installed (say which RTP and where to put it), or the
  folder is empty/broken.
- DualShock 4: D-pad/stick move, Cross start, Circle back.
- Suggested: a small bundled Ruby/RGSS "game" running in mkxp-z itself (Window/Sprite/Bitmap/Input).

## 2. Returning to the list
- Ruby VM can't be restarted in-process: "start game" / "quit to game list" relaunch the app with the
  chosen game as an argument (e.g. sceSystemServiceLoadExec on our own eboot with args, as the
  EasyRPG port does to exit). RESEARCH AND TEST THIS FIRST, before building UI on it.

## 3. In-game menu (overlay)
- Open with touchpad click (unused by RPG Maker; same as EasyRPG port). Pauses the game.
- Resume · Button mapping (per game) · Screen scaling (fit/integer/stretch, smooth on/off) ·
  BGM and SE volume · Show FPS · Quit to game list · Quit app.
- Settings: /data/mkxp-z/settings.ini (global), per-game overrides /data/mkxp-z/games/<game>/ps4.ini.

## 4. Errors
- Ruby exception -> show message + script name on screen, "press Cross to return to the game list",
  instead of crashing to the PS4 home screen. Also write it to klog.

## 5. Log file for other players (user offered; do after the crafting crash is fixed)
- /data/mkxp-z/logs/latest.log + a few previous sessions; same content as klog (mkxp-z, Ruby stderr,
  [fatal]) + native crash handler (signal + backtrace addresses, symbolized on the PC); unbuffered.
- Later: "Save log to USB" in the in-game menu.

## Rules
Ask before pushing/publishing; only write to /data/ on the PS4; test on PC first where possible;
say when a package is ready to test.
