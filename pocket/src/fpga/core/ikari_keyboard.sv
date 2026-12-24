// SPDX-License-Identifier: GPL-3.0-or-later
// IkariWarriors for Analogue Pocket - PS/2 keyboard of the Analogizer SNAC as two players
// Author: @RndMnkIII
//
// Scan code set 2, keys as in MAME:
//            up down left right  shot    grenade  rotate L/R  start  coin
//   P1 keys  arrows              L Ctrl  L Alt    Z  X        1      5
//   P2 keys  R  F    D    G      A       S        Q  W        2      6
// map: 0 both sets (P1 keys to player 1, P2 keys to player 2), 1 P1 keys to player 1,
//      2 P1 keys to player 2, 3 keyboard off.
// Outputs use the Pocket controller bit layout.
`default_nettype none

module ikari_keyboard (
    input  wire        clk,
    input  wire        ena,          // the SNAC port is in a PS/2 mode
    input  wire        code_new,     // level from ps2_keyboard: rises when a code is ready
    input  wire [7:0]  code,
    input  wire [1:0]  map,
    output reg  [15:0] p1 = 16'd0,
    output reg  [15:0] p2 = 16'd0
);
    reg        new_q = 1'b1;
    reg        brk = 1'b0, ext = 1'b0;
    reg [15:0] k1 = 16'd0, k2 = 16'd0;       // keys held down of each set
    wire       stb = code_new & ~new_q;
    wire       down = ~brk;

    always @(posedge clk) begin
        new_q <= code_new;
        if (!ena) begin
            {brk, ext} <= 2'b00;
            k1 <= 16'd0;
            k2 <= 16'd0;
        end else if (stb) begin
            if (code == 8'hE0)      ext <= 1'b1;
            else if (code == 8'hF0) brk <= 1'b1;
            else begin
                {brk, ext} <= 2'b00;
                if (ext) case (code)                 // the arrow keys
                    8'h75: k1[0] <= down;
                    8'h72: k1[1] <= down;
                    8'h6B: k1[2] <= down;
                    8'h74: k1[3] <= down;
                    default: ;
                endcase else case (code)
                    8'h14: k1[4]  <= down;           // left Ctrl
                    8'h11: k1[5]  <= down;           // left Alt
                    8'h1A: k1[8]  <= down;           // Z
                    8'h22: k1[9]  <= down;           // X
                    8'h16: k1[15] <= down;           // 1
                    8'h2E: k1[14] <= down;           // 5
                    8'h2D: k2[0]  <= down;           // R
                    8'h2B: k2[1]  <= down;           // F
                    8'h23: k2[2]  <= down;           // D
                    8'h34: k2[3]  <= down;           // G
                    8'h1C: k2[4]  <= down;           // A
                    8'h1B: k2[5]  <= down;           // S
                    8'h15: k2[8]  <= down;           // Q
                    8'h1D: k2[9]  <= down;           // W
                    8'h1E: k2[15] <= down;           // 2
                    8'h36: k2[14] <= down;           // 6
                    default: ;
                endcase
            end
        end
        p1 <= (map == 2'd0 || map == 2'd1) ? k1 : 16'd0;
        p2 <= map == 2'd0 ? k2 : map == 2'd2 ? k1 : 16'd0;
    end
endmodule

`default_nettype wire
