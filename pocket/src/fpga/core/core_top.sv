// SPDX-License-Identifier: GPL-3.0-or-later
// IkariWarriors for Analogue Pocket - core top level
// Author: @RndMnkIII
//
// Ikari Warriors / Victory Road (SNK, 1986). The game board is rtl/IkariWarriorsCore.sv,
// shared with the MiSTer version; this file and the ones beside it hold what is specific
// to the Pocket.
//
// CLOCKS
//   clk_core      53.6 or 52.26 MHz game board ("Game speed": 61.47 or 59.94 Hz)
//   clk_sdram    2 x clk_core, pocket_sdram
//   clk_sdram_ps 2 x clk_core, 180 deg, forwarded to dram_clk
//   clk_vid      clk_core / 8, APF video bus (and 90 deg for the video DDR)
//   clk_74a      74.25 MHz  APF bridge, pads, I2S
//
// BRIDGE MAP
//   0x00000000-   ROM image (data slot 1)
//   0xF0000000    game id (instance JSON): 05 ikari, 06 ikarijp, 10h victroad, 11h dogosoke
//   0xF1000000-   DIP switches and options (interact.json); F1000008 analog rotation,
//                 F100000C rotated YPbPr 480i / 480p, F1000038 SNAC pad players,
//                 F100003C game speed
//   0xF7000000-   Analogizer settings (analogizer.bin)
//   0xF8000000-   APF command bridge

`default_nettype none

module core_top (

//
// physical connections
//

///////////////////////////////////////////////////
// clock inputs 74.25mhz. not phase aligned, so treat these domains as asynchronous

input   wire            clk_74a, // mainclk1
input   wire            clk_74b, // mainclk1

///////////////////////////////////////////////////
// cartridge interface
// switches between 3.3v and 5v mechanically
// output enable for multibit translators controlled by pic32

// GBA AD[15:8]
inout   wire    [7:0]   cart_tran_bank2,
output  wire            cart_tran_bank2_dir,

// GBA AD[7:0]
inout   wire    [7:0]   cart_tran_bank3,
output  wire            cart_tran_bank3_dir,

// GBA A[23:16]
inout   wire    [7:0]   cart_tran_bank1,
output  wire            cart_tran_bank1_dir,

// GBA [7] PHI#
// GBA [6] WR#
// GBA [5] RD#
// GBA [4] CS1#/CS#
//     [3:0] unwired
inout   wire    [7:4]   cart_tran_bank0,
output  wire            cart_tran_bank0_dir,

// GBA CS2#/RES#
inout   wire            cart_tran_pin30,
output  wire            cart_tran_pin30_dir,
// when GBC cart is inserted, this signal when low or weak will pull GBC /RES low with a special circuit
// the goal is that when unconfigured, the FPGA weak pullups won't interfere.
// thus, if GBC cart is inserted, FPGA must drive this high in order to let the level translators
// and general IO drive this pin.
output  wire            cart_pin30_pwroff_reset,

// GBA IRQ/DRQ
inout   wire            cart_tran_pin31,
output  wire            cart_tran_pin31_dir,

// infrared
input   wire            port_ir_rx,
output  wire            port_ir_tx,
output  wire            port_ir_rx_disable,

// GBA link port
inout   wire            port_tran_si,
output  wire            port_tran_si_dir,
inout   wire            port_tran_so,
output  wire            port_tran_so_dir,
inout   wire            port_tran_sck,
output  wire            port_tran_sck_dir,
inout   wire            port_tran_sd,
output  wire            port_tran_sd_dir,

///////////////////////////////////////////////////
// cellular psram 0 and 1, two chips (64mbit x2 dual die per chip)

output  wire    [21:16] cram0_a,
inout   wire    [15:0]  cram0_dq,
input   wire            cram0_wait,
output  wire            cram0_clk,
output  wire            cram0_adv_n,
output  wire            cram0_cre,
output  wire            cram0_ce0_n,
output  wire            cram0_ce1_n,
output  wire            cram0_oe_n,
output  wire            cram0_we_n,
output  wire            cram0_ub_n,
output  wire            cram0_lb_n,

output  wire    [21:16] cram1_a,
inout   wire    [15:0]  cram1_dq,
input   wire            cram1_wait,
output  wire            cram1_clk,
output  wire            cram1_adv_n,
output  wire            cram1_cre,
output  wire            cram1_ce0_n,
output  wire            cram1_ce1_n,
output  wire            cram1_oe_n,
output  wire            cram1_we_n,
output  wire            cram1_ub_n,
output  wire            cram1_lb_n,

///////////////////////////////////////////////////
// sdram, 512mbit 16bit

output  wire    [12:0]  dram_a,
output  wire    [1:0]   dram_ba,
inout   wire    [15:0]  dram_dq,
output  wire    [1:0]   dram_dqm,
output  wire            dram_clk,
output  wire            dram_cke,
output  wire            dram_ras_n,
output  wire            dram_cas_n,
output  wire            dram_we_n,

///////////////////////////////////////////////////
// sram, 1mbit 16bit

output  wire    [16:0]  sram_a,
inout   wire    [15:0]  sram_dq,
output  wire            sram_oe_n,
output  wire            sram_we_n,
output  wire            sram_ub_n,
output  wire            sram_lb_n,

///////////////////////////////////////////////////
// vblank driven by dock for sync in a certain mode

input   wire            vblank,

///////////////////////////////////////////////////
// i/o to 6515D breakout usb uart

output  wire            dbg_tx,
input   wire            dbg_rx,

///////////////////////////////////////////////////
// i/o pads near jtag connector user can solder to

output  wire            user1,
input   wire            user2,

///////////////////////////////////////////////////
// RFU internal i2c bus

inout   wire            aux_sda,
output  wire            aux_scl,

///////////////////////////////////////////////////
// RFU, do not use
output  wire            vpll_feed,


//
// logical connections
//

///////////////////////////////////////////////////
// video, audio output to scaler
output  wire    [23:0]  video_rgb,
output  wire            video_rgb_clock,
output  wire            video_rgb_clock_90,
output  wire            video_de,
output  wire            video_skip,
output  wire            video_vs,
output  wire            video_hs,

output  wire            audio_mclk,
input   wire            audio_adc,
output  wire            audio_dac,
output  wire            audio_lrck,

///////////////////////////////////////////////////
// bridge bus connection
// synchronous to clk_74a
output  wire            bridge_endian_little,
input   wire    [31:0]  bridge_addr,
input   wire            bridge_rd,
output  reg     [31:0]  bridge_rd_data,
input   wire            bridge_wr,
input   wire    [31:0]  bridge_wr_data,

///////////////////////////////////////////////////
// controller data
//
// key bitmap:
//   [0]    dpad_up
//   [1]    dpad_down
//   [2]    dpad_left
//   [3]    dpad_right
//   [4]    face_a
//   [5]    face_b
//   [6]    face_x
//   [7]    face_y
//   [8]    trig_l1
//   [9]    trig_r1
//   [10]   trig_l2
//   [11]   trig_r2
//   [12]   trig_l3
//   [13]   trig_r3
//   [14]   face_select
//   [15]   face_start
//   [31:28] type
// joy values - unsigned
//   [ 7: 0] lstick_x
//   [15: 8] lstick_y
//   [23:16] rstick_x
//   [31:24] rstick_y
// trigger values - unsigned
//   [ 7: 0] ltrig
//   [15: 8] rtrig
//
input   wire    [31:0]  cont1_key,
input   wire    [31:0]  cont2_key,
input   wire    [31:0]  cont3_key,
input   wire    [31:0]  cont4_key,
input   wire    [31:0]  cont1_joy,
input   wire    [31:0]  cont2_joy,
input   wire    [31:0]  cont3_joy,
input   wire    [31:0]  cont4_joy,
input   wire    [15:0]  cont1_trig,
input   wire    [15:0]  cont2_trig,
input   wire    [15:0]  cont3_trig,
input   wire    [15:0]  cont4_trig

);


// ============================================================ unused pins
assign port_ir_tx = 0;
assign port_ir_rx_disable = 1;

// bridge endianness
assign bridge_endian_little = 0;

// The cartridge port (cart_tran_*, cart_pin30_pwroff_reset) is driven by the
// Analogizer layer (u_analogizer, ANALOGIZER below), as the adapter needs it,
// whether or not analogizer.bin is present (without it: RGBS and no SNAC pad).
// Remove any game cartridge from the Pocket with this build.

// link port is unused, set to input only to be safe
// each bit may be bidirectional in some applications
assign port_tran_so = 1'bz;
assign port_tran_so_dir = 1'b0;     // SO is output only
assign port_tran_si = 1'bz;
assign port_tran_si_dir = 1'b0;     // SI is input only
assign port_tran_sck = 1'bz;
assign port_tran_sck_dir = 1'b0;    // clock direction can change
assign port_tran_sd = 1'bz;
assign port_tran_sd_dir = 1'b0;     // SD is input and not used

// PSRAM: the rotation frame buffer of the Analogizer output (ROTATE_FB, below)

assign dbg_tx = 1'bZ;
assign user1 = 1'bZ;
assign aux_scl = 1'bZ;
assign vpll_feed = 1'bZ;

// ================================================================= clocks
wire clk_core, clk_sdram, clk_sdram_ps, clk_vid, clk_vid90;
wire pll_core_locked;

// ---- game speed (PLL reconfiguration, clk_74a)
wire [63:0] pll_to, pll_from;
wire        mgmt_reset, mgmt_write, mgmt_waitrequest, speed_busy, speed_native;
wire [5:0]  mgmt_address;
wire [31:0] mgmt_writedata;
wire        pll_locked_speed;
synch_3 s_lockspd (.i(pll_core_locked), .o(pll_locked_speed), .clk(clk_74a), .rise(), .fall());

ikari_speed #(
    .K_NATIVE ( 32'd2845958127 ),   // mf_pllbase: M = 8, VCO = 12 x core
    .K_NTSC   ( 32'd1918520069 )
) u_speed (
    .clk ( clk_74a ), .locked ( pll_locked_speed ), .want_native ( native_74 ),
    .native ( speed_native ), .busy ( speed_busy ),
    .mgmt_reset ( mgmt_reset ), .mgmt_write ( mgmt_write ), .mgmt_address ( mgmt_address ),
    .mgmt_writedata ( mgmt_writedata ), .mgmt_waitrequest ( mgmt_waitrequest )
);

altera_pll_reconfig_top #(
    .device_family ( "Cyclone V" ),
    .ENABLE_MIF    ( 0 )
) u_pll_reconfig (
    .mgmt_clk ( clk_74a ), .mgmt_reset ( mgmt_reset ),
    .reconfig_to_pll ( pll_to ), .reconfig_from_pll ( pll_from ),
    .mgmt_readdata (), .mgmt_waitrequest ( mgmt_waitrequest ), .mgmt_address ( mgmt_address ),
    .mgmt_read ( 1'b0 ), .mgmt_write ( mgmt_write ), .mgmt_writedata ( mgmt_writedata ),
    .mgmt_byteenable ( 4'b0000 )
);

mf_pllbase mp1 (
    .refclk   ( clk_74a ),
    .rst      ( 1'b0 ),
    .outclk_0 ( clk_core ),
    .outclk_1 ( clk_sdram ),
    .outclk_2 ( clk_sdram_ps ),
    .outclk_3 ( clk_vid ),
    .outclk_4 ( clk_vid90 ),
    .locked   ( pll_core_locked ),
    .reconfig_to_pll   ( pll_to ),
    .reconfig_from_pll ( pll_from )
);

pin_ddio_clk u_sdram_clk (
    .datain_h ( 1'b1 ),
    .datain_l ( 1'b0 ),
    .outclock ( clk_sdram_ps ),
    .dataout  ( dram_clk )
);

wire pll_core_locked_s;                     // clk_74a
synch_3 s_lock74 (.i(pll_core_locked), .o(pll_core_locked_s), .clk(clk_74a), .rise(), .fall());
wire locked_sd;
synch_3 s_locksd (.i(pll_core_locked), .o(locked_sd), .clk(clk_sdram), .rise(), .fall());
wire speed_busy_sd;
synch_3 s_busysd (.i(speed_busy), .o(speed_busy_sd), .clk(clk_sdram), .rise(), .fall());

// ================================================================== bridge
wire [31:0] cmd_bridge_rd_data;

// Settings. APF only writes persisted values when there are some, so the reset values
// are the defaults (the DIP switches as in the MiSTer .mra files: all ones).
reg  [7:0]  game_74     = 8'h05;
reg  [15:0] dsw_74      = 16'hFFFF;
reg  [1:0]  rotspd_74   = 2'd0;
reg  [1:0]  anarot_74   = 2'd0;            // 0 off, 1 90 cw, 2 90 ccw
reg         ypbpr480p_74 = 1'b0;           // rotated YPbPr: 0 480i, 1 480p
reg         native_74   = 1'b0;           // game speed: 0 NTSC 59.94 Hz, 1 native 61.47 Hz
reg  [2:0]  padmap_74   = 3'd0;            // 0 analogizer.bin, 1..4 assignment 0..3
reg  [16:0] hrst_cnt    = 17'd0;            // 1 ms
wire        hrst_74     = (hrst_cnt != 17'd0);

always @(posedge clk_74a) begin
    if (hrst_cnt != 17'd0) hrst_cnt <= hrst_cnt - 17'd1;
    if (bridge_wr) begin
        case (bridge_addr)
        32'hF0000000: game_74       <= bridge_wr_data[7:0];
        32'hF1000000: hrst_cnt      <= 17'd74250;                    // Reset
        32'hF1000004: rotspd_74     <= bridge_wr_data[1:0];          // rotary speed
        32'hF1000008: anarot_74     <= bridge_wr_data[1:0];          // analog rotation
        32'hF100000C: ypbpr480p_74  <= bridge_wr_data[0];            // rotated YPbPr format
        32'hF100003C: native_74     <= bridge_wr_data[0];            // game speed
        32'hF1000038: padmap_74     <= bridge_wr_data[2:0];          // SNAC pad players
        32'hF1000010: dsw_74[0]     <= bridge_wr_data[0];            // no-kill / invulnerability
        32'hF1000014: dsw_74[1]     <= bridge_wr_data[0];            // fire buttons
        32'hF1000018: dsw_74[3]     <= bridge_wr_data[0];            // lives
        32'hF100001C: dsw_74[5:4]   <= bridge_wr_data[1:0];          // coin A
        32'hF1000020: dsw_74[7:6]   <= bridge_wr_data[1:0];          // coin B
        32'hF1000024: dsw_74[9:8]   <= bridge_wr_data[1:0];          // difficulty
        32'hF1000028: dsw_74[11:10] <= bridge_wr_data[1:0];          // game mode
        32'hF100002C: dsw_74[14:12] <= bridge_wr_data[2:0];          // bonus life
        32'hF1000030: dsw_74[15]    <= bridge_wr_data[0];            // continue
        default: ;
        endcase
    end
end

wire        ana_bridge_hit;
wire [31:0] ana_bridge_rd_data;

always @(posedge clk_74a) begin
    if (ana_bridge_hit) bridge_rd_data <= ana_bridge_rd_data;
    else
    casez (bridge_addr)
    32'hF0000000: bridge_rd_data <= {24'd0, game_74};
    32'hF1000004: bridge_rd_data <= {30'd0, rotspd_74};
    32'hF1000008: bridge_rd_data <= {30'd0, anarot_74};
    32'hF100000C: bridge_rd_data <= {31'd0, ypbpr480p_74};
    32'hF100003C: bridge_rd_data <= {31'd0, native_74};
    32'hF1000038: bridge_rd_data <= {29'd0, padmap_74};
    32'hF1000010: bridge_rd_data <= {31'd0, dsw_74[0]};
    32'hF1000014: bridge_rd_data <= {31'd0, dsw_74[1]};
    32'hF1000018: bridge_rd_data <= {31'd0, dsw_74[3]};
    32'hF100001C: bridge_rd_data <= {30'd0, dsw_74[5:4]};
    32'hF1000020: bridge_rd_data <= {30'd0, dsw_74[7:6]};
    32'hF1000024: bridge_rd_data <= {30'd0, dsw_74[9:8]};
    32'hF1000028: bridge_rd_data <= {30'd0, dsw_74[11:10]};
    32'hF100002C: bridge_rd_data <= {29'd0, dsw_74[14:12]};
    32'hF1000030: bridge_rd_data <= {31'd0, dsw_74[15]};
    32'hF8??????: bridge_rd_data <= cmd_bridge_rd_data;
    default:      bridge_rd_data <= 32'd0;
    endcase
end

// ---- the APF command bridge, as the template wires it
wire            status_boot_done  = pll_core_locked_s;
wire            mem_ready;
wire            mem_ready_74;
synch_3 s_memrdy74 (.i(mem_ready), .o(mem_ready_74), .clk(clk_74a), .rise(), .fall());
wire            status_setup_done = pll_core_locked_s & mem_ready_74 & ~speed_busy;
wire            reset_n;
wire            status_running    = reset_n;

wire            dataslot_requestread;
wire    [15:0]  dataslot_requestread_id;
wire            dataslot_requestread_ack = 1;
wire            dataslot_requestread_ok  = 1;

wire            dataslot_requestwrite;
wire    [15:0]  dataslot_requestwrite_id;
wire    [31:0]  dataslot_requestwrite_size;
wire            dataslot_requestwrite_ack = 1;
wire            dataslot_requestwrite_ok  = 1;

wire            dataslot_update;
wire    [15:0]  dataslot_update_id;
wire    [31:0]  dataslot_update_size;

wire            dataslot_allcomplete;

wire     [31:0] rtc_epoch_seconds;
wire     [31:0] rtc_date_bcd;
wire     [31:0] rtc_time_bcd;
wire            rtc_valid;

wire            savestate_supported   = 1'b0;
wire    [31:0]  savestate_addr        = 32'd0;
wire    [31:0]  savestate_size        = 32'd0;
wire    [31:0]  savestate_maxloadsize = 32'd0;

wire            savestate_start;
wire            savestate_start_ack   = 1'b0;
wire            savestate_start_busy  = 1'b0;
wire            savestate_start_ok    = 1'b0;
wire            savestate_start_err   = 1'b0;

wire            savestate_load;
wire            savestate_load_ack    = 1'b0;
wire            savestate_load_busy   = 1'b0;
wire            savestate_load_ok     = 1'b0;
wire            savestate_load_err    = 1'b0;

wire            osnotify_inmenu;

wire            target_dataslot_read      = 1'b0;
wire            target_dataslot_write     = 1'b0;
wire            target_dataslot_getfile   = 1'b0;
wire            target_dataslot_openfile  = 1'b0;

wire            target_dataslot_ack;
wire            target_dataslot_done;
wire    [2:0]   target_dataslot_err;

wire    [15:0]  target_dataslot_id         = 16'd0;
wire    [31:0]  target_dataslot_slotoffset = 32'd0;
wire    [31:0]  target_dataslot_bridgeaddr = 32'd0;
wire    [31:0]  target_dataslot_length     = 32'd0;

wire    [31:0]  target_buffer_param_struct = 32'd0;
wire    [31:0]  target_buffer_resp_struct  = 32'd0;

// Nothing to write into the data slot table: there is no save file whose
// size APF would need to be told.
wire    [9:0]   datatable_addr = 10'd0;
wire            datatable_wren = 1'b0;
wire    [31:0]  datatable_data = 32'd0;
wire    [31:0]  datatable_q;

core_bridge_cmd icb (

    .clk                ( clk_74a ),
    .reset_n            ( reset_n ),

    .bridge_endian_little   ( bridge_endian_little ),
    .bridge_addr            ( bridge_addr ),
    .bridge_rd              ( bridge_rd ),
    .bridge_rd_data         ( cmd_bridge_rd_data ),
    .bridge_wr              ( bridge_wr ),
    .bridge_wr_data         ( bridge_wr_data ),

    .status_boot_done       ( status_boot_done ),
    .status_setup_done      ( status_setup_done ),
    .status_running         ( status_running ),

    .dataslot_requestread       ( dataslot_requestread ),
    .dataslot_requestread_id    ( dataslot_requestread_id ),
    .dataslot_requestread_ack   ( dataslot_requestread_ack ),
    .dataslot_requestread_ok    ( dataslot_requestread_ok ),

    .dataslot_requestwrite      ( dataslot_requestwrite ),
    .dataslot_requestwrite_id   ( dataslot_requestwrite_id ),
    .dataslot_requestwrite_size ( dataslot_requestwrite_size ),
    .dataslot_requestwrite_ack  ( dataslot_requestwrite_ack ),
    .dataslot_requestwrite_ok   ( dataslot_requestwrite_ok ),

    .dataslot_update            ( dataslot_update ),
    .dataslot_update_id         ( dataslot_update_id ),
    .dataslot_update_size       ( dataslot_update_size ),

    .dataslot_allcomplete   ( dataslot_allcomplete ),

    .rtc_epoch_seconds      ( rtc_epoch_seconds ),
    .rtc_date_bcd           ( rtc_date_bcd ),
    .rtc_time_bcd           ( rtc_time_bcd ),
    .rtc_valid              ( rtc_valid ),

    .savestate_supported    ( savestate_supported ),
    .savestate_addr         ( savestate_addr ),
    .savestate_size         ( savestate_size ),
    .savestate_maxloadsize  ( savestate_maxloadsize ),

    .savestate_start        ( savestate_start ),
    .savestate_start_ack    ( savestate_start_ack ),
    .savestate_start_busy   ( savestate_start_busy ),
    .savestate_start_ok     ( savestate_start_ok ),
    .savestate_start_err    ( savestate_start_err ),

    .savestate_load         ( savestate_load ),
    .savestate_load_ack     ( savestate_load_ack ),
    .savestate_load_busy    ( savestate_load_busy ),
    .savestate_load_ok      ( savestate_load_ok ),
    .savestate_load_err     ( savestate_load_err ),

    .osnotify_inmenu        ( osnotify_inmenu ),

    .target_dataslot_read       ( target_dataslot_read ),
    .target_dataslot_write      ( target_dataslot_write ),
    .target_dataslot_getfile    ( target_dataslot_getfile ),
    .target_dataslot_openfile   ( target_dataslot_openfile ),

    .target_dataslot_ack        ( target_dataslot_ack ),
    .target_dataslot_done       ( target_dataslot_done ),
    .target_dataslot_err        ( target_dataslot_err ),

    .target_dataslot_id         ( target_dataslot_id ),
    .target_dataslot_slotoffset ( target_dataslot_slotoffset ),
    .target_dataslot_bridgeaddr ( target_dataslot_bridgeaddr ),
    .target_dataslot_length     ( target_dataslot_length ),

    .target_buffer_param_struct ( target_buffer_param_struct ),
    .target_buffer_resp_struct  ( target_buffer_resp_struct ),

    .datatable_addr         ( datatable_addr ),
    .datatable_wren         ( datatable_wren ),
    .datatable_data         ( datatable_data ),
    .datatable_q            ( datatable_q )

);


// ========================================================= settings -> core
// Quasi-static values: two registers are enough.
reg [7:0]  game_s, game;
reg [15:0] dsw_s, dsw;
reg [1:0]  rotspd_s, rotspd;
reg        hrst_s, hrst;
reg [1:0]  anarot_s, anarot;
reg        ypbpr480p_s, ypbpr480p;
always @(posedge clk_core) begin
    {game, game_s}     <= {game_s, game_74};
    {dsw, dsw_s}       <= {dsw_s, dsw_74};
    {rotspd, rotspd_s} <= {rotspd_s, rotspd_74};
    {hrst, hrst_s}     <= {hrst_s, hrst_74};
    {anarot, anarot_s} <= {anarot_s, anarot_74};
    {ypbpr480p, ypbpr480p_s} <= {ypbpr480p_s, ypbpr480p_74};
end

// ================================================================= resets
wire locked_core, reset_n_core, allcomplete_core, inmenu_core, speed_busy_core, native_core;
synch_3 s_busyc (.i(speed_busy), .o(speed_busy_core), .clk(clk_core), .rise(), .fall());
synch_3 s_natc (.i(speed_native), .o(native_core), .clk(clk_core), .rise(), .fall());
synch_3 s_lockc (.i(pll_core_locked), .o(locked_core), .clk(clk_core), .rise(), .fall());
synch_3 s_rstnc (.i(reset_n), .o(reset_n_core), .clk(clk_core), .rise(), .fall());
synch_3 s_allcc (.i(dataslot_allcomplete), .o(allcomplete_core), .clk(clk_core), .rise(), .fall());
synch_3 s_menuc (.i(osnotify_inmenu), .o(inmenu_core), .clk(clk_core), .rise(), .fall());

// wait for the last bytes of the download to reach the memories
reg [11:0] load_wait = 12'd0;
reg        rom_loaded = 1'b0;
always @(posedge clk_core) begin
    if (!allcomplete_core)        {rom_loaded, load_wait} <= 13'd0;
    else if (load_wait != 12'hFFF) load_wait <= load_wait + 12'd1;
    else                           rom_loaded <= 1'b1;
end

reg core_reset = 1'b1;
always @(posedge clk_core) core_reset <= ~locked_core | ~reset_n_core | ~rom_loaded | hrst | speed_busy_core;

// ================================================================== inputs
wire [31:0] cont1_key_mix, cont2_key_mix;   // Pocket pads mixed with SNAC (Analogizer)
wire [31:0] cont1_joy_mix, cont2_joy_mix;
wire [15:0] k1, k2;
synch_3 #(.WIDTH(16)) s_k1 (.i(cont1_key_mix[15:0]), .o(k1), .clk(clk_core), .rise(), .fall());
synch_3 #(.WIDTH(16)) s_k2 (.i(cont2_key_mix[15:0]), .o(k2), .clk(clk_core), .rise(), .fall());

// PS/2 keyboard on the SNAC port: added to whatever else drives each player
wire        kbd_ena, kbd_code_new;
wire [7:0]  kbd_code;
wire [15:0] kbd_p1, kbd_p2;
ikari_keyboard u_keyboard (
    .clk(clk_core), .ena(kbd_ena), .code_new(kbd_code_new), .code(kbd_code),
    .p1(kbd_p1), .p2(kbd_p2)
);

wire [15:0] player1, player2;
ikari_player u_p1 (.clk(clk_core), .key(k1 | kbd_p1), .speed(rotspd), .player(player1));
ikari_player u_p2 (.clk(clk_core), .key(k2 | kbd_p2), .speed(rotspd), .player(player2));

// ==================================================================== ROMs
wire        dl_wr;
wire [27:0] dl_addr;
wire [7:0]  dl_data;

data_loader #(
    .ADDRESS_MASK_UPPER_4   ( 4'h0 ),
    .ADDRESS_SIZE           ( 28 ),
    .WRITE_MEM_CLOCK_DELAY  ( 10 ),
    .WRITE_MEM_EN_CYCLE_LENGTH ( 1 ),
    .OUTPUT_WORD_SIZE       ( 1 )
) u_loader (
    .clk_74a              ( clk_74a ),
    .clk_memory           ( clk_core ),
    .bridge_wr            ( bridge_wr ),
    .bridge_endian_little ( bridge_endian_little ),
    .bridge_addr          ( bridge_addr ),
    .bridge_wr_data       ( bridge_wr_data ),
    .write_en             ( dl_wr ),
    .write_addr           ( dl_addr ),
    .write_data           ( dl_data )
);

// ================================================================ memories
wire [14:0] gfx16_addr;
wire [23:0] gfx16_data;
wire [15:0] gfx32_addr;
wire [23:0] gfx32_data;
wire [23:0] rom_addr;
wire [15:0] rom_data;
wire        rom_req, rom_ack;
wire [23:0] adpcm_addr;
wire        adpcm_req, adpcm_ack;
wire [7:0]  adpcm_data;

ikari_memory u_memory (
    .clk ( clk_core ), .clk_sdram ( clk_sdram ), .pll_locked ( locked_sd & ~speed_busy_sd ),
    .sdram_ready ( mem_ready ), .rom_loaded ( rom_loaded ),
    .dl_wr ( dl_wr ), .dl_addr ( dl_addr ), .dl_data ( dl_data ),
    .gfx16_addr ( gfx16_addr ), .gfx16_data ( gfx16_data ),
    .gfx32_addr ( gfx32_addr ), .gfx32_data ( gfx32_data ),
    .bg_req ( rom_req ), .bg_ack ( rom_ack ), .bg_addr ( rom_addr ), .bg_data ( rom_data ),
    .ad_req ( adpcm_req ), .ad_ack ( adpcm_ack ), .ad_addr ( adpcm_addr ), .ad_data ( adpcm_data ),
    .dram_dq ( dram_dq ), .dram_a ( dram_a ), .dram_ba ( dram_ba ), .dram_dqm ( dram_dqm ),
    .dram_ras_n ( dram_ras_n ), .dram_cas_n ( dram_cas_n ), .dram_we_n ( dram_we_n ), .dram_cke ( dram_cke ),
    .sram_a ( sram_a ), .sram_dq ( sram_dq ), .sram_oe_n ( sram_oe_n ), .sram_we_n ( sram_we_n ),
    .sram_ub_n ( sram_ub_n ), .sram_lb_n ( sram_lb_n )
);

// ==================================================================== game
wire [3:0]  r4, g4, b4;
wire        hblank, vblank_core, hs, vs, ce_pix;
wire signed [15:0] snd1, snd2;

IkariWarriorsCore u_core (
    .RESETn        ( ~core_reset ),
    .VIDEO_RSTn    ( ~core_reset ),
    .pause_cpu     ( inmenu_core ),
    .i_clk         ( clk_core ),
    .DSW           ( dsw ),
    .PLAYER1       ( player1 ),
    .PLAYER2       ( player2 ),
    .GAME          ( game ),
    .ioctl_addr    ( dl_addr[24:0] ),
    .ioctl_wr      ( dl_wr && dl_addr[27:20] == 8'd0 ),
    .ioctl_data    ( dl_data ),
    .rom_addr      ( rom_addr ),
    .rom_data      ( rom_data ),
    .rom_req       ( rom_req ),
    .rom_ack       ( rom_ack ),
    .gfx16_addr    ( gfx16_addr ),
    .gfx16_data    ( gfx16_data ),
    .gfx32_addr    ( gfx32_addr ),
    .gfx32_data    ( gfx32_data ),
    .layer_ena_dbg ( 4'b1111 ),
    .dbg_B1Voffset ( 4'b0011 ),
    .swap_px       ( 1'b1 ),
    .R ( r4 ), .G ( g4 ), .B ( b4 ),
    .HBLANK ( hblank ), .VBLANK ( vblank_core ), .HSYNC ( hs ), .VSYNC ( vs ),
    .CE_PIXEL      ( ce_pix ),
    .snd1          ( snd1 ),
    .snd2          ( snd2 ),
    .adpcm_addr    ( adpcm_addr ),
    .adpcm_req     ( adpcm_req ),
    .adpcm_ack     ( adpcm_ack ),
    .adpcm_data    ( adpcm_data )
);

wire [7:0] r8, g8, b8;
RGB4bit_LUT u_lut_r (.COL_4BIT(r4), .COL_8BIT(r8));
RGB4bit_LUT u_lut_g (.COL_4BIT(g4), .COL_8BIT(g8));
RGB4bit_LUT u_lut_b (.COL_4BIT(b4), .COL_8BIT(b8));

// one sample of everything per pixel
reg        px_ce = 1'b0, px_hs = 1'b0, px_vs = 1'b0, px_hb = 1'b1, px_vb = 1'b1;
reg [23:0] px_rgb = 24'd0;
reg [11:0] px_rgb4 = 12'd0;
always @(posedge clk_core) begin
    px_ce <= ce_pix;
    if (ce_pix) begin
        px_rgb <= {r8, g8, b8};
        px_rgb4 <= {r4, g4, b4};
        px_hs  <= hs;
        px_vs  <= vs;
        px_hb  <= hblank;
        px_vb  <= vblank_core;
    end
end

// ================================================== rotated Analogizer video
// 90 degree rotation for the analog output only (Pocket screen and Dock rotate with the
// openFPGA scaler). ROTATE_FB = 0 leaves the PSRAMs unused. Rotated when "Analog rotate"
// is on and the Analogizer video type is
//   0 RGBS        480i                      2 YPbPr   480i or 480p (menu)
//   5..9 SVGA     640x480 (without rotation: the 31 kHz scandoubler)
// RGsB and Y/C are always the native, unrotated picture.
parameter ROTATE_FB = 1;

wire [3:0]  ana_video_type;
wire        rot_sel, rot_ce, rot_hs, rot_vs, rot_cs, rot_de;
wire [23:0] rot_rgb;

assign cram0_clk = 0;
assign cram0_cre = 0;
assign cram0_ce1_n = 1;
assign cram1_clk = 0;
assign cram1_cre = 0;
assign cram1_ce1_n = 1;

generate if (ROTATE_FB) begin : g_rotate
    wire rot_type = ana_video_type == 4'd0 || ana_video_type == 4'd2 ||
                    (ana_video_type >= 4'd5 && ana_video_type <= 4'd9);
    reg       rot_ena = 1'b0, rot_ccw = 1'b0;
    reg [1:0] rot_mode = 2'd0;
    always @(posedge clk_core) begin
        rot_ena  <= anarot != 2'd0 && rot_type;
        rot_ccw  <= anarot == 2'd2;
        rot_mode <= ana_video_type == 4'd0 ? 2'd0 :
                    ana_video_type == 4'd2 ? {1'b0, ypbpr480p} : 2'd2;
    end

    wire        active, hb;
    wire [11:0] rgb4;
    ikari_rotate u_rotate (
        .clk ( clk_core ), .enable ( rot_ena ), .ccw ( rot_ccw ), .mode ( rot_mode ),
        .in_ce ( px_ce ), .in_rgb ( px_rgb4 ), .in_hs ( px_hs ), .in_hb ( px_hb ), .in_vb ( px_vb ),
        .out_active ( active ), .out_ce ( rot_ce ), .out_rgb ( rgb4 ),
        .out_hs ( rot_hs ), .out_vs ( rot_vs ), .out_cs ( rot_cs ), .out_hb ( hb ), .out_vb (),
        .cram0_a ( cram0_a ), .cram0_dq ( cram0_dq ), .cram0_adv_n ( cram0_adv_n ),
        .cram0_ce_n ( cram0_ce0_n ), .cram0_oe_n ( cram0_oe_n ), .cram0_we_n ( cram0_we_n ),
        .cram1_a ( cram1_a ), .cram1_dq ( cram1_dq ), .cram1_adv_n ( cram1_adv_n ),
        .cram1_ce_n ( cram1_ce0_n ), .cram1_oe_n ( cram1_oe_n ), .cram1_we_n ( cram1_we_n )
    );
    RGB4bit_LUT u_rot_r (.COL_4BIT(rgb4[11:8]), .COL_8BIT(rot_rgb[23:16]));
    RGB4bit_LUT u_rot_g (.COL_4BIT(rgb4[7:4]),  .COL_8BIT(rot_rgb[15:8]));
    RGB4bit_LUT u_rot_b (.COL_4BIT(rgb4[3:0]),  .COL_8BIT(rot_rgb[7:0]));
    assign rot_sel = active & rot_ena;
    assign rot_de  = ~hb;
    assign cram0_ub_n = 0;
    assign cram0_lb_n = 0;
    assign cram1_ub_n = 0;
    assign cram1_lb_n = 0;
end else begin : g_no_rotate
    assign {rot_sel, rot_ce, rot_hs, rot_vs, rot_de} = 5'd0;
    assign rot_cs = 1'b1;
    assign rot_rgb = 24'd0;
    assign cram0_a = 6'd0;
    assign cram0_dq = {16{1'bZ}};
    assign {cram0_adv_n, cram0_ce0_n, cram0_oe_n, cram0_we_n, cram0_ub_n, cram0_lb_n} = 6'h3F;
    assign cram1_a = 6'd0;
    assign cram1_dq = {16{1'bZ}};
    assign {cram1_adv_n, cram1_ce0_n, cram1_oe_n, cram1_we_n, cram1_ub_n, cram1_lb_n} = 6'h3F;
end endgenerate

// ================================================================== video
// Pocket screen and Dock: the core's own 288x216 raster; rotation is done by
// the openFPGA scaler (video.json).
assign video_rgb_clock    = clk_vid;
assign video_rgb_clock_90 = clk_vid90;
assign video_skip         = 1'b0;

wire ana_pocket_blank;

ikari_video u_video (
    .clk_vid   ( clk_vid ),
    .rgb       ( ana_pocket_blank ? 24'd0 : px_rgb ),
    .hs        ( px_hs ),
    .vs        ( px_vs ),
    .de        ( ~(px_hb | px_vb) ),
    .video_rgb ( video_rgb ),
    .video_de  ( video_de ),
    .video_hs  ( video_hs ),
    .video_vs  ( video_vs )
);

// ================================================================== audio
reg signed [15:0] snd = 16'sd0;
wire signed [16:0] snd_sum = snd1 + snd2;
always @(posedge clk_core) snd <= core_reset ? 16'sd0 : snd_sum[16:1];

sound_i2s #(
    .CHANNEL_WIDTH ( 16 ),
    .SIGNED_INPUT  ( 1 )
) u_i2s (
    .clk_74a    ( clk_74a ),
    .clk_audio  ( clk_core ),
    .audio_l    ( snd ),
    .audio_r    ( snd ),
    .audio_mclk ( audio_mclk ),
    .audio_lrck ( audio_lrck ),
    .audio_dac  ( audio_dac )
);

// ============================================================== ANALOGIZER
// Analog video (RGBS, RGsB, YPbPr, Y/C, scandoubler) and SNAC controllers on the
// cartridge port, set up by analogizer.bin.
analogizer_layer #(
    .MASTER_CLK_FREQ  ( 52_263_896 ),
    .LINE_LENGTH      ( 288 ),
    .NTSC_PHASE_INC   ( 40'd75305366478 ),   // 3.579545 MHz * 2^40 / 52.263896 MHz
    .PAL_PHASE_INC    ( 40'd93273095435 ),   // 4.433619 MHz * 2^40 / 52.263896 MHz
    .NTSC_PHASE_INC_ALT ( 40'd73428196822 ),   // the same at 53.6 MHz (native speed)
    .PAL_PHASE_INC_ALT  ( 40'd90948053053 ),
    .COLORBURST_RANGE ( {7'd44, 10'd217, 10'd261} ),
    .CONFIG_SLOT_ID   ( 16'd10 ),
    .CONFIG_ADDR      ( 8'hF7 ),
    .N64_PADS         ( 2 )
) u_analogizer (
    .clk_74a ( clk_74a ), .reset_n ( reset_n ), .pll_locked ( pll_core_locked ),
    .bridge_endian_little ( bridge_endian_little ), .bridge_addr ( bridge_addr ),
    .bridge_rd ( bridge_rd ), .bridge_wr ( bridge_wr ), .bridge_wr_data ( bridge_wr_data ),
    .bridge_rd_hit ( ana_bridge_hit ), .bridge_rd_data ( ana_bridge_rd_data ),
    // core_bridge_cmd answers every data slot request itself: the router is not used
    .slot_req ( 1'b0 ), .slot_id ( 16'd0 ), .core_slot_req (), .core_slot_ack ( 1'b1 ), .core_slot_ok ( 1'b1 ),
    .slot_ack (), .slot_ok (),

    .cont1_key_in ( cont1_key ), .cont2_key_in ( cont2_key ),
    .cont1_key_out ( cont1_key_mix ), .cont2_key_out ( cont2_key_mix ),
    .cont1_joy_in ( cont1_joy ), .cont2_joy_in ( cont2_joy ),
    .cont1_joy_out ( cont1_joy_mix ), .cont2_joy_out ( cont2_joy_mix ),
    .stick_analog ( 1'b0 ), .snac_p3_key (), .snac_p4_key (),

    .clk_vid ( clk_core ), .ce_pix ( px_ce ),
    .r ( px_rgb[23:16] ), .g ( px_rgb[15:8] ), .b ( px_rgb[7:0] ),
    .hs ( px_hs ), .vs ( px_vs ), .hblank ( px_hb ), .vblank ( px_vb ),
    .pocket_blank_screen ( ana_pocket_blank ),

    .video_type ( ana_video_type ),
    .alt_clk ( native_core ),
    .kbd_ena ( kbd_ena ), .kbd_code_new ( kbd_code_new ), .kbd_code ( kbd_code ),
    .assign_ovr_en ( padmap_74 != 3'd0 ), .assign_ovr ( padmap_74[1:0] - 2'd1 ),
    .rot_sel ( rot_sel ), .rot_ce ( rot_ce ), .rot_rgb ( rot_rgb ),
    .rot_hs ( rot_hs ), .rot_vs ( rot_vs ), .rot_cs ( rot_cs ), .rot_de ( rot_de ),

    .gun_game ( 1'b0 ), .gun_cal_btn ( 1'b0 ), .gun_adj_btn ( 5'd0 ),
    .gun_active (), .gun_aim_x (), .gun_aim_y (), .gun_fire (), .gun_bomb (), .gun_coin (),
    .gun_two (), .gun_aim2_x (), .gun_aim2_y (), .gun_fire2 (), .gun_bomb2 (),
    .gun_sync_low (),

    .cart_tran_bank2 ( cart_tran_bank2 ), .cart_tran_bank2_dir ( cart_tran_bank2_dir ),
    .cart_tran_bank3 ( cart_tran_bank3 ), .cart_tran_bank3_dir ( cart_tran_bank3_dir ),
    .cart_tran_bank1 ( cart_tran_bank1 ), .cart_tran_bank1_dir ( cart_tran_bank1_dir ),
    .cart_tran_bank0 ( cart_tran_bank0 ), .cart_tran_bank0_dir ( cart_tran_bank0_dir ),
    .cart_tran_pin30 ( cart_tran_pin30 ), .cart_tran_pin30_dir ( cart_tran_pin30_dir ),
    .cart_pin30_pwroff_reset ( cart_pin30_pwroff_reset ),
    .cart_tran_pin31 ( cart_tran_pin31 ), .cart_tran_pin31_dir ( cart_tran_pin31_dir )
);

endmodule

`default_nettype wire
