# Debug helpers (session 5)

Run with the host Ruby (`~/ps4/tools/hostruby/bin/ruby`, same 3.1.3 as the PS4) and `python3 -I`.
Never copy game data (extracted scripts, caches) into this repo - keep them in a scratch dir.

- `rgss-scripts-extract.py <Scripts.rvdata2> <outdir>`: minimal Marshal reader; writes
  `src_NNN.rb` per section + `manifest.json` (index, name, crc32, size) - same crc/size as the PS4
  ISeq cache file names (`NNN-crc-size.iseq`).
- `iseq-cache-compare.rb <dir> [maxsize] [ids]`: expects `<dir>/cmp/manifest.json` and
  `<dir>/ps4cache/*.iseq` (downloaded from /data/mkxp-z/cache/<game>/<ver>/ over FTP). Patches the
  platform tag (x86_64-freebsd12 -> host) in place, load_from_binary, and diffs disasm against a
  clean host compile. Session 5: all 315 BigGame sections identical (bytecode is not corrupted).
- `method-missing-private-test.rb`: private Kernel#select + method_missing forwarding pattern
  (BigGame Window_TitleSelectable); stock 3.1.3 always reaches method_missing.
- `eval-visibility-test.rb`: Kernel#eval vs ISeq#eval top-level def visibility (identical).
- `iseq-cache-cleanup-hostile-test.rb`: hostile-path tests for the cache cleanup; needs the helper
  extracted from binding-mri.cpp (see the python snippet in session 5 / STATUS) as helper.rb.
