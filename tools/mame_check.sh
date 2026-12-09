#!/bin/sh
# mame_check.sh SYSTEM OUTDIR: boot dist/pokeyreset.atr in MAME (a800 or a800xl), unthrottled,
# and save the result screens (OUTDIR/snap), the sweep (OUTDIR/sweep.txt) and the Battlezone
# triples (OUTDIR/bz.txt). The Atari BIOS ROMs are yours to supply: set ATARI_ROMS to their folder.
set -eu
here=$(cd "$(dirname "$0")/.." && pwd)
sys=${1:?a800 or a800xl}; out=${2:?output folder}
mkdir -p "$out"; out=$(cd "$out" && pwd)
export PRT_OUT="$out" PRT_LBL="$here/build/pokeyreset.lbl"
cd "$out"
mame "$sys" -rompath "${ATARI_ROMS:?set ATARI_ROMS to the folder holding your own $sys.zip}" \
  -flop1 "$here/dist/pokeyreset.atr" -video none -sound none -nothrottle -skip_gameinfo \
  -cfg_directory "$out/cfg" -nvram_directory "$out/nvram" -snapshot_directory "$out/snap" \
  -seconds_to_run 1500 -autoboot_script "$here/tools/mame_check.lua" >"$out/mame.log" 2>&1
