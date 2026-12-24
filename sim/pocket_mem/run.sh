#!/bin/sh
# Verilator test of the Pocket external memories.
set -e
cd "$(dirname "$0")"
C=../../pocket/src/fpga/core
verilator --binary --timing -j 2 -Wno-fatal --top-module tb -Mdir obj_dir tb.sv "$C/ikari_memory.sv" "$C/pocket_sdram.sv" > build.log 2>&1 || { cat build.log; exit 1; }
./obj_dir/Vtb
