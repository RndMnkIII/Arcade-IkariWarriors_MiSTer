//y8950_adpcm.sv
//Seccion ADPCM del Yamaha Y8950 (MSX-AUDIO): reproduccion desde memoria externa.
//Comportamiento verificado contra ymfm (motor de MAME), ver sim/y8950.
//No implementado (sin uso en la placa arcade): grabacion, datos por CPU,
//lectura de memoria por el registro 0Fh, DAC directo y puertos de E/S.
//SPDX-License-Identifier: GPL-3.0-or-later
`default_nettype none
`timescale 1ns/10ps

module y8950_adpcm #(
    parameter SHIFT = 10  //atenuacion de salida para la escala de jtopl
)(
    input  wire               clk,
    input  wire               rst,
    input  wire               cen,       //4 MHz (reloj maestro del chip)
    input  wire               wr,        //pulso de un ciclo: escritura de registro
    input  wire         [7:0] regnum,
    input  wire         [7:0] din,
    output reg                eos,
    output reg                brdy,
    output reg                playing,   //PCM BSY
    output reg signed  [15:0] pcm,
    //memoria de muestras (handshake por conmutacion)
    output reg         [23:0] rom_addr,
    output reg                rom_req = 1'b0,
    input  wire               rom_ack,
    input  wire         [7:0] rom_data
);
    //registros
    reg        execute, record, external_mem, repeat_on, rom_sel, dram8;
    reg [15:0] start_addr, end_addr, delta_n;
    reg  [7:0] level;

    //estado del canal
    reg        active;      //"playing" interno
    reg        latch_pend;  //direccion de inicio pendiente de cargar
    reg        step_pend;   //evaluar peticion de byte
    reg        fetching, discard;
    reg [23:0] cur;
    reg [15:0] buffer;      //hasta 4 nibbles, el mas antiguo en [15:12]
    reg  [2:0] nibbles;
    reg [15:0] position;
    reg signed [15:0] acc, out_s, prev_s;
    reg [14:0] step;

    //una muestra cada 72 ciclos (55,5 kHz)
    reg [6:0] div;
    wire tick = cen && div == 7'd71;
    always @(posedge clk) begin
        if (rst)      div <= 7'd0;
        else if (cen) div <= tick ? 7'd0 : div + 7'd1;
    end

    //avance de posicion
    wire [16:0] pos_next = {1'b0, position} + {1'b0, delta_n};

    //decodificacion del nibble
    wire  [3:0] nib = buffer[15:12];
    wire [18:0] diff_full = {nib[2:0], 1'b1} * step;
    wire signed [17:0] diff = {2'b00, diff_full[18:3]};
    wire signed [17:0] sum  = nib[3] ? 18'(acc) - diff : 18'(acc) + diff;
    wire signed [15:0] acc_next = sum >  18'sd32767 ?  16'sd32767 :
                                  sum < -18'sd32768 ? -16'sd32768 : sum[15:0];
    reg [7:0] scale;
    always @(*) case (nib[2:0])
        3'd4:    scale = 8'd77;
        3'd5:    scale = 8'd102;
        3'd6:    scale = 8'd128;
        3'd7:    scale = 8'd153;
        default: scale = 8'd57;
    endcase
    wire [22:0] step_full = step * scale;
    wire [16:0] step_raw  = step_full[22:6];
    wire [14:0] step_next = step_raw < 17'd127   ? 15'd127   :
                            step_raw > 17'd24576 ? 15'd24576 : step_raw[14:0];

    //direcciones: unidades de 32 bytes (ROM / DRAM x8) o 4 bytes (DRAM x1)
    wire        wide     = rom_sel | dram8;
    wire [23:0] start_b  = wide ? {3'd0, start_addr, 5'd0} : {6'd0, start_addr, 2'd0};
    wire [23:0] fetch_a  = latch_pend ? (external_mem ? start_b : 24'd0) : cur;
    wire        unit_end = wide ? &rom_addr[4:0] : &rom_addr[1:0];
    wire [23:0] unit     = wide ? {5'd0, rom_addr[23:5]} : {2'd0, rom_addr[23:2]};
    wire        hit_end  = unit_end && unit == {8'd0, end_addr};

    //bufer tras anadir un byte
    wire [15:0] buf_app = buffer | ({rom_data, 8'h00} >> {nibbles[1:0], 2'b00});
    wire  [2:0] nib_app = nibbles + 3'd2;

    always @(posedge clk) begin
        if (rst) begin
            {execute, record, external_mem, repeat_on, rom_sel, dram8} <= '0;
            {start_addr, end_addr, delta_n, level} <= '0;
            {eos, playing, active, latch_pend, step_pend} <= '0;
            brdy <= 1'b1;
            {buffer, nibbles, position, cur, acc, out_s, prev_s} <= '0;
            step <= 15'd127;
            //una lectura en curso se completa y se descarta
            fetching <= rom_req != rom_ack;
            discard  <= rom_req != rom_ack;
        end else begin
            step_pend <= 1'b0;

            //reloj de muestra
            if (tick) begin
                if (!execute || record || !active) begin
                    prev_s   <= out_s;
                    position <= '0;
                    active   <= 1'b0;
                end else begin
                    position <= pos_next[15:0];
                    if (pos_next[16]) begin
                        step_pend <= 1'b1;
                        if (nibbles != 3'd0) begin
                            buffer  <= {buffer[11:0], 4'h0};
                            nibbles <= nibbles - 3'd1;
                            prev_s  <= out_s;
                            out_s   <= acc_next;
                            if (nibbles == 3'd1) begin //fin de muestra
                                acc  <= '0;
                                step <= 15'd127;
                                eos  <= 1'b1;
                                if (!repeat_on) active <= 1'b0;
                            end else begin
                                acc  <= acc_next;
                                step <= step_next;
                            end
                        end
                    end
                end
            end

            //peticion del siguiente byte
            if (step_pend && active && external_mem && nibbles < 3'd3 && !fetching) begin
                rom_addr   <= fetch_a;
                cur        <= fetch_a;
                latch_pend <= 1'b0;
                rom_req    <= ~rom_req;
                fetching   <= 1'b1;
            end

            //llegada del byte
            if (fetching && rom_req == rom_ack) begin
                fetching <= 1'b0;
                discard  <= 1'b0;
                if (!discard) begin
                    if (hit_end) begin
                        //las 3 ultimas muestras no se reproducen
                        buffer  <= buf_app << 12;
                        nibbles <= nib_app > 3'd3 ? nib_app - 3'd3 : 3'd0;
                        if (repeat_on) cur <= external_mem ? start_b : 24'd0;
                    end else begin
                        buffer  <= buf_app;
                        nibbles <= nib_app;
                        cur     <= (unit_end && unit == 24'h00FFFF) ? 24'd0 : cur + 24'd1;
                    end
                end
            end

            //escritura de registros (tiene prioridad)
            if (wr) case (regnum)
                8'h04: if (din[4]) eos <= 1'b0;
                8'h07: begin
                    {execute, record, external_mem, repeat_on} <= din[7:4];
                    brdy   <= 1'b1;
                    active <= 1'b0;
                    step_pend <= 1'b0;
                    if (din[0]) begin
                        if (active) eos <= 1'b1;
                    end else begin
                        playing    <= 1'b0;
                        latch_pend <= 1'b1;
                        if (fetching) discard <= 1'b1;
                        if (din[7]) begin
                            {buffer, nibbles, position, acc, out_s} <= '0;
                            step    <= 15'd127;
                            playing <= 1'b1;
                            active  <= 1'b1;
                            eos     <= 1'b0;
                        end
                    end
                end
                8'h08: {dram8, rom_sel} <= din[1:0];
                8'h09: start_addr[7:0]  <= din;
                8'h0A: start_addr[15:8] <= din;
                8'h0B: end_addr[7:0]    <= din;
                8'h0C: end_addr[15:8]   <= din;
                8'h10: delta_n[7:0]     <= din;
                8'h11: delta_n[15:8]    <= din;
                8'h12: level            <= din;
                default: ;
            endcase
        end
    end

    //interpolacion lineal y volumen
    wire signed [17:0] w_new = {2'b00, position};
    wire signed [17:0] w_old = 18'sd65536 - w_new;
    wire signed [33:0] mix = prev_s * w_old + out_s * w_new;
    wire signed [15:0] interp = mix[31:16];
    wire signed [24:0] vol = interp * $signed({1'b0, level});
    always @(posedge clk) pcm <= 16'(vol >>> SHIFT);
endmodule
`default_nettype wire
