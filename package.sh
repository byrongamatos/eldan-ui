#!/bin/bash
# Build dist/EldanUI-<version>.zip: every EldanUI* addon folder, the README and the LICENSE, ready to unzip
# into WildStar's Addons folder. The version is the one in EldanUI/toc.xml.
set -euo pipefail
cd "$(dirname "$(readlink -f "$0")")"
lua5.1 tests/run.lua
v=$(grep -o 'Version="[^"]*"' EldanUI/toc.xml | head -1 | cut -d'"' -f2)
mkdir -p dist && rm -f "dist/EldanUI-$v.zip"
zip -qr -X "dist/EldanUI-$v.zip" EldanUI*/ README.md LICENSE -x '*/.*'
echo "dist/EldanUI-$v.zip"
