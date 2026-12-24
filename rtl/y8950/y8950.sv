//y8950.sv
//Yamaha Y8950 = FM compatible YM3526 (jtopl, Jose Tejada) + ADPCM.
//Con adpcm_en=0 se comporta exactamente como el YM3526 (Ikari Warriors).
//SPDX-License-Identifier: GPL-3.0-or-later
`default_nettype none
`timescale 1ns/10ps

module y8950 #(
    parameter SHIFT = 10,
    //0: solo los temporizadores activan IRQ (como MAME/ymfm, con lo que arranca
    //   el juego). 1: tambien EOS y BUF_RDY enmascarables. Sin verificar en placa.
    parameter ADPCM_IRQ = 1'b0
)(
    input  wire               rst,
    input  wire               clk,
    input  wire               cen,
    input  wire               adpcm_en,
    input  wire         [7:0] din,
    input  wire               addr,
    input  wire               cs_n,
    input  wire               wr_n,
    output wire         [7:0] dout,
    output wire               irq_n,
    output wire signed [15:0] snd,
    output wire               sample,
    output wire        [23:0] rom_addr,
    output wire               rom_req,
    input  wire               rom_ack,
    input  wire         [7:0] rom_data
);
    wire [7:0] fm_dout;
    wire       fm_irq_n;
    wire signed [15:0] fm_snd, pcm;

    jtopl fm (
        .rst(rst), .clk(clk), .cen(cen), .din(din), .addr(addr),
        .cs_n(cs_n), .wr_n(wr_n), .dout(fm_dout), .irq_n(fm_irq_n),
        .snd(fm_snd), .sample(sample)
    );

    //un solo pulso por cada escritura de la CPU
    wire writing = !cs_n && !wr_n;
    reg  writing_d;
    wire wr_pulse = writing && !writing_d;
    reg [7:0] regnum;
    reg       mask_eos, mask_brdy;

    always @(posedge clk) begin
        writing_d <= writing;
        if (rst) begin
            regnum <= 8'd0;
            {mask_eos, mask_brdy} <= 2'b00;
        end else if (wr_pulse) begin
            if (!addr) regnum <= din;
            else if (regnum == 8'h04 && !din[7]) {mask_eos, mask_brdy} <= din[4:3];
        end
    end

    wire eos, brdy, playing;
    y8950_adpcm #(.SHIFT(SHIFT)) adpcm (
        .clk(clk), .rst(rst | ~adpcm_en), .cen(cen),
        .wr(wr_pulse && addr), .regnum(regnum), .din(din),
        .eos(eos), .brdy(brdy), .playing(playing), .pcm(pcm),
        .rom_addr(rom_addr), .rom_req(rom_req), .rom_ack(rom_ack), .rom_data(rom_data)
    );

    //estado: IRQ, T1, T2, EOS, BUF_RDY, 0, 0, PCM_BSY
    wire st_eos  = eos  & ~mask_eos;
    wire st_brdy = brdy & ~mask_brdy;
    wire irq = ~fm_irq_n | (ADPCM_IRQ & (st_eos | st_brdy));   //temporizadores ya enmascarados
    assign irq_n = adpcm_en ? ~irq : fm_irq_n;
    assign dout  = adpcm_en ? {irq, fm_dout[6:5], st_eos, st_brdy, 2'b00, playing} : fm_dout;

    //suma digital antes del DAC (YM3014), con saturacion
    wire signed [16:0] total = 17'(fm_snd) + (adpcm_en ? 17'(pcm) : 17'sd0);
    assign snd = total >  17'sd32767 ?  16'sd32767 :
                 total < -17'sd32768 ? -16'sd32768 : total[15:0];
endmodule
`default_nettype wire
