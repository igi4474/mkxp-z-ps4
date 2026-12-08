#!/usr/bin/env bash
# Packs the mkxp-z eboot.bin (from build-mkxp.sh) into a PS4 package.
# Package folder: ~/ps4/out/MkxpZ (eboot.bin, mkxp.json, sce_module/, sce_sys/), then app.gp4 + .pkg.
# usage: [FLAVOR=clean|dev] make-pkg.sh [output-dir for the .pkg]   (default ~/ps4/out/pkg)
#   clean (default): what players get. mkxp.json, package/scripts, package/picker.
#   dev: + diagnostics: mkxp.dev.json, package/dev-scripts, tools/private-mm-test.rb, /app0/ps4-dev
#        (turns on the C++ probes). Own title ID, so both can be installed side by side.
set -euo pipefail

HERE="$(cd "$(dirname "$0")/.." && pwd)"
SRC="${SRC:-$HOME/ps4/src}"
BUILD="${BUILD:-$SRC/mkxp-z/build-ps4}"
OO="${OPENORBIS:-/opt/pacbrew/ps4/openorbis}"
PKGTOOL="$HOME/ps4/tools/pkgtool/PkgTool.Core"
SAMPLE="$SRC/oo/samples/piglet"          # OpenOrbis sample: sce_module stubs + about/right.sprx
FLAVOR="${FLAVOR:-clean}"
case "$FLAVOR" in clean|dev) ;; *) echo "FLAVOR must be clean or dev"; exit 1 ;; esac
OUT="${OUT:-$HOME/ps4/out/MkxpZ-$FLAVOR}"
PKGOUT="${1:-$HOME/ps4/out/pkg}"

if [ "$FLAVOR" = dev ]; then
  TITLE="mkxp-z dev"
  TITLE_ID="MKXZ00002"
  CONTENT_ID="IV0001-${TITLE_ID}_00-MKXPZPS4DEV00000"
else
  TITLE="mkxp-z"
  TITLE_ID="MKXZ00001"
  CONTENT_ID="IV0001-${TITLE_ID}_00-MKXPZPS400000000"
fi
VERSION="01.00"
export DOTNET_SYSTEM_GLOBALIZATION_INVARIANT=1

rm -rf "$OUT" && mkdir -p "$OUT/sce_sys/about" "$OUT/sce_module"
cp "$BUILD/eboot.bin" "$OUT/eboot.bin"
cp -r "$HERE/package/scripts" "$OUT/scripts"
cp -r "$HERE/package/picker" "$OUT/picker"
# CJK-capable font for the picker (Japanese game titles): mkxp-z's own WenQuanYi Micro Hei
# (Apache-2.0 / GPL-3.0 with font exception); mkxp-z loads fonts from <gameFolder>/Fonts/.
mkdir -p "$OUT/picker/Fonts"
cp "$SRC/mkxp-z/assets/wqymicrohei.ttf" "$OUT/picker/Fonts/"
if [ "$FLAVOR" = dev ]; then
  cp "$HERE/package/mkxp.dev.json" "$OUT/mkxp.json"
  cp "$HERE"/package/dev-scripts/*.rb "$HERE/tools/private-mm-test.rb" "$OUT/scripts/"
  echo "mkxp-z PS4 dev package: diagnostics on" > "$OUT/ps4-dev"
else
  cp "$HERE/package/mkxp.json" "$OUT/mkxp.json"
fi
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
