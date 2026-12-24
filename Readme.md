# SNK Ikari Warriors / Victory Road (beta):
![Ikari Warriors](/docs/ikaria-warriors-flyer.jpg)
![Victory Road](/docs/victory_road.pjg.jpg)

Ikari Warriors and Victory Road are run and gun vertical shooters developed by SNK in 1986. Victory Road is the sequel to Ikari Warriors.
The game was released at the time when there were many Commando clones on the market. What made Ikari Warriors instantly distinct, were rotary joysticks and the allowing simultaneous play by two people.

Ikari Warriors involves Ralf Jones and Clark Steel (known outside Japan as Paul and Vince in the Ikari series) battling through hordes of enemies. According to designer Keiko Iju, the game was inspired by the then-popular Rambo films and takes its name from the Japanese title of Rambo: First Blood Part II (Rambo: Ikari no Dasshutsu or "The Angry Escape").
Follow any core updates and news on my Twitter acount [@RndMnkIII](https://twitter.com/RndMnkIII). this project is a hobby but it requires investing in arcade game boards and specific tools, so any donation is welcome: [https://ko-fi.com/rndmnkiii](https://ko-fi.com/rndmnkiii).

## About
This core as beta release will be published as independet core. Finally will be unified with the SNK Triple Z80 Core. For a list of games intended to work with the SNK Triple Z80 Core see:
[https://github.com/mamedev/mame/blob/master/src/mame/drivers/snk.cpp](https://github.com/mamedev/mame/blob/master/src/mame/drivers/snk.cpp).  

## Authorship
The recreation of the Ikari Warriors arcade hardware in this repository is **100% the original development of @RndMnkIII** (Francisco Javier Fuentes Moreno), with two exceptions that are not covered by that statement:
* The Yamaha MSX-AUDIO chip (Y8950, with its ADPCM) used by Victory Road: `rtl/y8950/`. Its FM part is JTOPL by Jose Tejada.
* The adaptation to the Analogue Pocket and Analogizer: `pocket/`.

Both were developed by **Claude** (Anthropic's AI model), under the direction of @RndMnkIII. The Analogizer adapter and its original modules are the work of @RndMnkIII.

The reusable third-party components used by the project (Z80 CPU, OPL sound core, parts of the TTL library, framework modules) belong to their respective authors, listed in [Third party cores](#third-party-cores) and in the header of each source file.

## Third party cores
* Based on [https://github.com/antoniovillena/MiSTer_DB9/blob/master/Cores/AtariST_MiSTer/sys/joydb15.v](joydb15.v) by Aitor Pelaez (NeuroRulez).
* Daniel Wallner T80 core [jesus@opencores.org](https://opencores.org/projects/t80).
* JTOPL FPGA Clone of Yamaha OPL hardware by Jose Tejada, @topapate [(https://github.com/jotego/jtopl)](https://github.com/jotego/jtopl).
* Based on Tim Rudy 7400 TTL library [https://github.com/TimRudy/ice-chips-verilog](https://github.com/TimRudy/ice-chips-verilog).
* `pause.v` by Jim Gregory, `rom_loader.sv` by Kitrinx and `sdram.sv` by Sorgelig (MiSTer), and the MiSTer framework in `sys/`.
* Analogue Pocket: Analogue Pocket Framework (APF) by Analogue; `data_loader.sv`, `sound_i2s.sv` and `sync_fifo.sv` by Adam Gastineau (agg23). The Analogizer modules credit their authors in their headers.

## Instructions:
Two players can participate in this game simultaneously. Ikari Warriors/Victory Road use rotary joysticks: those which could be rotated in addition to being pushed in eight directions. The game also featured two buttons, one for the standard gun and another for lobbing grenades. It allowed two players to play cooperatively, side by side and to use vehicles (tank).
Apart from the standard MiSTer game controller support there is also there is SNAC support for:
* DB15 arcade controls (tested with the Splitter for official MiSTer by Antonio Villena. See: https://www.antoniovillena.es/store/product/splitter-for-official-mister/).
* Native adapter for SNK LS-30 joystick. This is a D.I.Y development of the author of the core and is commented on in a separate project. See: https://github.com/RndMnkIII/SNK_LS-30_Rotary_Joystick_SNAC_adapter. You can build a alternative one if you already have some DB15 SNAC adapter as the Antonio Villena Splitter seen before.
You can change the settings in the Core Menu: 
* SNAC > DB15 Devices: Off,OnlyP1,OnlyP2,P1&P2 (fixed controls: button A: rotate left, button B: fire, button C: grenade, button D: rotate right).
* SNAC > Native LS-30 Adapter: Off,OnlyP1,OnlyP2,P1&P2 (maps over buttons F,E,D,C of a DB15 interface the LS-30 rotary four wire data, button A: fire, button B: grenade).

Alternatively, you can wire this adapter if you already are using a DB15 SNAC adapter as the Official Mister Splitter by Antonio Villena and you don't want to build my native adapter design MCU based:
![gamepad buttons](/docs/ls30_to_db15_adapter2.png)


## Analogue Pocket (with Analogizer support)
Core **RndMnkIII.IkariWarriors**, version 1.0. Status: it builds and meets timing, but it has not been tested on hardware yet.

### Installation
1. Get the package: the `IkariWarriors-Pocket` artifact of the latest successful "Build Analogue Pocket core" run in the Actions tab (or a release, once published).
2. Unzip the inner `IkariWarriors-Pocket-*.zip` onto the root of the SD card.
3. Build the ROM files from your own MAME sets (Python 3, run from a copy of this repository). No ROMs are distributed.

```
python3 pocket/tools/make_rom.py <folder with the MAME zips> -o <SD card root>
```

This writes `ikari.rom`, `ikarijp.rom`, `victroad.rom` and `dogosoke.rom` (those whose zips are found) to `Assets/ikariwarriors/common/`. When the core starts, pick the game.

### Controls
| Action | Pocket / Dock pad | Keyboard P1 | Keyboard P2 |
|---|---|---|---|
| Move | D-pad | Arrows | R, F, D, G (up, down, left, right) |
| Shot | A | Left Ctrl | A |
| Grenade | B | Left Alt | S |
| Rotate left / right | L / R | Z / X | Q / W |
| Start | Start | 1 | 2 |
| Coin | Select | 5 | 6 |

The keyboard is a PS/2 keyboard on the Analogizer SNAC port. When it is used together with a NES or SNES pad, the pad is always player 2 and the P2 keys work too.

### Core menu
* **Rotary speed**: speed of the emulated rotary joystick.
* **Game speed**: NTSC 59.94 Hz (default) or native 61.47 Hz. Changing it restarts the game. The native rate is slightly above the range documented by Analogue (about 47 to 61 Hz), and its analog output is not strictly NTSC.
* **Analog rotate**: Off, 90 CW or 90 CCW. Affects the Analogizer output only.
* **Rotated YPbPr**: 480i or 480p.
* **SNAC pads**: player assignment of the SNAC controllers, or as set in `analogizer.bin`.
* **DIP** switches of the arcade board.

### Analogizer
Settings are read from `Assets/analogizer/common/analogizer.bin`.

**Screen rotation only works in the RGBS, YPbPr and SVGA scandoubler modes.** With RGsB and Y/C the picture is never rotated.

![Video modes and screen rotation](docs/pocket_video_modes.png)

* Video without rotation (native): RGBS 240p, RGsB, Y/C and SVGA scandoubler (31 kHz).
* Video with rotation: RGBS 480i, YPbPr 480i or 480p, and SVGA 640x480.
* Controllers (two players at most): PSX, N64, NES/SNES, DB15, and PS/2 keyboard.

## Manual installation (MiSTer)
Rename the Arcade-IkariWarriors_XXXXXXXX.rbf file to IkariWarriors_XXXXXXXX.rbf and copy to the SD Card to the folder  /media/fat/_Arcade/cores and the .MRA files to /media/fat/_Arcade.

The required ROM files follow the MAME naming conventions (check inside MRA for this). Is the user responsability to be installed in the following folder:
/media/fat/_Arcade/mame/<mame rom>.zip

## Acknowledgments
* To all Ko-fi contributors for supporting this project: __@bdlou__, __Peter Bray__, __Nat__, __Funkycochise__, __David__, __Kevin Coleman__, __Denymetanol__, __Schermobianco__, __TontonKaloun__, __Wark91__, __Dan__, __Beaps__, __Todd Gill__, __John Stringer__, __Moi__, __Olivier Krumm__, __Raymond Bielun__.
* Thanks to __@antoniovillena__ and __@NeuroRulez__ for their help and patience with SNAC support for DB15.
* Thanks to __@Salamander329__ for his MiSTer LED screen artworks, gives a more special arcade touch to MiSTer.
* __@FCochise__ for helping with the rom settings of MRA files.
* __@alanswx__ for helping me with some technical aspects related to the use of the MiSTer framework.
* And all those who with their comments and shows of support have encouraged me to continue with this project.


