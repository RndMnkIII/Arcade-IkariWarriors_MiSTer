# IkariWarriors for Analogue Pocket - core timing constraints
# Author: @RndMnkIII
#
# Read by apf/apf_constraints.sdc after it has created clk_74a / clk_74b /
# bridge_spiclk and run derive_pll_clocks.

# ------------------------------------------------------------------ clocks
set pll_path {ic|mp1|mf_pllbase_inst|altera_pll_i}
set clk_core     [get_clocks -nowarn "${pll_path}|cyclonev_pll|counter\[0\].output_counter|divclk"]
set clk_sdram    [get_clocks -nowarn "${pll_path}|cyclonev_pll|counter\[1\].output_counter|divclk"]
set clk_sdram_ps [get_clocks -nowarn "${pll_path}|cyclonev_pll|counter\[2\].output_counter|divclk"]
set clk_vid      [get_clocks -nowarn "${pll_path}|cyclonev_pll|counter\[3\].output_counter|divclk"]
set clk_vid90    [get_clocks -nowarn "${pll_path}|cyclonev_pll|counter\[4\].output_counter|divclk"]

# an empty collection would turn the lines below into silent no-ops
foreach {name c} [list core $clk_core sdram $clk_sdram sdram_ps $clk_sdram_ps vid $clk_vid vid90 $clk_vid90] {
    if {[get_collection_size $c] == 0} {
        post_message -type error "core_constraints.sdc: PLL output '$name' not found under $pll_path"
    }
}

create_generated_clock -name dram_clk_pin \
    -source [get_pins "${pll_path}|cyclonev_pll|counter\[2\].output_counter|divclk"] \
    [get_ports {dram_clk}]

# Timed at the native speed (53.6 MHz), the fastest one; NTSC lowers all clocks together.
# The PLL outputs are one synchronous group (core <-> 2x core, core -> core / 8);
# clk_74a is unrelated and crossed only by synchronisers and dcfifos.
set_clock_groups -asynchronous \
    -group [get_clocks {clk_74a}] \
    -group [get_clocks {clk_74b}] \
    -group [get_clocks {bridge_spiclk}] \
    -group [add_to_collection [get_clocks "${pll_path}|*"] [get_clocks {dram_clk_pin}]]

# ------------------------------------------------------------------ SDRAM
# AS4C32M16, CL = 3 at 107.2 MHz: tAC 5.4, tOH 2.7, setup 1.5, hold 0.8 (ns)
set sdr_out [get_ports {dram_a[*] dram_ba[*] dram_dqm[*] dram_ras_n dram_cas_n dram_we_n dram_dq[*]}]
set_output_delay -clock dram_clk_pin -max 1.7  $sdr_out
set_output_delay -clock dram_clk_pin -min -1.0 $sdr_out
set_input_delay  -clock dram_clk_pin -max 5.8  [get_ports {dram_dq[*]}]
set_input_delay  -clock dram_clk_pin -min 2.7  [get_ports {dram_dq[*]}]
# read data is captured on the second clk_sdram edge after the device launches it
set_multicycle_path -from [get_clocks {dram_clk_pin}] -to $clk_sdram -setup -end 2
set_multicycle_path -from [get_clocks {dram_clk_pin}] -to $clk_sdram -hold  -end 1
set_false_path -to [get_ports {dram_cke}]

# ------------------------------------------------------------ SRAM, PSRAM
# SRAM: asynchronous, every access lasts 5 cycles of 53.6 MHz (93 ns for a 55 ns part)
set_false_path -to   [get_ports {sram_a[*] sram_dq[*] sram_oe_n sram_we_n sram_ub_n sram_lb_n}]
set_false_path -from [get_ports {sram_dq[*]}]
set_false_path -to   [get_ports {cram0_* cram1_*}]
set_false_path -from [get_ports {cram0_dq[*] cram1_dq[*] cram0_wait cram1_wait}]
