// SPDX-License-Identifier: GPL-3.0-or-later
// IkariWarriors for Analogue Pocket - external memories
// Author: @RndMnkIII
//
// ROM image offsets are the ones of the MiSTer .mra files.
//   SDRAM  background tiles  (0x40000-0x5FFFF)  words 0x00000
//          32x32 sprites     (0x90000-0xBFFFF)  words 0x20000, two words per address
//          ADPCM samples     (0xE0000-0xFFFFF)  words 0x50000
//   SRAM   16x16 sprites     (0x60000-0x8FFFF)  two words per address
// Everything else stays in block RAM inside the core.
`default_nettype none

module ikari_memory (
    input  wire        clk,            // 52.26 MHz
    input  wire        clk_sdram,      // 104.53 MHz, same PLL
    input  wire        pll_locked,     // clk_sdram domain
    output wire        sdram_ready,    // clk_sdram domain
    input  wire        rom_loaded,     // clk domain

    // ROM download, one byte per wr pulse (at least 8 clocks apart)
    input  wire        dl_wr,
    input  wire [27:0] dl_addr,
    input  wire [7:0]  dl_data,

    // core
    input  wire [14:0] gfx16_addr,
    output reg  [23:0] gfx16_data = 24'hFFFFFF,
    input  wire [15:0] gfx32_addr,
    output wire [23:0] gfx32_data,
    input  wire        bg_req,
    output wire        bg_ack,
    input  wire [23:0] bg_addr,
    output wire [15:0] bg_data,
    input  wire        ad_req,
    output wire        ad_ack,
    input  wire [23:0] ad_addr,        // byte address inside the sample ROMs
    output wire [7:0]  ad_data,

    // SDRAM pins
    inout  wire [15:0] dram_dq,
    output wire [12:0] dram_a,
    output wire [1:0]  dram_ba,
    output wire [1:0]  dram_dqm,
    output wire        dram_ras_n,
    output wire        dram_cas_n,
    output wire        dram_we_n,
    output wire        dram_cke,

    // SRAM pins (AS6C2016, 55 ns)
    output reg  [16:0] sram_a = 17'd0,
    inout  wire [15:0] sram_dq,
    output reg         sram_oe_n = 1'b1,
    output reg         sram_we_n = 1'b1,
    output reg         sram_ub_n = 1'b1,
    output reg         sram_lb_n = 1'b1
);
    // ------------------------------------------------------------ download routing
    wire        dl_rom   = dl_wr && dl_addr[27:20] == 8'd0;
    wire [19:0] da       = dl_addr[19:0];
    wire        is_bg    = da >= 20'h40000 && da < 20'h60000;
    wire        is_adpcm = da >= 20'hE0000;
    wire        is_g32   = da >= 20'h90000 && da < 20'hC0000;
    wire        is_g16   = da >= 20'h60000 && da < 20'h90000 && !da[15];
    wire [1:0]  g32_plane = da[17:16] - 2'd1;          // 9,A,B -> 0,1,2
    wire [1:0]  g16_plane = da[17:16] - 2'd2;          // 6,7,8 -> 0,1,2

    reg         wr_req = 1'b0;
    reg  [23:0] wr_addr;
    reg  [15:0] wr_data;
    reg  [1:0]  wr_be;

    always @(posedge clk) begin
        if (dl_rom && (is_bg || is_adpcm || is_g32)) begin
            wr_req  <= ~wr_req;
            wr_data <= {dl_data, dl_data};
            if (is_g32) begin
                wr_addr <= 24'h20000 + {7'd0, da[15:0], g32_plane[1]};
                wr_be   <= (g32_plane == 2'd1) ? 2'b10 : 2'b01;
            end else begin                             // even byte in the high half
                wr_addr <= {5'd0, 19'((da - 20'h40000) >> 1)};
                wr_be   <= da[0] ? 2'b01 : 2'b10;
            end
        end
    end

    // ---------------------------------------------------------------------- SRAM
    reg        dq_oe = 1'b0;
    reg [15:0] dq_out;
    assign sram_dq = dq_oe ? dq_out : 16'hZZZZ;

    localparam [2:0] IDLE = 3'd0, RD0 = 3'd1, RD1 = 3'd2, WR = 3'd3;
    reg [2:0]  state = IDLE;
    reg [2:0]  cnt = 3'd0;
    reg [14:0] cur = 15'd0;
    reg        valid = 1'b0;
    reg [15:0] low;

    always @(posedge clk) begin
        cnt <= cnt + 3'd1;
        case (state)
        IDLE: begin
            cnt <= 3'd0;
            dq_oe <= 1'b0; sram_we_n <= 1'b1;
            if (dl_rom && is_g16) begin
                sram_a    <= {1'b0, da[14:0], g16_plane[1]};
                dq_out    <= {dl_data, dl_data};
                dq_oe     <= 1'b1;
                sram_oe_n <= 1'b1;
                sram_ub_n <= g16_plane != 2'd1;
                sram_lb_n <= g16_plane == 2'd1;
                state     <= WR;
            end else if (rom_loaded && (!valid || gfx16_addr != cur)) begin
                cur       <= gfx16_addr;
                sram_a    <= {1'b0, gfx16_addr, 1'b0};
                sram_oe_n <= 1'b0; sram_ub_n <= 1'b0; sram_lb_n <= 1'b0;
                state     <= RD0;
            end
        end
        RD0: if (cnt == 3'd4) begin                    // 5 clocks = 93 ns
            low    <= sram_dq;
            sram_a <= {1'b0, cur, 1'b1};
            cnt    <= 3'd0;
            state  <= RD1;
        end
        RD1: if (cnt == 3'd4) begin
            gfx16_data <= {sram_dq[7:0], low};
            valid      <= 1'b1;
            sram_oe_n  <= 1'b1;
            state      <= IDLE;
        end
        WR: begin
            if (cnt == 3'd1) sram_we_n <= 1'b0;
            if (cnt == 3'd5) sram_we_n <= 1'b1;
            if (cnt == 3'd6) state <= IDLE;
        end
        default: state <= IDLE;
        endcase
        if (!rom_loaded) valid <= 1'b0;
    end

    // --------------------------------------------------------------------- SDRAM
    wire [15:0] ad_word;
    assign ad_data = ad_addr[0] ? ad_word[7:0] : ad_word[15:8];

    reg rom_loaded_sd = 1'b0;
    always @(posedge clk_sdram) rom_loaded_sd <= rom_loaded;

    // What the core sends to the SDRAM clock leaves from registers of its own: the sprite
    // address is combinational in the video logic, and the controller adds its own logic.
    // One core clock of latency, inside the margin of every client.
    (* preserve, dont_retime *) reg [15:0] g32_addr_q;
    (* preserve, dont_retime *) reg        bg_req_q = 1'b0;
    (* preserve, dont_retime *) reg [23:0] bg_addr_q;
    (* preserve, dont_retime *) reg        ad_req_q = 1'b0;
    (* preserve, dont_retime *) reg [15:0] ad_addr_q;
    always @(posedge clk) begin
        g32_addr_q <= gfx32_addr;
        bg_req_q   <= bg_req;
        bg_addr_q  <= bg_addr;
        ad_req_q   <= ad_req;
        ad_addr_q  <= ad_addr[16:1];
    end

    pocket_sdram sdram (
        .clk(clk_sdram), .rst(~pll_locked), .ready(sdram_ready),
        .wr_req(wr_req), .wr_ack(), .wr_addr(wr_addr), .wr_data(wr_data), .wr_be(wr_be),
        .g32_ena(rom_loaded_sd), .g32_addr(g32_addr_q), .g32_data(gfx32_data),
        .bg_req(bg_req_q), .bg_ack(bg_ack), .bg_addr(bg_addr_q), .bg_data(bg_data),
        .ad_req(ad_req_q), .ad_ack(ad_ack), .ad_addr({8'h05, ad_addr_q}), .ad_data(ad_word),
        .dram_dq(dram_dq), .dram_a(dram_a), .dram_ba(dram_ba), .dram_dqm(dram_dqm),
        .dram_ras_n(dram_ras_n), .dram_cas_n(dram_cas_n), .dram_we_n(dram_we_n), .dram_cke(dram_cke)
    );
endmodule

`default_nettype wire
