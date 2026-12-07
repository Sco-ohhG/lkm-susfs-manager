#!/bin/sh
# 打包 module/ 为 dist/susfs_manager-v<version>.zip
set -eu
cd "$(dirname "$0")/.."
VER=$(sed -n 's/^version=//p' module/module.prop | head -1)
ID=$(sed -n 's/^id=//p' module/module.prop | head -1)
mkdir -p dist
OUT="dist/${ID}-v${VER}.zip"
rm -f "$OUT"
(cd module && zip -qr "../$OUT" .)
echo "packed: $OUT"
