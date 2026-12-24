// SPDX-License-Identifier: GPL-3.0-or-later
// IkariWarriors for Analogue Pocket - APF video bus
// Author: @RndMnkIII
//
// The inputs change once per pixel in the 52.26 MHz domain; clk_vid (6.53 MHz) comes from the
// same PLL, so this is a synchronous crossing that samples each pixel exactly once.
// APF wants one-cycle HS and VS pulses, HS not closer than 3 cycles after VS, and RGB
// zero outside DE.
`default_nettype none

module ikari_video (
    input  wire        clk_vid,
    input  wire [23:0] rgb,
    input  wire        hs,
    input  wire        vs,
    input  wire        de,
    output reg  [23:0] video_rgb = 24'd0,
    output reg         video_de = 1'b0,
    output reg         video_hs = 1'b0,
    output reg         video_vs = 1'b0
);
    reg [23:0] s_rgb;
    reg        s_de = 1'b0, s_hs = 1'b0, s_vs = 1'b0, hs_q = 1'b0, vs_q = 1'b0;
    reg [3:0]  hs_dly = 4'd0;

    always @(posedge clk_vid) begin
        s_rgb <= rgb;
        s_de  <= de;
        s_hs  <= hs;
        s_vs  <= vs;
        hs_q  <= s_hs;
        vs_q  <= s_vs;

        video_vs  <= s_vs & ~vs_q;
        hs_dly    <= {hs_dly[2:0], s_hs & ~hs_q};     // HS 4 cycles late: clear of VS
        video_hs  <= hs_dly[3];
        video_de  <= s_de;
        video_rgb <= s_de ? s_rgb : 24'd0;
    end
endmodule

`default_nettype wire
