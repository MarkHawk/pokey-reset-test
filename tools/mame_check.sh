#!/bin/sh
# mame_check.sh SYSTEM OUTDIR [MODE] [extra MAME options]: boot dist/pokeyreset.atr in MAME
# (a800, a800xl, a800xlp, a400 ...), unthrottled, and save the screens (OUTDIR/snap) and the
# data (OUTDIR/*.txt). MODE is "full" (with the deep scan; about 12 emulated minutes) or
# "verdict". The Atari BIOS ROMs are yours to supply: set ATARI_ROMS to their folder.
# ATR can name another disk image (for example a test build).
set -eu
here=$(cd "$(dirname "$0")/.." && pwd)
sys=${1:?system, for example a800xl}; out=${2:?output folder}; mode=${3:-full}
shift 2; [ $# -gt 0 ] && shift
mkdir -p "$out"; out=$(cd "$out" && pwd)
export PRT_OUT="$out" PRT_LBL="${LBL:-$here/build/pokeyreset.lbl}" PRT_MODE="$mode"
cd "$out"
dbg=""; [ "$mode" = reset ] && dbg="-debug -debugger none"   # reset mode jumps from a breakpoint
mame "$sys" $dbg -rompath "${ATARI_ROMS:?set ATARI_ROMS to the folder holding your own $sys.zip}" \
  -flop1 "${ATR:-$here/dist/pokeyreset.atr}" -video none -sound none -nothrottle -skip_gameinfo \
  -cfg_directory "$out/cfg" -nvram_directory "$out/nvram" -snapshot_directory "$out/snap" \
  -seconds_to_run 1500 -autoboot_script "$here/tools/mame_check.lua" "$@" >"$out/mame.log" 2>&1
