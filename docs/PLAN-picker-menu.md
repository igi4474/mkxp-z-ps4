# Planned feature: game picker + in-game menu (user spec, 2026-11-23)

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
