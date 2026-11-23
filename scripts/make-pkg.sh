#!/usr/bin/env bash
# Packs the mkxp-z eboot.bin (from build-mkxp.sh) into a PS4 package.
# Package folder: ~/ps4/out/MkxpZ (eboot.bin, mkxp.json, sce_module/, sce_sys/), then app.gp4 + .pkg.
# usage: make-pkg.sh [output-dir for the .pkg]   (default ~/ps4/out/pkg)
set -euo pipefail

HERE="$(cd "$(dirname "$0")/.." && pwd)"
SRC="${SRC:-$HOME/ps4/src}"
BUILD="${BUILD:-$SRC/mkxp-z/build-ps4}"
OO="${OPENORBIS:-/opt/pacbrew/ps4/openorbis}"
PKGTOOL="$HOME/ps4/tools/pkgtool/PkgTool.Core"
SAMPLE="$SRC/oo/samples/piglet"          # OpenOrbis sample: sce_module stubs + about/right.sprx
OUT="${OUT:-$HOME/ps4/out/MkxpZ}"
PKGOUT="${1:-$HOME/ps4/out/pkg}"

TITLE="mkxp-z"
TITLE_ID="MKXZ00001"
VERSION="01.00"
CONTENT_ID="IV0001-${TITLE_ID}_00-MKXPZPS400000000"
export DOTNET_SYSTEM_GLOBALIZATION_INVARIANT=1

rm -rf "$OUT" && mkdir -p "$OUT/sce_sys/about" "$OUT/sce_module"
cp "$BUILD/eboot.bin" "$OUT/eboot.bin"
cp "$HERE/package/mkxp.json" "$OUT/mkxp.json"
cp -r "$HERE/package/scripts" "$OUT/scripts"
cp "$SAMPLE/sce_module/libc.prx" "$SAMPLE/sce_module/libSceFios2.prx" "$OUT/sce_module/"
cp "$SAMPLE/sce_sys/about/right.sprx" "$OUT/sce_sys/about/"
python3 "$HERE/scripts/png2x.py" "$SRC/mkxp-z/assets/icon.png" "$OUT/sce_sys/icon0.png"

sfo="$OUT/sce_sys/param.sfo"
"$PKGTOOL" sfo_new "$sfo"
set_sfo() { "$PKGTOOL" sfo_setentry "$sfo" "$1" --type "$2" --maxsize "$3" --value "$4"; }
set_sfo APP_TYPE Integer 4 1
set_sfo APP_VER Utf8 8 "$VERSION"
set_sfo ATTRIBUTE Integer 4 0
set_sfo CATEGORY Utf8 4 gde
set_sfo CONTENT_ID Utf8 48 "$CONTENT_ID"
set_sfo DOWNLOAD_DATA_SIZE Integer 4 0
set_sfo FORMAT Utf8 4 obs
set_sfo SYSTEM_VER Integer 4 1020
set_sfo TITLE Utf8 128 "$TITLE"
set_sfo TITLE_ID Utf8 12 "$TITLE_ID"
set_sfo VERSION Utf8 8 "$VERSION"

(cd "$OUT" && "$OO/bin/create-gp4" -out app.gp4 --content-id "$CONTENT_ID" --path . > /dev/null)
"$HOME/ps4/tools/pack-pkg.sh" "$OUT" "$PKGOUT" > /dev/null
ls -la "$PKGOUT/$CONTENT_ID.pkg"
