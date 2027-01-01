derive_pll_clocks
derive_clock_uncertainty

# P2i Lab (rstok, 2026-12-31): THE END OF A RESET IS A TIMED SIGNAL. cpu_reset_n, reset_sync_r and boot_done were cut from the timing analysis here, so the
# router could give them any way at all: up to two and a half periods. A register that the reset clears has the reset in two places, its clear and its write
# enable: when the enable fell one clock behind the clear, the register kept whatever stood at its input. DR7 took FFFFEFFFh that way (all ones stand there
# in a reset): nothing shows it in real mode, but the first MOV DR7 of a program gives a debug exception, and so does an access of a breakpoint's address.

# The segmentation adder (seg_linear) reaches the early-read accept
# (early_rd_present) only through the mem_linear_addr mux's complex/microcode
# leg, but early_rd_present requires the NON-complex demand leg (linear_early).
# Those are mutually exclusive (complex vs !complex), so seg_linear ->
# early_rd_present is a false path -- yet it otherwise dominates the worst
# cones across most sweep seeds.  Cut it so STA ranks on real datapaths.
set_false_path -through [get_nets {*seg_unit|Add0*}] \
               -through [get_nets {*early_rd_present*}]

# P2i Lab: for the fitter only, a period that the CPU clock's paths can reach (quartus_sta signs off with the real one)
if {[info exists ::TimeQuestInfo(nameofexecutable)] && $::TimeQuestInfo(nameofexecutable) eq "quartus_fit"} {
    set_max_delay -from [get_clocks {emu|pll|pll_inst|altera_pll_i|general[0].gpll~PLL_OUTPUT_COUNTER|divclk}] -to [get_clocks {emu|pll|pll_inst|altera_pll_i|general[0].gpll~PLL_OUTPUT_COUNTER|divclk}] 13.600
    # P2i Lab (2026-12-27, 2026-12-29): EACH KIND OF END POINT HAS ITS OWN LIMIT, what the cores that run on the board show for it, less a quarter of a nanosecond: so the
    # fitter works at whatever is nearest to its limit. The pins that a register's name does not tell (clock enables) are named themselves.
    set p2i_ck {emu|pll|pll_inst|altera_pll_i|general[0].gpll~PLL_OUTPUT_COUNTER|divclk}
    # (rstok) the end of the processor's reset: every place that it reaches
    set_max_delay -from [get_registers {*system:core|cpu_reset_n*}] -to [get_clocks $p2i_ck] 12.900
    # the microcode ROM: port B's enable, the addresses of its two halves
    set_max_delay -from [get_clocks $p2i_ck] -to [get_registers {*ucrom_*ENABLE*}] 12.420
    set_max_delay -from [get_clocks $p2i_ck] -to [get_registers {*ucrom_lo*address_reg*}] 13.130
    set_max_delay -from [get_clocks $p2i_ck] -to [get_registers {*ucrom_hi*address_reg*}] 13.230
    # the registers of D2: their enables
    set_max_delay -from [get_clocks $p2i_ck] -through [get_pins -compatibility_mode {*microsequencer_inst|pb_entry_r*|ena *decoder_inst|skel*|ena *address_unit_inst|ea_*|ena *z486_cpu|i.*|ena *z486_cpu|shp_*|ena *z486_cpu|i_fb_entry_r*|ena}] 13.090
    # the decoder's tables, the kept jump targets, the coprocessor's registers, the queue of writes to the video memory
    set_max_delay -from [get_clocks $p2i_ck] -to [get_registers {*decoder_inst|altsyncram:entry_rom*address_reg*}] 13.210
    set_max_delay -from [get_clocks $p2i_ck] -to [get_registers {*prefetch_inst|*portb_re_reg*}] 12.350
    set_max_delay -from [get_clocks $p2i_ck] -to [get_registers {*x87*address_reg*}] 12.560
    set_max_delay -from [get_clocks $p2i_ck] -to [get_registers {*bus_unit_inst|*datain*}] 12.560
    # the caches and the pages' memory
    set_max_delay -from [get_clocks $p2i_ck] -to [get_registers {*|l1_cache:dcache_inst|altsyncram:data_way*|*datain*}] 12.830
    set_max_delay -from [get_clocks $p2i_ck] -to [get_registers {*icache_inst|altsyncram:data_way*|*datain*}] 12.750
    set_max_delay -from [get_clocks $p2i_ck] -to [get_registers {*z486_cpu|*porta_we_reg*}] 12.600
    set_max_delay -from [get_clocks $p2i_ck] -to [get_registers {*vipt_tlb*datain*}] 13.000
    set_max_delay -from [get_clocks $p2i_ck] -to [get_registers {*|l1_cache:dcache_inst|altsyncram:tag_way*|*address_reg*}] 12.850
    set_max_delay -from [get_clocks $p2i_ck] -to [get_registers {*|l1_cache:dcache_inst|altsyncram:data_way*|*address_reg*}] 13.400
    set_max_delay -from [get_clocks $p2i_ck] -to [get_registers {*vipt_tlb*address_reg*}] 13.450
    # (2026-12-29) the kept jump targets' data and write enable, the decoder's read enable: behind the general lines for them, which they replace
    set_max_delay -from [get_clocks $p2i_ck] -to [get_registers {*prefetch_inst|*datain*}] 11.930
    set_max_delay -from [get_clocks $p2i_ck] -to [get_registers {*prefetch_inst|*porta_we_reg*}] 12.180
    set_max_delay -from [get_clocks $p2i_ck] -to [get_registers {*decoder_inst|*portb_re_reg*}] 12.140
}

set_false_path -from [get_registers {*ram_size_held*}]
set_false_path -from [get_registers {*z486_cpu|ram_size_r*}]
set_false_path -from [get_registers {*hps_io|sdram_sz*}]

# P2i Lab (2026-12-29, z486.sv "indw"): no microcode word that writes memory has IND (IRF2) as its source (simulation check "P2I INDW" for every word that runs), so the way from
# IND through the source tree to the registers of a store's data is not used. The source's selects, which are used, stay.
set_false_path -from [get_registers {*address_unit_inst|ind_own_c_r* *address_unit_inst|issue_ind_r* *address_unit_inst|exec_ind_r*}] \
               -through [get_nets {*data_unit_inst|st_n2*}] \
               -to [get_registers {*dcache_inst|req_raw_r* *bus_unit_inst|ext_raw_r*}]
