// SPDX-License-Identifier: GPL-3.0-or-later
// IkariWarriors for Analogue Pocket - one player's controls, with rotary stick emulation
// Author: @RndMnkIII
//
// A = shot, B = grenade, L / R = rotate left / right, Start, Select = coin.
// PLAYER word of the core (active low):
//   {2'b11, up, down, right, left, service, 1'b1, rotary[3:0], grenade, shot, start, coin}
`default_nettype none

module ikari_player (
    input  wire        clk,            // 52.26 MHz
    input  wire [15:0] key,            // APF pad word
    input  wire [1:0]  speed,          // 0 normal, 1 slow, 2 fast, 3 very fast
    output reg  [15:0] player = 16'hFFFF
);
    wire up = key[0], down = key[1], left = key[2], right = key[3];
    wire shot = key[4], grenade = key[5], rot_l = key[8], rot_r = key[9];
    wire coin = key[14], start = key[15];

    // same rates as the MiSTer version
    reg [23:0] div = 24'd0;
    reg [23:0] period;
    always @(*) begin
        case (speed)
            2'd0:    period = 24'd8388608;
            2'd1:    period = 24'd12582912;
            2'd2:    period = 24'd4194304;
            default: period = 24'd2097152;
        endcase
    end

    reg [3:0] rotary = 4'd11;          // 12 positions
    reg       rot_q = 1'b0;
    wire      rot = rot_l | rot_r;
    wire      step = rot && (!rot_q || div >= period - 24'd1);   // at once, then repeat

    always @(posedge clk) begin
        rot_q <= rot;
        div   <= (!rot || step) ? 24'd0 : div + 24'd1;
        if (step) begin
            if (rot_l) rotary <= (rotary == 4'd11) ? 4'd0 : rotary + 4'd1;
            else       rotary <= (rotary == 4'd0) ? 4'd11 : rotary - 4'd1;
        end
        player <= {2'b11, ~up, ~down, ~right, ~left, 1'b1, 1'b1, rotary,
                   ~grenade, ~shot, ~start, ~coin};
    end
endmodule

`default_nettype wire
