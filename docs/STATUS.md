# Status / handoff (update at every save)

Last update: 2026-11-23 ~22:40 (end of session 5). Read this section first; NOTES.md has the fix log.

## SESSION 6 (2026-12-08): crafting bug ROOT CAUSE FOUND
- visdiag run (klog ~/ps4/logs/klog-game-s6.txt): even in PRELOAD a plain object with method_missing
  gets Kernel#select/puts/format/sleep called via o.select(0) etc. -> private is ignored VM-wide.
- Cause is UPSTREAM mkxp-z, not the PS4: subprojects/packagefiles/ruby-3.1-mkxp-z-patches.patch adds
  "public/private methods are disabled in mkxp-z" (vm_insnhelper.c vm_call_method: `goto call_anyway`
  for PRIVATE and PROTECTED; also vm_eval.c rb_method_call_status). Desktop mkxp-z would crash too.
  BigGame relies on Ruby 1.9 semantics: obj.select(0) -> method_missing (Window_TitleSelectable forwards).
- Fix options: (A) stock Ruby visibility; (B, recommended) keep mkxp-z's relaxed rule but for a
  private method called with an explicit receiver whose class has its own method_missing, go to
  method_missing. Needs Ruby rebuild + PS4_RUBY_GEN bump (cache) -> new package.
- DONE (option B, refined by the user): Ruby patch patches/ruby-3.1-ps4-0002 (only Ruby's own
  private methods of Kernel/Object/BasicObject, C or <internal:>; receiver class has own
  method_missing; explicit receiver), switch mkxp.json "ps4PrivateCallsToMethodMissing" (default true,
  mkxp-z patch 0018), cache gen rbgen3. tools/private-mm-test.rb: 15/15 PASS on PC Ruby built from
  ps4-src (~/ps4/src/ruby/pc-build/miniruby); with switch off = exact upstream TypeError.
  Upstream issue draft: docs/upstream/mkxp-z-issue-private-method-missing.md (NOT posted).
  Package Desktop\ps4-builds\session6\mkxp-z-s6-privatefix.pkg (22:37): preload = private-mm-test.rb
  (TEMPORARY copy in package/scripts, "[pmm]" lines), postload visdiag kept. CONFIRMED ON HARDWARE 22:42: [pmm] 15/15 PASS
  on PS4, visdiag postload o.select -> method_missing, crafting works (user), no [fatal].
- Session 6 end (23:20): picker2 packages CONFIRMED ON HARDWARE by the user ("everything seems good"):
  picker 960x540 fills 1080p, CJK title, relaunch both ways, touchpad menu, scaling, FPS counter.
  klog ~/ps4/logs/klog-game-s6b.txt. Packages: Desktop\ps4-builds\session6\mkxp-z-s6-picker2-*.pkg.
  Preview tool for RGSS UI (stubs record draw ops -> FreeType PNG) was in the session scratchpad only.
  NEXT (agreed order): log file for players (plan section 5), error screen (section 4), then test one
  XP (Essentials), one VX, a 2nd VX Ace game; upstream issue text waits for the user's review.
- Session 6 later: DEV/CLEAN packages + game picker + in-game menu v1 BUILT:
  Desktop\ps4-builds\session6\mkxp-z-s6-picker-CLEAN.pkg (MKXZ00001, replaces mkxp-z) and
  ...-DEV.pkg (MKXZ00002 "mkxp-z dev", installs alongside). Same eboot; /app0/ps4-dev turns on the
  C++ probes (patch 0019). Launcher/PS4 module = patch 0020. See docs/PLAN-picker-menu.md status.
  Tested on PC with RGSS stubs: picker scan (Shift-JIS titles, case-insensitive files, RTP
  warnings, broken folders), picker flow, menu flow + settings files. HW test still needed:
  LoadExec(self) relaunch, touchpad = SDL START, scaling setters, set_face_buttons.
- Before any release (user): test one XP game (ideally Pokemon Essentials), one VX, one more VX Ace.
- Bug #3 (below) did NOT reappear on the 22:42 run (user: no garbled text). Seen once; keep an eye on it.
- New bug #3: crafting window text garbled on FIRST open (missing/misplaced letters: "thesize" for
  Synthesize, "heave" for Leave, stray "y0n" where "20G" belongs, overlapping text); normal after
  re-entering. Likely bitmap/font/window-contents redraw issue. Not investigated yet.

## HANDOFF - where we are (session 5 end)
**BigGame (VX Ace, huge: 316 scripts, 70 MB of script text, 109 MB DataEx) is
PLAYABLE on the PS4**: title, maps, events, battles, sound, D-pad + stick movement. Boot ~50 s with the
bytecode cache (first boot after a new build ~70 s). Mostly 60 fps.

### Open bug #1 (top priority): crafting crash - deterministic
- Crafting confirm -> `[fatal] TypeError: wrong argument type Integer (expected Array)` at
  `158:画面/合成屋:580` `@popup_confirm_window.select(0)`. Window_TitleSelectable (script 150) has
  no `select` and forwards via `method_missing`; Kernel#select is private, so `obj.select(0)` must go
  to method_missing. On PS4 Kernel#select (= IO.select) gets CALLED. Reproduced twice, same line,
  even with 11+ GC.verify_internal_consistency passes before it -> NOT random heap corruption.
- Ruled out (on PC, host Ruby 3.1.3 = same version): bytecode corruption (all 315 PS4-cached
  sections diff-identical to clean compiles, tools/debug/iseq-cache-compare.rb); ISeq#eval vs eval
  visibility; the private+method_missing pattern itself; our Kernel#load_data alias; game Patch.rb;
  any public `select` in mkxp-z / our patches / scripts; calloc not zeroing (self-check OK).
- PENDING TEST: package 22:28 (on Desktop) has package/scripts/ps4_visdiag.rb (TEMPORARY, first
  preload + postload): logs Kernel/Object select visibility, a plain object with method_missing
  called as o.select/puts/format/open/sleep, and Window_PopupConfirm select owner + ancestors.
  -> user: install, boot, craft once; then read `[visdiag]` lines.
  * plain o.select -> method_missing OK on PS4 => game/env state; look at postload lines.
  * plain o.select hits Kernel#select on PS4 => PS4 Ruby VM bug (visibility check / method
    lookup in our build: compare configure/compile flags vs desktop; try Ruby 3.1.7).
  * next isolation run if needed: create /data/mkxp-z/no-iseq-cache (plain eval path).

### Open bug #2: battle-entry abort (seen once, 21:18 build, first boot)
- abort() in libSceLibcInternal (sceLibcMspaceRealloc) <- objspace_xrealloc <- vm_ccs_push <-
  rb_vm_search_method_slowpath; ptr 0x200000020 (first mspace block) - method-cache memory freed and
  reused. Right after the first in-game MAJOR GC. Maybe the same root cause as bug #1 (both in
  method lookup / call caches). Not seen since (but stress runs changed conditions).
- Applied anyway: Ruby Bug #19880 backport (compile.c write barriers, patches/ruby-3.1-ps4-0001-*)
  - proven NOT the cause of #1, harmless.

### Other open items (in order)
1. Remove TEMPORARY things once bugs are fixed: package/scripts/ps4_visdiag.rb (+ mkxp.json entries),
   ps4_hitch.rb probe (frame/load logging, GC stress switch), patch 0014 GL check wrappers (logged
   nothing: "[PIG] Invalid buffer" happens with a LIVE buffer bound - meaning unknown, harmless so far).
   Keep: per-script load log (0008), SE load timing (0012) maybe gate behind a debug flag.
2. Log file for other players (user asked, after the crash fix): /data/mkxp-z/logs/latest.log + a few
   previous sessions, same content as klog (mkxp-z + Ruby stderr + [fatal]) + native crash handler
   with backtrace addresses; unbuffered writes. Later: "save log to USB" in the in-game menu.
3. Full GC costs ~1.6 s with BigGame's heap (~7M objects) -> rare 1-2 s freeze (e.g. before battles).
   Tune later (GC params / incremental marking).
4. DataEx.rvdata2 load ~30 s (Marshal.load; GC only 12-24%). User decision: acceptable for now, NO
   mimalloc swap unless GC dominates.
5. Controller mapping check (which buttons confirm/cancel/menu) - user hasn't reported yet.
   GamepadExtender gets XInputGetState=0 ("connected, nothing pressed").
6. THEN: game picker + in-game menu per docs/PLAN-picker-menu.md (separate patch series; first
   research + test LoadExec self-relaunch with args).

### How to resume tomorrow
- klog: last capture stopped at 22:35; a stale FIN-WAIT-2 socket to YOUR_PS4_IP:3232 was left.
  Start ONE new capture (`nc YOUR_PS4_IP 3232 >> ~/ps4/logs/klog-game.txt`, background), no probing,
  and check the file grows (system noise) before the user launches. If it stays at 0 bytes, ask the
  user to reboot the PS4 (GoldHEN klog server stuck on stale clients, see memory note).
- Logs from tonight: ~/ps4/logs/klog-game-s5-runs1-12.txt, klog-game-s5-runs13-16.txt.
- Game scripts for analysis: regenerate with tools/debug/rgss-scripts-extract.py from the PC copy
  /mnt/c/Users/<you>/Downloads/<game>/Data/Scripts.rvdata2
  (scratchpad copies are gone after the session). Crafting script = section 158, popup window
  classes = section 150 (Window_TitleSelectable line ~103, Window_PopupConfirm ~282).
- Symbolize PS4 crashes: eboot base 0x400000; `llvm-symbolizer --obj=~/ps4/src/mkxp-z/build-ps4/
  mkxp-z.x86_64 -f -C --no-inlines 0x<addr-0x400000>`.
- Current builds: mkxp-z branch `ps4` (patches 0001-0017 exported to patches/mkxp-z), Ruby 3.1.3 +
  mkxp-z overlay + patches/ruby-3.1-ps4-*.patch (fibererror, bug19880), built without
  malloc_usable_size. Package on Desktop\ps4-builds\phase5 (22:28 = latest).

### State on the PS4 (/data/mkxp-z)
- game/ = BigGame (+ errors.txt written by the game, Save/), modules/ = Piglet/Shacc (never
  copy into the repo), cache/game/<ver>/ = bytecode cache (safe to delete), save dirs
  "もんむす・くえすと！ＲＰＧ", "mkxp-z", "mkxp-z PS4 test" - NEVER touch.
- debug-gc-stress flag: DELETED (stress off). no-iseq-cache: not present (cache on).

### Agreed with the user (decisions)
- Commit locally as saves; never push/publish without asking. Only write to /data on the PS4;
  read-only FTP downloads of game logs/cache were OK'd case by case. Test on PC first when possible.
- Cache: tmp+fsync+rename writes; folder = <ruby>-rbgenN-<githash>-<compile time>; bump PS4_RUBY_GEN
  (binding-mri.cpp, now rbgen2) on any Ruby build change; cleanup may only delete strictly inside
  /data/mkxp-z/cache/<game>/ (hostile-path tested).

## Done
- Phase 1: easyrpg-ps4 toolchain reproduced in WSL; smoke test + EasyRPG confirmed on PS4 (klog).
- Phase 2: research (docs/NOTES.md). Decisions: mkxp-z master @ ae7e0c1d; new repo mkxp-z-ps4
  (local only, not on GitHub yet); meson 1.6.1 from git checkout at ~/ps4/tools/meson.
- Phase 3: scripts/build-deps.sh builds all extra deps; tools/linktest links + passes create-fself.
- Piglet/Shacc devkit modules uploaded to the PS4: /data/mkxp-z/modules/ (sizes verified).
- Phase 4 DONE (rubytest run 7 all PASS on hardware, see NOTES): scripts/build-ruby.sh -> static Ruby 3.1.3 for PS4
  (~/ps4/src/ruby/ps4-dist, pkg-config ruby-3.1). Test app tools/rubytest, package:
  Desktop\ps4-builds\phase4\IV0001-RBTS00001_00-MKXPZRUBYTEST000.pkg ("mkxp-z Ruby Test").
- Phase 5: mkxp-z builds (scripts/build-mkxp.sh, meson + scripts/ps4-cc), patches in
  patches/mkxp-z (branch `ps4` of ~/ps4/src/mkxp-z), package scripts/make-pkg.sh (MKXZ00001), test game
  tools/testgame -> /data/mkxp-z/game. See NOTES "Phase 5".
- Session 5: first real VX Ace game (BigGame) playable; 10 hardware-found bugs fixed (NOTES
  "Session 5"), ISeq bytecode cache, GC tuning, PhysFS read buffering. Open: crafting TypeError.


## Rebuild from scratch (order)
easyrpg-ps4/scripts/build-toolchain.sh, build-deps.sh (SRC=~/ps4/src), then
mkxp-z-ps4/scripts/build-deps.sh (also runs fix-stub-sonames.sh + fix-toolchain-headers.sh),
mkxp-z-ps4/scripts/build-compat.sh (libps4compat, incl. malloc_usable_size),
mkxp-z-ps4/scripts/build-ruby.sh (RECONFIGURE=1 after flag changes; delete ps4-src/.mkxpz-patched to
re-apply patches/ruby-3.1-ps4-*.patch), then tools/rubytest (openorbis-cmake + ninja);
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


# Session logs

## Session 4 log (2026-11-23)
- Built mkxp-z for PS4: meson cross file + scripts/ps4-cc (direct ld.lld link), FluidSynth added to
  build-deps, gl.pc placeholder, platform fixes (libc++ undefines __FreeBSD__ -> __PS4__ checks).
- PS4 entry point src/ps4/ps4.cpp (klog, LoadExec exit + exit wraps, Piglet modules hint, HOME/USER,
  terminate handler, fs probe), 1080p window, 16 MB RGSS stack, message boxes -> notifications.
- ps4compat v5 (compat/cwd.c): tracked cwd, getcwd, realpath, fstatat, and absolute paths for every
  path-taking libkernel call (the PS4 kernel rejects relative paths with EINVAL). Ruby rebuilt
  without fstatat.
- extra_shaders disabled (Shacc runs out of memory on xbrz.frag).
- Piglet texture-upload hazard: ring of 64 upload scratch textures (SharedState::uploadScratch).
- Hardware runs 1-6 (klog ~/ps4/logs/klog-mkxp.txt): run 6 = test game 22/22, ~57 fps, smooth,
  correct 1412x1080 pillarbox, clean exit. Package: Desktop\ps4-builds\phase5\
  IV0001-MKXZ00001_00-MKXPZPS400000000.pkg. Test game is still in /data/mkxp-z/game.
- klog capture stopped at end of session (next session: start one new nc capture before the user
  launches, never probe the port).

## Session 5 log (2026-11-23)
- Real game in /data/mkxp-z/game: BigGame (VX Ace, unpacked Data/, 316 scripts,
  Game.rgss3a.old). klog: ~/ps4/logs/klog-game.txt.
- Game run 1-2: boots fine (Piglet, shaders, path cache) then NameError: Win32API undefined in
  script 002 Fullscreen++ (we build with use_miniffi=false).
- Fix (package only, no rebuild): package/scripts/ps4_win32api.rb (MiniFFI/Win32API class whose
  native part always fails) + copy of mkxp-z win32_wrap.rb (emulates key/cursor calls, others log
  once and return 0), loaded via "preloadScript" in package/mkxp.json; make-pkg.sh copies
  package/scripts to /app0/scripts. win32_wrap patched: DLL paths like 'System/WFExit' broke
  const_defined? (NameError). Other native users in the game: WF-RGSS (125), WFExit (314),
  GetKeyState (261) - all fine with 0.
- Package rebuilt -> Desktop\ps4-builds\phase5 (same content id, reinstall over).
- Game run 3-4: Win32API fix works (Fullscreen++ calls logged, no error) but BLACK SCREEN; process alive
  (RSS flat 256 MiB), no further output; WFExit (script 314) never called, first "Screen:" line only
  appeared minutes later and still at 544x416 (script 126 resizes to 640x480), so it stalls in scripts
  3-125. Note: script 210 SkillWords is 49 MB of Ruby, 208 Present 20 MB (suspects for later).
  Game scripts extracted to the session scratchpad with a small Python Marshal reader.
- mkxp-z patch 0008: klog line per script section (name, size, start ms, "took" if >= 1 s).
  Run 5: NOT stalled, just ~1000x slow: every script loads, empty eval 40-100 ms, 15 KB script
  ~6 s, slower as heap grows (GC suspected). Would need 20+ min for scripts, hours for 208/210.
- Patch 0008 now also logs GC count per script; package/scripts/ps4_diag.rb (TEMPORARY preload,
  remove later) logs loop/alloc/eval timings with GC on/off + GC.stat. Packaged 19:16.
- Run 6 (diag): 8 KB eval = 5847 ms / 3085 GCs with GC on, 10 ms with GC off; heap stuck at
  33-40 pages; malloc/oldmalloc limits at max. CAUSE: PS4 musl malloc = Sony sceLibcMspace, but
  malloc_usable_size is musl's (reads musl chunk header) -> junk sizes -> Ruby malloc_increase
  explodes -> GC on nearly every allocation. FIX: build-ruby.sh ac_cv_func_malloc_usable_size=no
  (only Ruby's gc.c called it). Ruby + mkxp-z rebuilt, packaged 19:23.
- Run 7: speed FIXED (8 KB eval 10.6 ms / 1 GC; all 316 scripts in ~42 s; 210 SkillWords 18 s, 208
  Present 7 s). Then crash: script 126 Graphics.resize_screen(640,480) -> mkxp-z REQUEST_WINRESIZE ->
  SDL PS4_SetWindowSize destroys/recreates the EGL surface on the event thread and binds it there ->
  RGSS thread has no GL context ("[PIG] No context!" x many) -> fatal signal later.
- Patch 0009: on PS4 REQUEST_WINRESIZE re-posts the fixed window size instead (Graphics recomputes the
  scaled rect), REQUEST_SETFULLSCREEN ignored. ps4_diag.rb removed. Packaged 19:27.
- Run 8: title screen works (game 640x480). New Game -> crash: Ruby [BUG] SEGV at 0x8 on rgss thread
  <- Piglet <- TilemapVXPrivate::rebuildBuffers <- ScreenScene::composite <- Graphics.transition
  (symbolize: eboot base 0x400000, llvm-symbolizer --no-inlines). glBufferSubData(size 0, NULL) on a
  VBO with no storage (empty first map, 0 ground quads) - a no-op in GL, segfault in Piglet.
- Patch 0010: GenericBO::uploadSubData skips size 0; TilemapVX ground draw skipped at 0 quads.
  Packaged 19:34. 
- Run 9: GAME RUNS in-game (New Game OK); user reports occasional hitches; nothing in klog.
  package/scripts/ps4_hitch.rb (TEMPORARY preload): logs frames > 50 ms with GC ms/runs/major +
  600-frame summary (fps, worst, GC totals, heap). Packaged 19:45. 
- Run 10: hitches are NOT GC (0-1 ms GC in almost all slow frames): one-off 50-1000 ms frames in
  certain map spots (first-time asset/map loads, then cached) + stretches of ~31-35 fps in some
  areas. Heap ~9-10M live slots, minor GCs 30-150 ms, rare. 60 fps elsewhere.
  Battle crash: some Ruby exception (unknown) -> WF-RGSS MessageBox.fatalerror -> our win32_wrap set
  @called on a FROZEN Win32API -> FrozenError hid the real error. "[PIG]E-glBufferData - Invalid
  buffer!" logged just before (investigate). Real error should be in /data/mkxp-z/game/errors.txt.
- Fixes: win32_wrap logs once per dll:func in a class hash (no ivar); package/scripts/ps4_errlog.rb
  (postloadScript) logs [fatal] class/message/backtrace before MessageBox.fatalerror; ps4_hitch.rb
  also logs [load] bitmap/audio/load_data >= 15 ms. Packaged 20:03. 
- errors.txt (FTP download, user OK'd): Errno::ENOENT "tmp" in Cache.create_large_bitmap (script 146
  ベース/Module:1120): for bitmaps > 4M px the game writes a blank PNG "tmp" into the game dir and
  loads it with Bitmap.new; mkxp-z's path cache (built at startup) doesn't know runtime-created files.
- Patch 0011: FileSystem::openRead falls back to PHYSFS_enumerate (case-sensitive) when the path
  cache has no match. Packaged 20:05. 
- Run 11: BigGame PLAYABLE - battles, scenes, maps work (user confirmed). No errors (one
  harmless "[PIG]E-glBufferData - Invalid buffer!"). Mostly 60 fps, some stretches 41-50 fps.
  Remaining hitches = first-time loads: se_play 100-540 ms per new SE even for 5 KB .ogg
  (Cursor2 124 ms, mon_syasei 537 ms) - suspiciously slow, investigate SE decode path; bitmaps
  40-250 ms (Iconset 247). Startup: load_data DataEx.rvdata2 (109 MB) 31.6 s (mkxp-z already reads
  the whole file, so it's Marshal.load + GC: ~16 s GC, 23 majors during startup).
- Patch 0012: ps4.cpp sets RUBY_GC_HEAP_INIT_SLOTS=4M, OLDOBJECT_LIMIT_FACTOR=4, malloc limits
  64M/256M, oldmalloc 128M/512M (setenv overwrite=0; read by ruby_options). SoundEmitter logs
  "SE load:" lookup/new/decode/upload ms for loads >= 15 ms. Packaged 20:31.
- Run 12: user: sound fine, fewer hitches, D-pad + stick move. GC tuning: startup 85 GCs/23 major/
  16.0 s -> 15/6/9.6 s. DataEx still 31.2 s (so mostly Marshal.load itself, not GC). SE first loads:
  Sound_NewSample 64-317 ms + DecodeAll 15-284 ms, upload ~0, lookup ~10-20 ms; scales with file
  size -> unbuffered PhysFS reads (stb_vorbis reads bytes; one kernel read each).
- Patch 0013: initReadOps calls PHYSFS_setBuffer(64 KB) for every opened file. ps4_hitch.rb [load]
  data lines now include GC ms. Packaged 20:47 (never run; superseded).
- Allocator audit (user asked): eboot malloc/free/calloc/realloc/memalign/posix_memalign -> PS4 musl
  wrappers -> sceLibcMspace; C++ new/delete -> malloc/free; aligned_alloc not linked (would go to
  __memalign -> mspace; musl memalign.c is #ifndef PS4_FLEXIBLE_MEMORY). musl lite_malloc
  (__simple_malloc/__expand_heap) is linked but dead (weak malloc/calloc lose, 0 callers). ONLY bug:
  musl malloc_usable_size.c unported (reads musl chunk header). No other lib references it.
  -> compat/malloc_usable_size.c: resolves sceLibcMspaceMallocUsableSize at runtime (PacBrew's
  SceLibcInternal stub lacks it) via module list + sceKernelDlsym; ps4.cpp logs a self-check.
- Patch 0014: GL check wrappers (BufferData/BufferSubData log when no live buffer bound, with caller
  address; DeleteBuffers logs deleting a bound buffer) - for "[PIG] Invalid buffer". Diagnostic.
- Patch 0015: ISeq cache: each script section compiled once, to_binary -> /data/mkxp-z/cache/<game
  folder>/<idx>-<crc32>-<size>.iseq, load_from_binary later (bad file -> recompile;
  /data/mkxp-z/no-iseq-cache disables). Tested on PC (host Ruby 3.1): same semantics as eval (top-level
  defs, reopen/alias, constants, self=main, __FILE__, SyntaxError). PC bench: 210 SkillWords compile
  1699 ms vs load 111 ms; 208 Present 685 vs 30 ms. Summary "[iseq] ..." at rgss_main start.
- User follow-up: cache folder now /data/mkxp-z/cache/<game>/<RUBY_VERSION>p<PATCHLEVEL>-<git hash>-
  <compile date/time of binding-mri.cpp>/ (other subfolders + old flat files removed at boot);
  writes = tmp file + flush + fsync + rename. Retested on PC. Patch 0015 amended.
- Cleanup safety audit (user asked): found holes - gameFolder ending in ".." -> cache/.. = /data/mkxp-z
  would have been wiped; "." -> whole cache root; rm_rf followed dir symlinks; no containment check.
  Fixed: C maps "", all-dots, '/', '\\', control bytes -> "game"/"_" (UTF-8 kept); Ruby setup refuses
  unless dir == /data/mkxp-z/cache/<plain name> (expand_path checked); rm_rf(base, path) refuses
  anything not strictly inside base, uses lstat (symlinks removed as links, never followed);
  symlinked version folder replaced by a real one. Hostile-case tests on PC all pass (decoy game/
  save/outside files survive). Patch 0015 amended.
- Packaged 21:03. Superseded by 21:18 package. Run 13 done (see below) (1st fills cache, 2nd uses it).
- Decision (user): DataEx 31 s - measure GC share first; if GC isn't the bulk, skip the mimalloc
  swap for now (one-time ~30 s load is acceptable).
- mimalloc idea (only if GC is NOT the bulk... see decision below): musl reserves ~2.5 GB flexible
  memory for the mspace up front -> mimalloc needs mi_manage_os_memory on a region or replace the wrapper.

## Session 5 (cont.): run 13 (21:18 build), klog-game.txt restarted at 21:28
- malloc self-check OK (usable == requested). ISeq cache filled (315 compiled, 18.6 s).
- DataEx 29.2 s, GC 3.6 s (12%) -> per user decision: NO mimalloc swap for now.
- "[PIG] Invalid buffer" x4, but the patch-0014 checks logged nothing: bound buffer is a live
  buffer by glIsBuffer at every upload -> not a deleted/unbound buffer; Piglet means something else.
- CRASH entering a battle: abort() in libSceLibcInternal (sceLibcMspaceRealloc) <- objspace_xrealloc
  <- vm_ccs_push <- rb_vm_search_method_slowpath. ptr 0x200000020 = first block of the mspace,
  rcx "XXXx" ascii -> ccs memory freed and reused = use-after-free. Came right after the FIRST
  IN-GAME MAJOR GC ever seen (runs 10-12 had majors only at boot). Suspect a Ruby 3.1.3 GC bug
  (e.g. Bug #19880 missing write barrier in iseq insn list, backported to ruby_3_1 2023-10 after
  3.1.3) - unproven. Stack bounds/mmap checked: look fine (heap pages via mmap, 64 KB aligned).
- Step 1: ps4_hitch.rb: /data/mkxp-z/debug-gc-stress -> GC.start(full) every 120 frames. Flag file
  uploaded via FTP. Packaged 21:38 (eboot unchanged). Run 14 pending: play until crash (or ~10 min).
- Step 2 (if confirmed): Ruby 3.1.3 -> 3.1.7 (mkxp-z wrap overlay has a regenerated configure for
  3.1.3: needs checking), retest with the stress flag. REMOVE the flag file afterwards.
- /data/mkxp-z also holds the game's save dirs ("もんむす・くえすと！ＲＰＧ", "mkxp-z", ...) - never touch.
- Run 14 (21:38, stress = forced FULL GC every 120 frames): ~250 full GCs incl. battles, NO crash,
  clean exit. Cache boot: scripts done at 20.0 s (was 40.9), 315 sections from cache in 2.3 s, 210
  SkillWords 4.7 s (was 18). DataEx 32.6 s (GC 7.7 s). A full GC costs ~1.6 s with this heap.
- Analysis: full GCs mark everything -> hide missing-write-barrier bugs; the crash run was the FIRST
  boot (compile path), run 14 loaded from cache. Bug #19880 fix (ruby_3_1 e031eff, after 3.1.4, so
  3.1.5+) adds write barriers in compile.c new_insn_core for operands incl. TS_CALLDATA (ci) - ci is
  what rb_vm_search_method_slowpath/vm_ccs_push use. Not reproduced on PC (host 3.1.3, GC.stress=1,
  OLDOBJECT_LIMIT_FACTOR=0, disasm compare vs reference: identical) - upstream repro needs a
  RUBY_DEBUG_ENV build. Applied anyway (35 lines, compile.c only, applies cleanly):
  patches/ruby-3.1-ps4-0001-bug19880-iseq-insn-write-barrier.patch; Ruby rebuilt; new_insn_core now
  calls rb_gc_writebarrier (checked in eboot).
- Patch 0016: cache folder name starts with "rbgen2-" (bump on any Ruby build change without a
  version change) so bytecode from the old compiler is never reused.
- Stress switch now = forced MINOR GC every 30 frames (still /data/mkxp-z/debug-gc-stress, present).
  Packaged 22:03. Run 15 pending: first boot (recompile, ~40 s) + play, then reboot + play.
- Option if crashes continue: full Ruby 3.1.7 upgrade (mkxp-z overlay configure is for 3.1.3).
- Run 15 (22:03, 1st boot = compile, minor-GC stress): ~240 minor GCs, battles OK, then crafting:
  [fatal] TypeError "wrong argument type Integer (expected Array)" at 158:画面/合成屋:580
  `@popup_confirm_window.select(0)`: Window_TitleSelectable forwards via method_missing; Kernel#select is
  private so obj.select must go to method_missing - on PS4 Kernel#select was CALLED (method cache
  corruption). Host Ruby 3.1.3 handles the same pattern correctly (tested). Cache boot after it: short,
  clean exit(0); then SceShellUI (system UI) crashed in DefocusFromGameLayer on app close - Sony's.
- Downloaded the whole PS4 cache (user OK'd, read-only, 315 files) to the scratchpad; loaded each on
  host Ruby (platform tag patched) and diffed disasm vs a clean host compile: ALL 315 IDENTICAL (incl.
  208/210). => compiled bytecode is clean; corruption is at RUNTIME in method call caches. #19880 was not it.
- Full-GC stress: clean; minor-GC stress / natural minors: corruption -> suspect runtime write-barrier
  miss or heap corruption (desktop mkxp-z on 3.1.3 is stable -> likely PS4-specific).
- This build: stress switch also runs GC.verify_internal_consistency every 300 frames (prints
  "WB miss (O->Y) parent -> child" / bad child refs on stderr -> klog, then [BUG]). Startup calloc
  zero-fill self-check (patch 0017). Packaged 22:15. Run 16 pending. Loader recompiled -> cache rebuilds.
- Run 16 (22:15, compile boot, minor stress + GC.verify_internal_consistency every 300 frames = 9.5-13 s
  each -> unplayable; flag file DELETED via FTP afterwards). calloc self-check: all zeroed. 11+ heap
  checks OK (no WB misses / bad refs). Crafting -> SAME TypeError at 158:580 select. Deterministic ->
  not random heap corruption. PC: eval vs ISeq#eval visibility identical (tested); Kernel alias pattern
  fine; game Patch/Patch.rb harmless; no public select in mkxp-z/patches/scripts.
- package/scripts/ps4_visdiag.rb (TEMPORARY; first preload + postload): logs Kernel/Object select
  visibility, plain-object o.select/puts/format/open/sleep with method_missing, Window_PopupConfirm
  select owner/visibility + ancestors. Packaged 22:28 (eboot unchanged, cache stays). Run 17 pending:
  boot, craft once. If needed next: same with /data/mkxp-z/no-iseq-cache (plain eval path).
- Logging tool for other players (user offered): planned after this bug - /data/mkxp-z/logs/latest.log
  + previous sessions, same content as klog + native crash backtrace.
