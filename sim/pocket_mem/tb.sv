// Pocket external memory test: downloads a random ROM image through ikari_memory, then reads
// it back with the address cadence of the video hardware and checks every value at the
// moment the core samples it (24 clocks of 53.6 MHz after a sprite address changes).
`timescale 1ns/1ps
module tb;
    reg clk107 = 0; always #4.664 clk107 = ~clk107;
    reg clk = 0; always @(posedge clk107) clk <= ~clk;

    reg locked = 0, loaded = 0, dl_wr = 0;
    reg [27:0] dl_addr; reg [7:0] dl_data;
    reg [14:0] a16 = 0; reg [15:0] a32 = 0;
    reg bg_req = 0, ad_req = 0; reg [23:0] bg_addr = 0, ad_addr = 0;
    wire [23:0] d16, d32; wire bg_ack, ad_ack, ready; wire [15:0] bg_data; wire [7:0] ad_data;
    wire [15:0] dq, sdq; wire [12:0] da; wire [1:0] dba, dqm; wire ras_n, cas_n, we_n, cke;
    wire [16:0] sa; wire oe_n, swe_n, ub_n, lb_n;

    ikari_memory dut (.clk(clk), .clk_sdram(clk107), .pll_locked(locked), .sdram_ready(ready), .rom_loaded(loaded),
        .dl_wr(dl_wr), .dl_addr(dl_addr), .dl_data(dl_data),
        .gfx16_addr(a16), .gfx16_data(d16), .gfx32_addr(a32), .gfx32_data(d32),
        .bg_req(bg_req), .bg_ack(bg_ack), .bg_addr(bg_addr), .bg_data(bg_data),
        .ad_req(ad_req), .ad_ack(ad_ack), .ad_addr(ad_addr), .ad_data(ad_data),
        .dram_dq(dq), .dram_a(da), .dram_ba(dba), .dram_dqm(dqm), .dram_ras_n(ras_n), .dram_cas_n(cas_n),
        .dram_we_n(we_n), .dram_cke(cke),
        .sram_a(sa), .sram_dq(sdq), .sram_oe_n(oe_n), .sram_we_n(swe_n), .sram_ub_n(ub_n), .sram_lb_n(lb_n));

    // SDRAM model: samples on the falling edge (180 degree clock), CL=3, burst 2
    reg [15:0] mem [0:(1<<20)-1];
    reg [12:0] row [0:3];
    reg [23:0] rd_a; integer rd_cnt = 99; reg drive = 0; reg [15:0] q;
    assign dq = drive ? q : 16'hZZZZ;
    always @(negedge clk107) begin
        rd_cnt = rd_cnt + 1;
        drive <= 0;
        if (rd_cnt == 3) begin drive <= 1; q <= mem[rd_a[19:0]]; end
        if (rd_cnt == 4) begin drive <= 1; q <= mem[{rd_a[19:1], ~rd_a[0]}]; end
        case ({ras_n, cas_n, we_n})
            3'b011: row[dba] = da;
            3'b101: begin rd_a = {dba[0], row[dba], da[9:0]}; rd_cnt = 0; end
            3'b100: begin : w
                reg [23:0] wa; wa = {dba[0], row[dba], da[9:0]};
                if (!dqm[0]) mem[wa[19:0]][7:0]  = dq[7:0];
                if (!dqm[1]) mem[wa[19:0]][15:8] = dq[15:8];
            end
            default: ;
        endcase
    end

    // SRAM model, 55 ns access
    reg [7:0] sl [0:131071], sh [0:131071];
    wire [16:0] sa_d; assign #55 sa_d = sa;
    assign sdq = (!oe_n && swe_n) ? ((sa_d === sa) ? {sh[sa_d], sl[sa_d]} : 16'hDEAD) : 16'hZZZZ;
    always @(posedge swe_n) begin
        if (!lb_n) sl[sa] = sdq[7:0];
        if (!ub_n) sh[sa] = sdq[15:8];
    end

    reg [7:0] rom [0:(1<<20)-1];
    integer i, k, errors = 0, checks = 0, n16 = 0;

    task send(input integer addr);
        begin
            @(posedge clk); dl_wr <= 1; dl_addr <= addr; dl_data <= rom[addr];
            @(posedge clk); dl_wr <= 0;
            repeat (9) @(posedge clk);
        end
    endtask

    function [23:0] exp16(input [14:0] a);
        exp16 = {rom[20'h80000 + a], rom[20'h70000 + a], rom[20'h60000 + a]};
    endfunction
    function [23:0] exp32(input [15:0] a);
        exp32 = {rom[20'hB0000 + a], rom[20'hA0000 + a], rom[20'h90000 + a]};
    endfunction

    // a sample of each region: the low addresses and the last ones
    function integer pick(input integer j, input integer size);
        pick = (j < 1024) ? j : size - 2048 + j;
    endfunction

    initial begin
        for (i = 0; i < (1<<20); i = i + 1) rom[i] = $urandom;
        repeat (4) @(posedge clk); locked = 1;
        wait (ready);
        for (k = 0; k < 2048; k = k + 1) begin
            send(20'h40000 + pick(k, 'h20000));
            send(20'hE0000 + pick(k, 'h20000));
            for (i = 0; i < 3; i = i + 1) begin
                send(20'h60000 + i*'h10000 + pick(k, 'h8000));
                send(20'h90000 + i*'h10000 + pick(k, 'h10000));
            end
        end
        loaded = 1;
        repeat (100) @(posedge clk);

        fork
            begin : sprites        // new addresses every 32 clocks, sampled 24 later
                for (k = 0; k < 20000; k = k + 1) begin
                    a16 <= pick($urandom_range(2047), 'h8000);
                    a32 <= pick($urandom_range(2047), 'h10000);
                    repeat (24) @(posedge clk);
                    checks = checks + 2;
                    if (d16 !== exp16(a16)) begin errors = errors + 1; if (errors < 8) $display("g16 %h: %h != %h", a16, d16, exp16(a16)); end
                    if (d32 !== exp32(a32)) begin errors = errors + 1; if (errors < 8) $display("g32 %h: %h != %h", a32, d32, exp32(a32)); end
                    repeat (8) @(posedge clk);
                end
            end
            begin : background     // same cadence, out of phase at random
                integer j, b;
                for (j = 0; j < 19000; j = j + 1) begin
                    b = pick($urandom_range(2047), 'h20000) & ~1;
                    bg_addr <= b >> 1; bg_req <= ~bg_ack;
                    repeat (20) @(posedge clk);
                    checks = checks + 1;
                    if (bg_req !== bg_ack || bg_data !== {rom[20'h40000+b], rom[20'h40001+b]}) begin
                        errors = errors + 1; if (errors < 8) $display("bg %h: %h", b, bg_data); end
                    repeat (12 + $urandom_range(3)) @(posedge clk);
                end
            end
            begin : adpcm
                integer j, b;
                for (j = 0; j < 6000; j = j + 1) begin
                    b = pick($urandom_range(2047), 'h20000);
                    ad_addr <= b; ad_req <= ~ad_ack;
                    repeat (40) @(posedge clk);
                    checks = checks + 1;
                    if (ad_req !== ad_ack || ad_data !== rom[20'hE0000+b]) begin
                        errors = errors + 1; if (errors < 8) $display("adpcm %h: %h", b, ad_data); end
                    repeat ($urandom_range(60)) @(posedge clk);
                end
            end
        join
        $display("%0d checks, %0d errors: %s", checks, errors, errors ? "FAIL" : "PASS");
        if (errors) $fatal(1);
        $finish;
    end
endmodule
