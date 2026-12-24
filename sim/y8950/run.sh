#!/bin/sh
# Uso: ./run.sh <ruta a ymfm/src>   (https://github.com/aaronsgiles/ymfm)
set -e
cd "$(dirname "$0")"
Y=$(realpath "$1")
verilator --cc --exe --build -j 0 -Wno-fatal -GSHIFT=11 -I../../rtl/ym3526 -I../../rtl/y8950 \
  --top-module y8950 ../../rtl/y8950/y8950.sv ../../rtl/y8950/y8950_adpcm.sv tb.cpp \
  "$Y/ymfm_opl.cpp" "$Y/ymfm_adpcm.cpp" "$Y/ymfm_misc.cpp" "$Y/ymfm_ssg.cpp" "$Y/ymfm_pcm.cpp" -CFLAGS "-I$Y -O2"
./obj_dir/Vy8950
