// SPDX-License-Identifier: GPL-3.0-or-later
// IkariWarriors for Analogue Pocket - SDRAM controller
// Author: @RndMnkIII
//
// AS4C32M16 (x16) at 104.53 MHz, CL=3, burst of 2, auto-precharge. The callers run at
// 52.26 MHz from the same PLL, so their signals are sampled directly (synchronous).
// Clients, highest priority first:
//   g32   32x32 sprite ROMs: fetched whenever the address changes, 2 words -> 24 bits
//   bg    background tile ROM (req/ack toggle), 1 word
//   ad    Y8950 ADPCM samples (req/ack toggle), 1 word
//   wr    ROM download (req/ack toggle), 1 word with byte enables
// A read takes 9 clocks, so g32 data is ready at most 18 clocks (9 of the 52.26 MHz clock)
// after its address changes, plus a refresh: the sprite logic samples it 24 later.
`default_nettype none

module pocket_sdram #(
    parameter integer INIT_CYCLES = 22000,          // > 200 us
    parameter integer REFRESH     = 800,            // 8192 rows / 64 ms = 837 clocks
    parameter [23:0]  G32_BASE    = 24'h20000
)(
    input  wire        clk,
    input  wire        rst,                         // PLL not locked
    output reg         ready = 1'b0,

    input  wire        wr_req,
    output reg         wr_ack = 1'b0,
    input  wire [23:0] wr_addr,
    input  wire [15:0] wr_data,
    input  wire [1:0]  wr_be,

    input  wire        g32_ena,                     // ROMs downloaded
    input  wire [15:0] g32_addr,
    output reg  [23:0] g32_data = 24'hFFFFFF,

    input  wire        bg_req,
    output reg         bg_ack = 1'b0,
    input  wire [23:0] bg_addr,
    output reg  [15:0] bg_data = 16'hFFFF,

    input  wire        ad_req,
    output reg         ad_ack = 1'b0,
    input  wire [23:0] ad_addr,
    output reg  [15:0] ad_data = 16'h0,

    inout  wire [15:0] dram_dq,
    output reg  [12:0] dram_a,
    output reg  [1:0]  dram_ba,
    output reg  [1:0]  dram_dqm,
    output reg         dram_ras_n,
    output reg         dram_cas_n,
    output reg         dram_we_n,
    output wire        dram_cke
);
    localparam [2:0] CMD_NOP = 3'b111, CMD_ACT = 3'b011, CMD_READ = 3'b101,
                     CMD_WRITE = 3'b100, CMD_PRE = 3'b010, CMD_REF = 3'b001, CMD_MRS = 3'b000;
    // burst 2 sequential, CL 3, single location writes
    localparam [12:0] MODE = 13'b000_1_00_011_0_001;

    assign dram_cke = 1'b1;

    reg        dq_oe = 1'b0;
    reg [15:0] dq_out;
    assign dram_dq = dq_oe ? dq_out : 16'hZZZZ;

    reg [15:0] dq_in;                               // I/O cell register
    always @(posedge clk) dq_in <= dram_dq;

    localparam [2:0] S_INIT = 3'd0, S_IDLE = 3'd1, S_READ = 3'd2, S_WRITE = 3'd3, S_REF = 3'd4;
    localparam [1:0] C_G32 = 2'd0, C_BG = 2'd1, C_AD = 2'd2;

    reg [2:0]  state = S_INIT;
    reg [15:0] cnt = 16'd0;
    reg [9:0]  rfsh = 10'd0;
    reg        rfsh_due = 1'b0;
    reg [1:0]  client;
    reg [23:0] a;
    reg [15:0] word0;
    reg [15:0] wdata;
    reg [1:0]  wbe;
    reg        tag;                                 // req value being served
    reg [15:0] g32_cur = 16'h0;                     // address of g32_data
    reg        g32_valid = 1'b0;

    wire g32_pending = g32_ena && (!g32_valid || g32_addr != g32_cur);

    always @(posedge clk) begin
        {dram_ras_n, dram_cas_n, dram_we_n} <= CMD_NOP;
        dram_dqm <= 2'b00;
        dq_oe    <= 1'b0;
        cnt      <= cnt + 16'd1;

        if (rfsh == REFRESH - 1) begin rfsh <= 10'd0; rfsh_due <= 1'b1; end
        else rfsh <= rfsh + 10'd1;

        if (!g32_ena) g32_valid <= 1'b0;

        case (state)
        S_INIT: begin
            if (cnt == INIT_CYCLES)      begin {dram_ras_n, dram_cas_n, dram_we_n} <= CMD_PRE; dram_a <= 13'h400; end
            if (cnt >= INIT_CYCLES + 4 && cnt < INIT_CYCLES + 84 && cnt[3:0] == INIT_CYCLES[3:0] + 4'd4)
                {dram_ras_n, dram_cas_n, dram_we_n} <= CMD_REF;
            if (cnt == INIT_CYCLES + 100) begin {dram_ras_n, dram_cas_n, dram_we_n} <= CMD_MRS; dram_a <= MODE; dram_ba <= 2'b00; end
            if (cnt == INIT_CYCLES + 108) begin state <= S_IDLE; ready <= 1'b1; end
        end

        S_IDLE: begin
            cnt <= 16'd1;
            if (rfsh_due) begin
                {dram_ras_n, dram_cas_n, dram_we_n} <= CMD_REF;
                rfsh_due <= 1'b0;
                state <= S_REF;
            end else if (g32_pending) begin
                client <= C_G32;
                g32_cur <= g32_addr;
                open_row(G32_BASE | {7'd0, g32_addr, 1'b0});   // G32_BASE is 2^17: no carry
                state <= S_READ;
            end else if (bg_req != bg_ack) begin
                client <= C_BG; tag <= bg_req;
                open_row(bg_addr);
                state <= S_READ;
            end else if (ad_req != ad_ack) begin
                client <= C_AD; tag <= ad_req;
                open_row(ad_addr);
                state <= S_READ;
            end else if (wr_req != wr_ack) begin
                tag <= wr_req;
                wdata <= wr_data; wbe <= wr_be;
                open_row(wr_addr);
                state <= S_WRITE;
            end
        end

        S_READ: begin
            if (cnt == 16'd2) begin
                {dram_ras_n, dram_cas_n, dram_we_n} <= CMD_READ;
                dram_a <= {3'b001, a[9:0]};          // A10: auto-precharge
            end
            if (cnt == 16'd7) word0 <= dq_in;
            if (cnt == 16'd8) begin
                case (client)
                    C_G32:   begin g32_data <= {dq_in[7:0], word0}; g32_valid <= g32_ena; end
                    C_BG:    begin bg_data <= word0; bg_ack <= tag; end
                    default: begin ad_data <= word0; ad_ack <= tag; end
                endcase
                state <= S_IDLE;
            end
        end

        S_WRITE: begin
            if (cnt == 16'd2) begin
                {dram_ras_n, dram_cas_n, dram_we_n} <= CMD_WRITE;
                dram_a <= {3'b001, a[9:0]};
                dram_dqm <= ~wbe;
                dq_out <= wdata;
                dq_oe <= 1'b1;
            end
            if (cnt == 16'd7) begin wr_ack <= tag; state <= S_IDLE; end
        end

        S_REF: if (cnt == 16'd10) state <= S_IDLE;

        default: state <= S_IDLE;
        endcase

        if (rst) begin
            state <= S_INIT; cnt <= 16'd0; ready <= 1'b0; g32_valid <= 1'b0;
        end
    end

    // ACTIVATE: word address {bank[1:0], row[12:0], column[9:0]}
    task open_row(input [23:0] addr);
        begin
            a <= addr;
            {dram_ras_n, dram_cas_n, dram_we_n} <= CMD_ACT;
            dram_a  <= addr[22:10];
            dram_ba <= {1'b0, addr[23]};
        end
    endtask
endmodule

`default_nettype wire
