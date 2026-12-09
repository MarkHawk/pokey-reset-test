#!/bin/sh
# build.sh: rebuild dist/pokeyreset.xex and dist/pokeyreset.atr, then check the timing.
# Needs ca65 and ld65 (cc65 2.18 or later) and Python 3. CC65_BIN can name the folder holding them.
set -eu
cd "$(dirname "$0")"
B=${CC65_BIN:+$CC65_BIN/}
mkdir -p build dist docs
python3 tools/timing.py gen src/timing.inc
${B}ca65 -g -I src -l build/pokeyreset.lst -o build/pokeyreset.o src/pokeyreset.s
${B}ld65 -C src/xex.cfg -Ln build/pokeyreset.lbl -m build/pokeyreset.map -o dist/pokeyreset.xex build/pokeyreset.o
${B}ld65 -C src/boot.cfg -o build/pokeyreset.boot build/pokeyreset.o
python3 tools/mkatr.py build/pokeyreset.boot dist/pokeyreset.atr
python3 tools/timing.py check dist/pokeyreset.xex build/pokeyreset.lbl docs/TIMING.md
sha256sum dist/pokeyreset.xex dist/pokeyreset.atr
