derive_pll_clocks
derive_clock_uncertainty

# P2i Lab (rstok, 2026-12-31): THE END OF A RESET IS A TIMED SIGNAL. cpu_reset_n, reset_sync_r and boot_done were cut from the timing analysis here, so the
# router could give them any way at all, up to two and a half periods: a register that the reset clears could keep a wrong value when its write enable fell
# a clock behind its clear (DR7 took FFFFEFFFh that way in a build of the Fast core).

# The segmentation adder (seg_linear) reaches the early-read accept
# (early_rd_present) only through the mem_linear_addr mux's complex/microcode
# leg, but early_rd_present requires the NON-complex demand leg (linear_early).
# Those are mutually exclusive (complex vs !complex), so seg_linear ->
# early_rd_present is a false path -- yet it otherwise dominates the worst
# cones across most sweep seeds.  Cut it so STA ranks on real datapaths.
set_false_path -through [get_nets {*seg_unit|Add0*}] \
               -through [get_nets {*early_rd_present*}]

# P2i Lab: the fitter alone aims at 13.5 ns for the CPU's clock, a period that its paths can reach; the timing report (quartus_sta) takes the real clock
if {[info exists ::TimeQuestInfo(nameofexecutable)] && $::TimeQuestInfo(nameofexecutable) eq "quartus_fit"} {
    set_max_delay -from [get_clocks {emu|pll|pll_inst|altera_pll_i|general[0].gpll~PLL_OUTPUT_COUNTER|divclk}] -to [get_clocks {emu|pll|pll_inst|altera_pll_i|general[0].gpll~PLL_OUTPUT_COUNTER|divclk}] 13.500
}

# P2i Lab (ramheld, 2026-12-23): the installed RAM's size and the SDRAM module's size stand still from one full reset of the machine to the next
# (system.sv; Main sends the module's size before it lets the first reset go).
set_false_path -from [get_registers {*ram_size_held*}]
set_false_path -from [get_registers {*z486_cpu|ram_size_r*}]
set_false_path -from [get_registers {*hps_io|sdram_sz*}]
