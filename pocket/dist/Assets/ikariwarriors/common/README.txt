One .rom file per game goes in this folder: ikari.rom, ikarijp.rom,
victroad.rom and dogosoke.rom. Build them from your own MAME sets with

    python3 pocket/tools/make_rom.py <folder with the zips> -o <SD card root>

(the script is in the core repository and follows the .mra files of releases/;
the "mra" tool gives the same result). No ROMs are distributed.

The Analogizer settings are read from Assets/analogizer/common/analogizer.bin.
