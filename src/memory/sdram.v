// Simple SDRAM controller for Tang and MiSTer SDRAM module
// nand2mario
//
// 2024.10: initial version.
// 2025.08: convert to 32-bit with burst read support.
// 2026.04: derive SDRAM timing from FREQ up to 133MHz
// 2026.11 (P2i Lab): open pages. A bank keeps its row open after an access, so the next
//   access to the same row starts with its READ or WRITE: no ACT, no tRCD, no auto precharge.
//   A different row of an open bank is precharged first (once tRAS and tWR allow it), then
//   activated. Every rule is kept by per-bank counters (tRAS, tWR before a PRECHARGE; tRP, tRC
//   before an ACT; tRCD before a READ / WRITE) and a per-chip one (tRRD); a refresh first
//   precharges every bank. The bank is taken from the address bits just above the row's
//   columns (BANK_INTERLEAVE = 1), so that neighbouring 2 KB blocks (1 KB on a 32 MB module) sit
//   in different banks and the code, the stack and the data of a program rarely share a bank
//   with another row open. The read data is taken CAS + 2 cycles after each READ command, as
//   before (counted per command, so a READ may start in any cycle).
// 2026.12 (P2i Lab): byte masks on every board (dqmw). A MiSTer module has no separate mask
//   wires: its chips' DQMH / DQML pins are wired to A12 / A11, which a READ or a WRITE leaves
//   free. A WRITE puts the inverted byte enables there (and on the DQM pins, for a board that
//   wires them), so a byte or a 3-byte write costs no more than a full one; it used to read the
//   halves it changed first. A READ keeps both low: its data is not masked.
//   The registers that drive the SDRAM pins use no synchronous load / clear, so that the fitter
//   always packs them into the pins' I/O cells (see SDRAM_PIN_REG below).
//
// This is a 32-bit, low-latency controller for 32/64/128MB MiSTer SDRAM
// modules. A 128MB module contains two complementary-CS 64MB chips.
//
// - Read burst of at most 15 32-bit dwords. Bursts must not cross a row boundary.
// - Write is always a single 32-bit word with byte-enable support. No burst write.
// - Refresh is done automatically every ~7.8us when idle and refresh_allowed==1.
// - A request is accepted with a 1-cycle ready pulse; the requester sees it on the next clock
//   edge and drops or changes its request after it, or after one more cycle (system.sv's boot
//   copier shows the accepted write once more), so the next request is taken three edges after
//   an acceptance at the earliest: in IDLE, or beside a read's last word.

// P2i Lab: under SDRAM_HWSIM (the Verilator harness with src/memory/sdram_hwsim.v) this
// controller is sdram_ctrl, inside the harness's module sdram.
`ifdef SDRAM_HWSIM
module sdram_ctrl
`else
module sdram
`endif
#(
    parameter         FREQ = 64_800_000,
    parameter         HAS_DQM = 1'b1,     // 0: MiSTer modules, the chips' DQM pins are wired to A12 / A11
    parameter         FAST_GRADE = 1'b1,  // 1: Alliance -6 speed grade, 0: -7 speed grade
    parameter         BANK_INTERLEAVE = 1'b1,
    // P2i Lab (fastrd): 1 = a read costs two cycles less. Its first READ command goes to the pins
    // with the request's acceptance when its bank has a row open (the rows are compared beside it:
    // another row's half is dropped), and a dword is answered in the cycle its high half is in
    // dq_r instead of the one after. The Fast core takes 1; the 486 core keeps the former timing.
`ifdef P2I_CORE_FAST
    parameter bit     FAST_READ = 1'b1,
`else
    parameter bit     FAST_READ = 1'b0,
`endif
    // P2i Lab (bankx): 1 = on a 64/128MB module each bank bit, and on a 128MB one the chip too, is
    // an XOR of one of the three address bits just above the columns and of three bits of the row.
    // With the plain split two streams a multiple of 8 KB apart (a copy's source and destination,
    // a program's code and its data) share a bank and close each other's row at every change, and
    // a 128MB module keeps only four rows open below 64 MB, where every program of today lives.
    // The row holds every bit the XORs use, so each address keeps a place of its own. Nothing
    // outside the controller sees the split. The 486 core keeps the former one.
`ifdef P2I_CORE_FAST
    parameter bit     BANK_HASH = 1'b1,
`else
    parameter bit     BANK_HASH = 1'b0,
`endif
    // P2i Lab (bisel, timing only, 2026-12-17): 1 = port 0's request also comes with its sources
    // apart (src_v0, src_s0, src_a0): the bank of each one's address and whether it has a row open
    // are found side by side, the source selects last. From the selected address, the XORs of the
    // bank and the look at the open banks stood between the CPU's request registers and the early
    // READ's command register, which sits in a pin's I/O cell, far away.
    parameter bit     SRC_BANK = 1'b0
)
(
    // SDRAM side interface (16-bit data bus)
    inout      [15:0] SDRAM_DQ,
    output     [12:0] SDRAM_A,
    output     [1:0]  SDRAM_DQM,
    (* altera_attribute = "-name ALLOW_SYNCH_CTRL_USAGE OFF" *)
    output reg [1:0]  SDRAM_BA,
    output            SDRAM_nWE,
    output            SDRAM_nRAS,
    output            SDRAM_nCAS,
    (* altera_attribute = "-name ALLOW_SYNCH_CTRL_USAGE OFF" *)
    output reg        SDRAM_nCS,
    output            SDRAM_CKE,    // always 1

    // Logic side interface (32-bit)
    input             clk,
    input             resetn,
    input             nce,            // for x2 wrapper, 1: do not accept new request or auto-refresh
    input             refresh_allowed,      // set to 1 to allow auto-refresh
    output            busy,
    input       [1:0] sdram_size,    // 1/2/3 = 32/64/128MB; 0 uses 32MB geometry

    // 3 requesters: DMA (1) before CPU (0), then auxiliary (2).
    input             valid0,       // request valid (held until ready)
    output            ready0,       // 1-cycle pulse: request accepted
    input             wr0,          // 1: write (single dword), 0: read
    input      [26:0] addr0,        // byte address (bits [1:0] ignored)
    input      [31:0] din0,         // 32-bit write data
    output     [31:0] dout0,        // 32-bit read data
    input       [3:0] be0,          // byte enable
    output            resp_valid0,  // pulses when a 32-bit read word is ready
    input       [3:0] burst_cnt0,   // read burst dwords (max 15)
    input             burst_wrap0,  // 4-dword line read: from the requested dword on, first XOR n in the Fast core, first + n in the 486 core (xord)
    output            burst_done0,  // pulses when read burst completes
    // (bisel) SRC_BANK = 1 only. At most one source at a time:
    input       [3:0] src_v0,       // the sources of valid0 (valid0 = one of them)
    input       [3:0] src_s0,       // the source whose address addr0 is, whether it asks for this memory or not
    input      [67:0] src_a0,       // bits 26:10 of each one's address (source k: bits 17k+16:17k)

    input             valid1,
    output            ready1,
    input             wr1,
    input      [26:0] addr1,
    input      [31:0] din1,
    output     [31:0] dout1,
    input       [3:0] be1,
    output            resp_valid1,
    input       [3:0] burst_cnt1,
    input             burst_wrap1,
    output            burst_done1,

    input             valid2,
    output            ready2,
    input             wr2,
    input      [26:0] addr2,
    input      [31:0] din2,
    output     [31:0] dout2,
    input       [3:0] be2,
    output            resp_valid2,
    input       [3:0] burst_cnt2,
    input             burst_wrap2,
    output            burst_done2
);

function integer ns_to_cycles;
    input integer ns;
    integer prod;
    begin
        prod = ns * ((FREQ + 999) / 1000);
        ns_to_cycles = (prod + 1_000_000 - 1) / 1_000_000;
        if (ns_to_cycles < 1)
            ns_to_cycles = 1;
    end
endfunction

// localparam integer FREQ66 = 66_000_000;
localparam integer FREQ66 = 75_000_000;   // pushing the edge
localparam integer T_RP_NS = FAST_GRADE ? 18 : 21;
localparam integer T_RCD_NS = FAST_GRADE ? 18 : 21;
localparam integer T_RC_NS = FAST_GRADE ? 60 : 63;
localparam integer T_WR_NS = FAST_GRADE ? 12 : 14;
localparam integer T_RAS_NS = 42;
localparam integer T_RRD_NS = FAST_GRADE ? 12 : 14;

localparam integer CAS_I   = (FREQ <= 100_000_000) ? 2 : 3;
localparam integer T_WR_I  = (FREQ <= FREQ66) ? 1 : ns_to_cycles(T_WR_NS);
localparam integer T_MRD_I = 2;
localparam integer T_RP_I  = (FREQ <= FREQ66) ? 1 : ns_to_cycles(T_RP_NS);
localparam integer T_RCD_I = (FREQ <= FREQ66) ? 1 : ns_to_cycles(T_RCD_NS);
localparam integer T_RC_I  = (FREQ <= FREQ66) ? 4 : ns_to_cycles(T_RC_NS);
localparam integer T_RAS_I = (FREQ <= FREQ66) ? 3 : ns_to_cycles(T_RAS_NS);
localparam integer T_RRD_I = (FREQ <= FREQ66) ? 1 : ns_to_cycles(T_RRD_NS);
// a READ's data reaches dq_r CAS + 1 cycles after the command; it is taken the cycle after
localparam integer RD_LAT  = CAS_I + 2;

localparam [3:0] CAS   = CAS_I[3:0];
localparam [3:0] T_WR  = T_WR_I[3:0];
localparam [3:0] T_MRD = T_MRD_I[3:0];
localparam [3:0] T_RP  = T_RP_I[3:0];
localparam [3:0] T_RCD = T_RCD_I[3:0];
localparam [3:0] T_RC  = T_RC_I[3:0];
localparam [3:0] T_RAS = T_RAS_I[3:0];
localparam [3:0] T_RRD = T_RRD_I[3:0];

generate
if (FREQ > 133_000_000) begin : gen_freq_check
    initial
        $error("ERROR: This timing table is only characterized up to 133MHz.");
end
endgenerate

reg busy_buf = 1'b1;
reg nce_r;
always @(posedge clk) nce_r <= nce;
reg busy_r;
always @(posedge clk) busy_r <= busy;
assign busy = ~nce_r ? busy_buf : busy_r;    // use busy_buf value the next cycle of CE

// The registers that drive the SDRAM pins must sit in the pins' I/O cells (FAST_OUTPUT_REGISTER,
// FAST_OUTPUT_ENABLE_REGISTER), or the command, address and data reach the chip later than its
// clock edge allows (SDRAM_CLK is only half a cycle after clk). An I/O cell register has no
// synchronous load: if synthesis builds one of these registers with a synchronous load and a
// synchronous clear, the fitter cannot pack it (warning 176279) and leaves it in the fabric. That
// happened to SDRAM_A[8:1] in the first open-page build, which then did not boot on a board.
// So these registers use no synchronous control signals (their logic is in front of them).
`define SDRAM_PIN_REG (* altera_attribute = "-name ALLOW_SYNCH_CTRL_USAGE OFF" *)

// Tri-state DQ
`SDRAM_PIN_REG reg        dq_oen;          // 0: drive dq_out, 1: Hi-Z
`SDRAM_PIN_REG reg [15:0] dq_out;
assign SDRAM_DQ = dq_oen ? {16{1'bZ}} : dq_out;
wire [15:0] dq_in = SDRAM_DQ;

// Single registered DQ capture.  This is the ONLY register that reads the DQ
// pins, so FAST_INPUT_REGISTER packs it into the IOB input cell -> deterministic,
// placement-independent read timing.
reg  [15:0] dq_r;
always @(posedge clk) dq_r <= dq_in;

// Command/address
`SDRAM_PIN_REG reg [2:0]  cmd;
`SDRAM_PIN_REG reg [12:0] a;
reg [1:0]  dqm_mask;
assign {SDRAM_nRAS, SDRAM_nCAS, SDRAM_nWE} = cmd;
assign SDRAM_A  = a;
// The byte masks: the DQM pins of a conventional board; on a MiSTer module the chips take them
// from A12 / A11 (cmd_write_half), and the core's DQM pins repeat those two bits.
assign SDRAM_DQM = HAS_DQM ? dqm_mask : a[12:11];
assign SDRAM_CKE= 1'b1;

// Per-port ready pulse (1 cycle, request accepted)
reg [2:0] ready_pulse;
assign ready0 = ready_pulse[0];
assign ready1 = ready_pulse[1];
assign ready2 = ready_pulse[2];

// P2i Lab (fastrd): +p2i_fastrd_off (simulation) keeps the former read timing.
// +p2i_fastrd_break=1 (simulation only, a broken version): another row's half is not dropped.
logic       fastrd_off_sim = 1'b0;
logic [3:0] fastrd_break_sim = 4'd0;
// synthesis translate_off
initial begin
    if ($test$plusargs("p2i_fastrd_off")) fastrd_off_sim = 1'b1;
    if (!$value$plusargs("p2i_fastrd_break=%d", fastrd_break_sim)) fastrd_break_sim = 4'd0;
end
// synthesis translate_on
wire fastrd = FAST_READ && !fastrd_off_sim;

// P2i Lab (bankx): +p2i_bankx_off (simulation) keeps the plain split (sdram_hwsim.v reads it too).
// +p2i_bankx_break=1 (simulation only, a broken version): the early READ goes to the plain split's
// chip.
logic       bankx_off_sim = 1'b0;
logic [3:0] bankx_break_sim = 4'd0;
// synthesis translate_off
initial begin
    if ($test$plusargs("p2i_bankx_off")) bankx_off_sim = 1'b1;
    if (!$value$plusargs("p2i_bankx_break=%d", bankx_break_sim)) bankx_break_sim = 4'd0;
end
// synthesis translate_on
wire bankx = BANK_HASH && BANK_INTERLEAVE && !bankx_off_sim;

// Read data path
reg  [31:0] dout_buf0;             // holds last completed word per port
reg  [31:0] dout_buf1;
reg  [31:0] dout_buf2;
reg  [31:0] dout_word;             // most recent completed word (active port)
reg         data_resp_pulse;       // 1-cycle pulse when a 32-bit word completes
reg  [1:0]  req_id_buf;
reg  [1:0]  resp_id;               // the port of that word (the next request may be taken
                                   // on the edge the last word is: req_id_buf is then its)

// (fastrd) the dword completed in this cycle: its high half is in dq_r, its low half in rd_lo16,
// and req_id_buf is still its port (a request taken beside the last word changes it on this edge).
// The data is the requester's in that cycle only.
wire        word_now;
assign resp_valid0 = fastrd ? (word_now && req_id_buf == 2'd0) :
                     (resp_id == 2'd0) ? data_resp_pulse : 1'b0;
assign resp_valid1 = fastrd ? (word_now && req_id_buf == 2'd1) :
                     (resp_id == 2'd1) ? data_resp_pulse : 1'b0;
assign resp_valid2 = fastrd ? (word_now && req_id_buf == 2'd2) :
                     (resp_id == 2'd2) ? data_resp_pulse : 1'b0;

assign dout0  = fastrd ? word_now_data : resp_valid0 ? dout_word : dout_buf0;
assign dout1  = fastrd ? word_now_data : resp_valid1 ? dout_word : dout_buf1;
assign dout2  = fastrd ? word_now_data : resp_valid2 ? dout_word : dout_buf2;

// Burst-done pulse (on final word of a read burst)
reg burst_done_pulse;
assign burst_done0 = (resp_id == 2'd0) ? burst_done_pulse : 1'b0;
assign burst_done1 = (resp_id == 2'd1) ? burst_done_pulse : 1'b0;
assign burst_done2 = (resp_id == 2'd2) ? burst_done_pulse : 1'b0;

// FSM
reg [3:0] state;
localparam INIT     = 4'd0;
localparam CONFIG   = 4'd1;
localparam IDLE     = 4'd2;
localparam OPEN     = 4'd3;   // precharge / activate the request's row, then its first command
localparam READ     = 4'd4;
localparam WRITE    = 4'd6;
localparam REFRESH  = 4'd7;

// RAS# CAS# WE#
localparam CMD_SetModeReg  = 3'b000;
localparam CMD_AutoRefresh = 3'b001;
localparam CMD_PreCharge   = 3'b010;
localparam CMD_BankActivate= 3'b011;
localparam CMD_Write       = 3'b100;
localparam CMD_Read        = 3'b101;
localparam CMD_NOP         = 3'b111;

// Mode register: burst length = 1, sequential
localparam [2:0] BURST_LEN   = 3'b000;   // 1
localparam       BURST_MODE  = 1'b0;     // sequential
localparam [10:0] MODE_REG   = {4'b0000, CAS[2:0], BURST_MODE, BURST_LEN};

// Refresh period (~7.8us per row over 64ms total)
localparam REFRESH_CYCLES = (FREQ/1000) * 64 / 8192;
localparam integer REFRESH_CNT_W = (REFRESH_CYCLES < 2) ? 1 : $clog2(REFRESH_CYCLES + 1);

reg cfg_now;

reg [4:0]  cycle;             // small scheduler counter (saturates)
reg [26:0] addr_buf;
reg [31:0] din_buf;
reg [3:0]  be_buf;
reg        req_large_buf;
reg        req_chip_buf;
reg        req_wr_buf;
reg        init_chip;
reg [2:0]  bi_buf;            // the request's {chip, bank}
reg [12:0] row_buf;
reg [8:0]  col_buf;           // dword column

reg [REFRESH_CNT_W-1:0] refresh_cnt;
reg        need_refresh;

// Open rows: bank {chip, bank} -> its row, and the counters that keep the SDRAM rules
reg [7:0]  bk_open;
reg [12:0] bk_row [0:7];
reg [3:0]  cnt_pre [0:7];     // cycles until the bank may be precharged (tRAS, tWR)
reg [3:0]  cnt_act [0:7];     // cycles until the bank may be activated (tRP, tRC, tRFC)
reg [3:0]  cnt_rcd [0:7];     // cycles until a READ / WRITE of its open row (tRCD)
reg [3:0]  cnt_rrd [0:1];     // per chip: cycles until another ACT (tRRD)
// each counter's "is 0", registered with it, and the request's bank state, registered when the
// request is taken and kept by OPEN's own PRECHARGE / ACT: OPEN decides from flops through one
// bank select (timing: no row compare, no counter compare there)
// (power-up values as after a reset: the counters start at 0; a simulation may check before one)
reg [7:0]  z_pre = 8'hFF, z_act = 8'hFF, z_rcd = 8'hFF;
reg [1:0]  z_rrd = 2'b11;
reg        cur_open = 1'b0;   // the request's bank has a row open
reg        cur_hit = 1'b0;    // ... and it is the request's row
reg [2:0]  ref_step;
// edges since the last acceptance, saturating at 2: a request is taken only at 2 (three edges
// after an acceptance at the earliest; a requester may show the accepted one until then)
reg [1:0]  acc_gap = 2'd2;
reg [3:0]  ref_wait;

// READ pipeline counters (16-bit halfwords)
reg [4:0]  rd_total_halfs;    // = 2 * effective dword count (<= 30)
reg [4:0]  rd_issued;         // # of CAS commands already issued
reg [4:0]  rd_received;       // # of 16-bit words captured from dq
reg [8:0]  rd_col_base;       // starting dword column (0..511)
reg        rd_wrap;           // 4-dword line: the column wraps within the line
reg [15:0] rd_lo16;           // latch low-half before composing 32-bit
reg [RD_LAT-1:0] rd_pipe;     // a READ issued RD_LAT cycles ago returns its half now
reg        rd_early = 1'b0;   // (fastrd) the first READ went with the acceptance, the cycle before
// synthesis translate_off
reg        p2i_sf_v = 1'b0;   // (sdfree, bisel) an early READ was sent by accept_req
// synthesis translate_on
assign word_now      = rd_pipe[RD_LAT-1] && rd_received[0];
wire [31:0] word_now_data = {dq_r, rd_lo16};
reg [1:0]  wr_halfs;          // bit0=write low 16-bit half, bit1=write high 16-bit half

// The address split. The bank sits above the columns (BANK_INTERLEAVE) or at the top (the
// original layout); a 128MB module selects its chip with bit 26. (bankx) with the XORs: chip from
// bit 13, whose place in the row bit 26 takes.
function [2:0] f_bi(input [26:0] ad, input [1:0] size);
    if (bankx && size[1])
        f_bi = {(size == 2'd3) && (ad[13] ^ ad[16] ^ ad[19] ^ ad[22]),
                ad[12] ^ ad[15] ^ ad[18] ^ ad[21],
                ad[11] ^ ad[14] ^ ad[17] ^ ad[20]};
    else if (BANK_INTERLEAVE)
        f_bi = size[1] ? {(size == 2'd3) && ad[26], ad[12:11]} : {1'b0, ad[11:10]};
    else
        f_bi = size[1] ? {(size == 2'd3) && ad[26], ad[25:24]} : {1'b0, ad[24:23]};
endfunction
function [12:0] f_row(input [26:0] ad, input [1:0] size);
    if (bankx && size[1])
        f_row = {ad[25:14], (size == 2'd3) ? ad[26] : ad[13]};
    else if (BANK_INTERLEAVE)
        f_row = size[1] ? ad[25:13] : ad[24:12];
    else
        f_row = size[1] ? ad[23:11] : ad[22:10];
endfunction
function [8:0] f_col(input [26:0] ad, input [1:0] size);
    f_col = size[1] ? ad[10:2] : {1'b0, ad[9:2]};
endfunction
function f_chip(input [26:0] ad, input [1:0] size);       // f_bi's chip bit
    f_chip = (size == 2'd3) && (bankx ? ad[13] ^ ad[16] ^ ad[19] ^ ad[22] : ad[26]);
endfunction
function [3:0] max4(input [3:0] x, input [3:0] y);
    max4 = (x > y) ? x : y;
endfunction

// (bisel) each port's bank, whether it has a row open, and the early READ
// +p2i_bisel_break=1..4 (simulation only, broken versions): source N-1's bank counts as the opposite;
// =5: the early READ also in a cycle that takes no request
logic [2:0] bisel_break_sim = 3'd0;
// synthesis translate_off
initial if (!$value$plusargs("p2i_bisel_break=%d", bisel_break_sim)) bisel_break_sim = 3'd0;
// synthesis translate_on
wire [2:0]  bi_p0 = f_bi(addr0, sdram_size);
wire [2:0]  bi_p1 = f_bi(addr1, sdram_size);
wire [2:0]  bi_p2 = f_bi(addr2, sdram_size);
(* keep *) wire [3:0]  src_open0;
(* keep *) wire [11:0] src_bi0;
genvar gsb;
generate for (gsb = 0; gsb < 4; gsb = gsb + 1) begin : g_src_bank
    wire [26:0] ad = {src_a0[17*gsb +: 17], 10'd0};
    assign src_bi0[3*gsb +: 3] = f_bi(ad, sdram_size);
    assign src_open0[gsb]      = bk_open[src_bi0[3*gsb +: 3]] ^ (bisel_break_sim == 3'(gsb + 1));
end endgenerate
wire        op_p0 = SRC_BANK ? |(src_v0 & src_open0) : bk_open[bi_p0];      // when valid0
wire [2:0]  ba_p0 = SRC_BANK ? (src_bi0[2:0] & {3{src_s0[0]}}) | (src_bi0[5:3]  & {3{src_s0[1]}}) |
                               (src_bi0[8:6] & {3{src_s0[2]}}) | (src_bi0[11:9] & {3{src_s0[3]}}) : bi_p0;
wire        op_p1 = bk_open[bi_p1];
wire        op_p2 = bk_open[bi_p2];
// a request may be taken in this cycle: in IDLE or beside a read's last word (as the two calls of accept_req)
(* keep *) wire take_now = ~nce && !(need_refresh && refresh_allowed) && ((acc_gap == 2'd2) || (bisel_break_sim == 3'd5)) &&
                           ((state == IDLE) || (rd_pipe[RD_LAT-1] && rd_received[0] && (rd_received + 5'd1 == rd_total_halfs)));
// port 0's own term: one of its sources asks, and its bank has a row open
(* keep *) wire src_hit0 = SRC_BANK ? |(src_v0 & src_open0) : (valid0 && bk_open[bi_p0]);
(* keep *) wire early_rd = fastrd && take_now &&
                           (valid1 ? !wr1 && op_p1 : (src_hit0 && !wr0) || (valid2 && !valid0 && !wr2 && op_p2));
// synthesis translate_off
reg         p2i_er = 1'b0;
longint     p2i_bs_n [0:3] = '{4{0}};
final $display("[sdram] bisel coverage: early READs of the sources %0d %0d %0d %0d", p2i_bs_n[0], p2i_bs_n[1], p2i_bs_n[2], p2i_bs_n[3]);
always @(posedge clk) begin
    p2i_er <= resetn && early_rd;
    if (resetn) begin
        if (SRC_BANK && ((|src_v0) !== valid0))
            $fatal(1, "P2I BISEL MISMATCH: port 0 asks %b, its sources %b", valid0, src_v0);
        if (valid0 && ((op_p0 !== bk_open[bi_p0]) || (ba_p0 !== bi_p0)))
            $fatal(1, "P2I BISEL MISMATCH: sources %b (%b) open %b, bank %0d open %b, from the address %07x bank %0d open %b",
                   src_v0, src_s0, src_open0, ba_p0, op_p0, addr0, bi_p0, bk_open[bi_p0]);
        if (p2i_er !== p2i_sf_v)
            $fatal(1, "P2I BISEL MISMATCH: early READ %b, the request taken says %b", p2i_er, p2i_sf_v);
        if (early_rd && !valid1) for (int k = 0; k < 4; k++) if (src_v0[k]) p2i_bs_n[k] <= p2i_bs_n[k] + 1;
    end
end
// synthesis translate_on

// simple refresh request
always @(posedge clk) begin
    if (!resetn) begin
        need_refresh<= 1'b0;
    end else begin
        if (refresh_cnt == 0)
            need_refresh <= 1'b0;
        else if (refresh_cnt == REFRESH_CYCLES)
            need_refresh <= 1'b1;
    end
end

// Main FSM
reg        iss_act, iss_pre, iss_pre_all, iss_wr, iss_rd, iss_ref;   // this cycle's command
reg        rd_drop;           // (fastrd) the early READ was of another row: its half is dropped
reg [2:0]  iss_bi;
reg        iss_chip;
reg [2:0]  cmd_v;             // (bisel) this cycle's command, without the early READ

task automatic cmd_read_half(input [9:0] col16);
    begin
        cmd_v     = CMD_Read;
        SDRAM_nCS <= req_chip_buf;
        SDRAM_BA  <= bi_buf[1:0];
        a         <= req_large_buf ? {3'b000, col16} : {4'b0000, col16[8:0]};
        iss_rd = 1'b1;
    end
endtask

task automatic cmd_write_half(input hi);
    reg [1:0] mask;            // {DQMH, DQML}: 1 = the byte is left as it is
    begin
        mask      = hi ? ~be_buf[3:2] : ~be_buf[1:0];
        cmd_v     = CMD_Write;
        SDRAM_nCS <= req_chip_buf;
        SDRAM_BA  <= bi_buf[1:0];
        a         <= req_large_buf ? {mask, 1'b0, col_buf, hi} : {mask, 2'b00, col_buf[7:0], hi};
        dqm_mask  <= mask;
        dq_out    <= hi ? din_buf[31:16] : din_buf[15:0];
        dq_oen    <= 1'b0;
        iss_wr = 1'b1;
        iss_bi = bi_buf;
    end
endtask

// P2i Lab (xord, the Fast core only, 2026-12-23): the dwords of a cache line in a 486's order: the n-th one is first XOR n (1 0 3 2), no
// longer round the line (1 2 3 0). z486's l1_cache.sv counts the same way: the two change together. +p2i_xord_off (simulation, for both).
`ifdef P2I_CORE_FAST
localparam XORD = 1'b1;
`else
localparam XORD = 1'b0;
`endif
reg xord_off_sim = 1'b0;
// synthesis translate_off
initial if ($test$plusargs("p2i_xord_off")) xord_off_sim = 1'b1;
// synthesis translate_on
wire [1:0] rd_line_dw = (XORD && !xord_off_sim) ? (rd_col_base[1:0] ^ rd_issued[2:1]) : (rd_col_base[1:0] + rd_issued[2:1]);

// the next READ of a burst (rd_issued)
task automatic cmd_read_next;
    begin
        cmd_read_half(rd_wrap
                      ? { rd_col_base[8:2], rd_line_dw, rd_issued[0] }
                      : { (rd_col_base + (rd_issued[4:1])), rd_issued[0] });
        rd_issued <= rd_issued + 5'd1;
    end
endtask

// a write's first command: the low half, or the high half alone
task automatic write_first;
    begin
        cmd_write_half(!wr_halfs[0]);
        if (wr_halfs == 2'b11) begin
            state   <= WRITE;
        end else begin
            busy_buf <= 1'b0;
            state    <= IDLE;
        end
    end
endtask

// Latch a request and pulse its ready: from IDLE (three edges after an acceptance at the
// earliest: OPEN and a WRITE come between), or beside a read's last word (six edges at least).
task automatic accept_req(input [1:0] id, input [26:0] ad, input [31:0] dn, input [3:0] bm,
                          input w, input [3:0] bc, input wp,
                          input op, input [2:0] bn);           // (bisel) its bank has a row open; the bank
    begin
        addr_buf       <= ad;
        din_buf        <= dn;
        be_buf         <= bm;
        req_id_buf     <= id;
        req_large_buf  <= sdram_size[1];
        req_chip_buf   <= bn[2];
        req_wr_buf     <= w;
        bi_buf         <= bn;
        row_buf        <= f_row(ad, sdram_size);
        col_buf        <= f_col(ad, sdram_size);
        ready_pulse[id] <= 1'b1;
        acc_gap        <= 2'd0;
        // no command of this cycle changes a bank's row (IDLE, a WRITE, a read's last word)
        cur_open       <= op;
        cur_hit        <= op && (bk_row[bn] == f_row(ad, sdram_size));
        busy_buf       <= 1'b1;
        state          <= OPEN;

        if (w) begin
            wr_halfs        <= {|bm[3:2], |bm[1:0]};   // the halves with a byte to write
        end else begin
            reg [3:0] eff_burst;
            reg [8:0] col;
            col = f_col(ad, sdram_size);
            rd_col_base     <= col;
            rd_wrap         <= wp && (bc == 4'd4);
            eff_burst       = (bc == 0) ? 4'd1 : bc;
            rd_total_halfs  <= {eff_burst,1'b0};     // *2
            rd_issued       <= 5'd0;
            rd_received     <= 5'd0;
            // (fastrd) the low half of the first dword, from the row its bank has open: outside
            // OPEN an open bank is past its tRCD (OPEN leaves with a command to it). OPEN drops
            // the half if it is another row.
            // (sdfree) its address is on the pins already (pins_ahead); (bisel) its command is early_rd's.
            if (fastrd && op) begin
                // synthesis translate_off
                p2i_sf_v   <= 1'b1;
                p2i_sf_pin <= {(bankx_break_sim == 4'd1) ? (sdram_size == 2'd3) && ad[26] : f_chip(ad, sdram_size), p2i_bi_of(ad),
                               sdram_size[1] ? {3'b000, col, 1'b0} : {4'b0000, col[7:0], 1'b0}};
                // synthesis translate_on
                iss_rd = 1'b1;
                rd_issued <= 5'd1;
                rd_early  <= 1'b1;
            end
        end
    end
endtask

// P2i Lab (sdfree, timing only, 2026-12-17): a request is taken in IDLE or beside a read's last word. In
// those clocks (IDLE, and READ once every half is asked for) its early READ's column stands on the pins
// whether it is taken or not and whether its bank is open or not: without a command the pins mean
// nothing. A12 / A11, a MiSTer module's byte masks, stay 0 there as behind any READ. The pins then
// do not wait for the bank that is found open nor for the request's own decode.
// +p2i_sdfree_break (simulation only, a broken version): port 0's address whichever port is served.
logic       sdfree_break_sim = 1'b0;
// synthesis translate_off
initial if ($test$plusargs("p2i_sdfree_break")) sdfree_break_sim = 1'b1;
function [1:0] p2i_bi_of(input [26:0] ad);       // the bank's two bits, from the address
    reg [2:0] b;
    begin b = f_bi(ad, sdram_size); p2i_bi_of = b[1:0]; end
endfunction
reg  [15:0] p2i_sf_pin;
longint     p2i_sf_n = 0;
final $display("[sdram] sdfree coverage: early READs %0d", p2i_sf_n);
always @(posedge clk) if (resetn && p2i_sf_v) begin
    p2i_sf_n <= p2i_sf_n + 1;
    if ((cmd !== CMD_Read) || ({SDRAM_nCS, SDRAM_BA, a} !== p2i_sf_pin))
        $fatal(1, "P2I SDFREE MISMATCH: command %b, pins %h, the early READ's %h", cmd, {SDRAM_nCS, SDRAM_BA, a}, p2i_sf_pin);
end
// synthesis translate_on
task automatic pins_ahead(input [26:0] ad, input [2:0] bn);
    reg [8:0] col;
    begin
        col       = f_col(ad, sdram_size);
        SDRAM_nCS <= (bankx_break_sim == 4'd1) ? (sdram_size == 2'd3) && ad[26] : bn[2];
        SDRAM_BA  <= bn[1:0];
        a         <= sdram_size[1] ? {3'b000, col, 1'b0} : {4'b0000, col[7:0], 1'b0};
    end
endtask

always @(posedge clk) begin
    automatic reg new_req;
    reg [1:0] req_id;
    reg [26:0] req_addr;
    reg [31:0] req_din;
    reg [3:0] req_be;
    reg req_wr;
    reg [3:0] req_burst;
    reg req_wrap;
    reg req_open;                 // (bisel)
    reg [2:0] req_bank;
    automatic reg row_hit;
    automatic reg all_pre_ok;
    automatic reg all_act_ok;

    // defaults each cycle
    cmd_v             = CMD_NOP;
    dqm_mask          <= 2'b00;
    dq_oen            <= 1'b1;
    data_resp_pulse  <= 1'b0;
    burst_done_pulse  <= 1'b0;
    ready_pulse    <= 3'b000;
    acc_gap        <= (acc_gap == 2'd2) ? 2'd2 : acc_gap + 2'd1;
    iss_act = 1'b0; iss_pre = 1'b0; iss_pre_all = 1'b0; iss_wr = 1'b0; iss_rd = 1'b0; iss_ref = 1'b0;
    iss_bi = 3'd0; iss_chip = 1'b0;
    rd_early <= 1'b0;
    rd_drop = 1'b0;
    // synthesis translate_off
    p2i_sf_v <= 1'b0;
    // synthesis translate_on

    // saturating cycle counter
    cycle <= (cycle == 5'd31) ? cycle : (cycle + 5'd1);
    refresh_cnt <= refresh_cnt + 1'b1;

    // Audio DMA has a sample deadline; a sustained CPU stream must not starve
    // it. Arbitrate only in IDLE so an accepted CPU burst still completes.
    new_req = valid0 | valid1 | valid2;
    // P2i Lab (reqid, timing, 2026-12-16): port 0 also when no port asks (nothing is taken then), so
    // that with port 2 unused the address does not wait for valid0, which the CPU side decodes from
    // that same address: the decode stood in front of the bank select of the early READ (accept_req).
    req_id  = valid1 ? 2'd1 :
              (valid0 || !valid2) ? 2'd0 : 2'd2;
    case (req_id)
    2'd0: begin
        req_addr = addr0;
        req_din = din0;
        req_be = be0;
        req_wr = wr0;
        req_burst = burst_cnt0;
        req_wrap = burst_wrap0;
        req_open = op_p0;
        req_bank = ba_p0;
    end
    2'd1: begin
        req_addr = addr1;
        req_din = din1;
        req_be = be1;
        req_wr = wr1;
        req_burst = burst_cnt1;
        req_wrap = burst_wrap1;
        req_open = op_p1;
        req_bank = bi_p1;
    end
    default: begin
        req_addr = addr2;
        req_din = din2;
        req_be = be2;
        req_wr = wr2;
        req_burst = burst_cnt2;
        req_wrap = burst_wrap2;
        req_open = op_p2;
        req_bank = bi_p2;
    end
    endcase;

    row_hit = cur_hit;
    all_pre_ok = &(~bk_open | z_pre);
    all_act_ok = &z_act;

    // a READ issued RD_LAT cycles ago: its half is in dq_r now
    if (rd_pipe[RD_LAT-1]) begin
        automatic reg rd_last;
        rd_last = 1'b0;
        if (!rd_received[0]) begin
            rd_lo16 <= dq_r;                  // low half
        end else begin
            dout_word <= {dq_r, rd_lo16};     // high half completes a 32-bit word
            data_resp_pulse <= 1'b1;
            resp_id <= req_id_buf;
            case (req_id_buf)
            2'd0: dout_buf0 <= {dq_r, rd_lo16};
            2'd1: dout_buf1 <= {dq_r, rd_lo16};
            default: dout_buf2 <= {dq_r, rd_lo16};
            endcase
            if (rd_received + 5'd1 == rd_total_halfs) begin
                burst_done_pulse <= 1'b1;
                rd_last = 1'b1;
            end
        end
        rd_received <= rd_received + 5'd1;
        if (rd_last) begin
            busy_buf <= 1'b0;
            state    <= IDLE;
            // the next request is taken beside the last word (its commands come after: the
            // bus is free by then); a refresh waits in IDLE
            if (~nce && !(need_refresh && refresh_allowed) && new_req && acc_gap == 2'd2)
                accept_req(req_id, req_addr, req_din, req_be, req_wr, req_burst, req_wrap, req_open, req_bank);
        end
    end

    case (state)
    // Power-on wait → CONFIG sequence
    INIT: begin
        if (cfg_now) begin
            state  <= CONFIG;
            cycle  <= 5'd0;
        end
        busy_buf <= 1'b1;
    end

    CONFIG: begin
        SDRAM_nCS <= init_chip;
        // t=0: PRECHG ALL
        if (cycle == 5'd0) begin
            cmd_v = CMD_PreCharge;
            a[10] <= 1'b1;                // precharge all
        end
        // t=T_RP: AutoRefresh #1
        if (cycle == T_RP) begin
            cmd_v = CMD_AutoRefresh;
        end
        // t=T_RP+T_RC: AutoRefresh #2
        if (cycle == (T_RP+T_RC)) begin
            cmd_v = CMD_AutoRefresh;
        end
        // t=T_RP+2*T_RC: Set Mode Register
        if (cycle == (T_RP+T_RC+T_RC)) begin
            cmd_v   = CMD_SetModeReg;
            a[10:0] <= MODE_REG;
        end
        // t=...+T_MRD: done
        if (cycle == (T_RP+T_RC+T_RC+T_MRD)) begin
            if ((sdram_size == 2'd3) && !init_chip) begin
                init_chip <= 1'b1;
                cycle <= 5'd0;
            end else begin
                init_chip <= 1'b0;
                SDRAM_nCS <= 1'b0;
                state <= IDLE;
                busy_buf <= 1'b0;
                refresh_cnt <= 0;
            end
        end
    end

    IDLE: if (~nce) begin     // change state on when nce == 0
        busy_buf <= 1'b0;
        if (fastrd)
            pins_ahead(sdfree_break_sim ? addr0 : req_addr, sdfree_break_sim ? ba_p0 : req_bank);
        if (need_refresh && refresh_allowed) begin
            // Refresh takes priority over new requests to prevent starvation
            refresh_cnt <= 0;
            busy_buf    <= 1'b1;
            ref_step    <= 3'd0;
            state       <= REFRESH;
        end else if (new_req && acc_gap == 2'd2) begin
            accept_req(req_id, req_addr, req_din, req_be, req_wr, req_burst, req_wrap, req_open, req_bank);
        end
    end

    // The request's row: precharge another open row, activate, then its first command
    OPEN: begin
        if (rd_early && !row_hit && fastrd_break_sim != 4'd1) begin
            rd_drop = 1'b1;
            rd_issued <= 5'd0;
        end
        if (row_hit) begin
            if (z_rcd[bi_buf]) begin
                if (!req_wr_buf) begin
                    cmd_read_next();
                    state <= READ;
                end else begin
                    write_first();
                end
            end
        end else if (cur_open) begin
            if (z_pre[bi_buf]) begin
                cmd_v     = CMD_PreCharge;
                SDRAM_nCS <= req_chip_buf;
                SDRAM_BA  <= bi_buf[1:0];
                a[10]     <= 1'b0;                 // this bank
                iss_pre = 1'b1;
                iss_bi = bi_buf;
                cur_open <= 1'b0;
            end
        end else if (z_act[bi_buf] && z_rrd[bi_buf[2]]) begin
            cmd_v     = CMD_BankActivate;
            SDRAM_nCS <= req_chip_buf;
            SDRAM_BA  <= bi_buf[1:0];
            a         <= row_buf;
            iss_act = 1'b1;
            iss_bi = bi_buf;
            cur_open <= 1'b1;
            cur_hit  <= 1'b1;
        end
    end

    // Issue length-1 READ commands every cycle; the halves come back RD_LAT cycles after each.
    READ: begin
        if (rd_issued < rd_total_halfs)
            cmd_read_next();
        else if (fastrd)
            pins_ahead(sdfree_break_sim ? addr0 : req_addr, sdfree_break_sim ? ba_p0 : req_bank);
    end

    // The high half of a write that changes both halves (OPEN issued the low one, write_first).
    WRITE: begin
        cmd_write_half(1'b1);
        busy_buf <= 1'b0;
        state    <= IDLE;
        // No request is taken here: this is the second edge after this write's acceptance,
        // when a requester may still show the accepted request (system.sv's boot copier
        // holds it one more cycle after it saw ready). IDLE, next, is the third.
    end

    // Refresh: every open row precharged (tRAS / tWR kept), then AUTO REFRESH on each chip.
    REFRESH: begin
        case (ref_step)
        3'd0: if (bk_open == 8'd0) begin
                  ref_step <= 3'd2;
              end else if (all_pre_ok) begin
                  cmd_v     = CMD_PreCharge;
                  SDRAM_nCS <= 1'b0;
                  a[10]     <= 1'b1;               // all banks of chip 0
                  iss_pre = 1'b1; iss_pre_all = 1'b1; iss_chip = 1'b0;
                  ref_step  <= 3'd1;
              end
        3'd1: begin
                  if (sdram_size == 2'd3) begin
                      cmd_v     = CMD_PreCharge;
                      SDRAM_nCS <= 1'b1;
                      a[10]     <= 1'b1;           // all banks of chip 1
                      iss_pre = 1'b1; iss_pre_all = 1'b1; iss_chip = 1'b1;
                  end
                  ref_step <= 3'd2;
              end
        3'd2: if (all_act_ok) begin
                  cmd_v     = CMD_AutoRefresh;
                  SDRAM_nCS <= 1'b0;
                  iss_ref = 1'b1;
                  ref_step  <= 3'd3;
              end
        3'd3: begin
                  if (sdram_size == 2'd3) begin
                      cmd_v     = CMD_AutoRefresh;
                      SDRAM_nCS <= 1'b1;
                      iss_ref = 1'b1;
                  end
                  ref_wait <= T_RC;
                  ref_step <= 3'd4;
              end
        default: begin
                  if (ref_wait <= 4'd2) begin
                      SDRAM_nCS <= 1'b0;
                      state    <= IDLE;
                      busy_buf <= 1'b0;
                  end
                  ref_wait <= ref_wait - 4'd1;
              end
        endcase
    end

    default: state <= IDLE;
    endcase

    // (bisel) the early READ goes out in a cycle without another command: a READ (101) is a NOP
    // (111) with CAS# low
    cmd <= {cmd_v[2], cmd_v[1] && !early_rd, cmd_v[0]};

    // the read pipeline and the bank counters, after this cycle's command
    rd_pipe <= {rd_drop ? {(RD_LAT-1){1'b0}} : rd_pipe[RD_LAT-2:0], iss_rd};
    for (int i = 0; i < 8; i++) begin
        automatic reg [3:0] c_pre, c_act, c_rcd;
        c_pre = (cnt_pre[i] == 4'd0) ? 4'd0 : cnt_pre[i] - 4'd1;
        c_act = (cnt_act[i] == 4'd0) ? 4'd0 : cnt_act[i] - 4'd1;
        c_rcd = (cnt_rcd[i] == 4'd0) ? 4'd0 : cnt_rcd[i] - 4'd1;
        if (iss_act && iss_bi == i) begin
            c_pre = max4(c_pre, T_RAS - 4'd1);
            c_act = max4(c_act, T_RC - 4'd1);
            c_rcd = T_RCD - 4'd1;
        end
        if (iss_wr && iss_bi == i)
            c_pre = max4(c_pre, T_WR - 4'd1);
        if (iss_pre && (iss_pre_all ? (i[2] == iss_chip) : (iss_bi == i)))
            c_act = max4(c_act, T_RP - 4'd1);
        if (iss_ref)
            c_act = max4(c_act, T_RC - 4'd1);       // tRFC: no ACT during the refresh
        cnt_pre[i] <= c_pre;
        cnt_act[i] <= c_act;
        cnt_rcd[i] <= c_rcd;
        z_pre[i] <= (c_pre == 4'd0);
        z_act[i] <= (c_act == 4'd0);
        z_rcd[i] <= (c_rcd == 4'd0);
    end
    for (int c = 0; c < 2; c++) begin
        automatic reg [3:0] c_rrd;
        c_rrd = (cnt_rrd[c] == 4'd0) ? 4'd0 : cnt_rrd[c] - 4'd1;
        if (iss_act && iss_bi[2] == c) c_rrd = T_RRD - 4'd1;
        cnt_rrd[c] <= c_rrd;
        z_rrd[c] <= (c_rrd == 4'd0);
    end
    if (iss_act) begin
        bk_open[iss_bi] <= 1'b1;
        bk_row[iss_bi]  <= row_buf;
    end
    if (iss_pre) begin
        if (iss_pre_all) begin
            if (iss_chip) bk_open[7:4] <= 4'd0;
            else          bk_open[3:0] <= 4'd0;
        end else begin
            bk_open[iss_bi] <= 1'b0;
        end
    end

    // Reset
    if (!resetn) begin
        state      <= INIT;
        busy_buf   <= 1'b1;
        dq_oen     <= 1'b1;
        dqm_mask   <= 2'b00;
        SDRAM_BA   <= 2'b00;
        SDRAM_nCS  <= 1'b0;
        a          <= 13'd0;
        cmd        <= CMD_NOP;

        cycle      <= 5'd0;
        refresh_cnt<= {REFRESH_CNT_W{1'b0}};
        wr_halfs <= 2'b11;
        req_large_buf <= 1'b0;
        req_chip_buf <= 1'b0;
        req_wr_buf <= 1'b0;
        init_chip <= 1'b0;
        bk_open <= 8'd0;
        rd_pipe <= {RD_LAT{1'b0}};
        ref_step <= 3'd0;
        ref_wait <= 4'd0;
        for (int i = 0; i < 8; i++) begin
            cnt_pre[i] <= 4'd0;
            cnt_act[i] <= 4'd0;
            cnt_rcd[i] <= 4'd0;
            bk_row[i]  <= 13'd0;
        end
        cnt_rrd[0] <= 4'd0;
        cnt_rrd[1] <= 4'd0;
        z_pre <= 8'hFF;
        z_act <= 8'hFF;
        z_rcd <= 8'hFF;
        z_rrd <= 2'b11;
        cur_open <= 1'b0;
        cur_hit <= 1'b0;

        ready_pulse <= 3'b000;
        acc_gap <= 2'd2;

        dout_buf0 <= 32'd0;
        dout_buf1 <= 32'd0;
        dout_buf2 <= 32'd0;

        rd_total_halfs <= 5'd0;
        rd_issued      <= 5'd0;
        rd_received    <= 5'd0;

        data_resp_pulse <= 1'b0;
        burst_done_pulse <= 1'b0;
        resp_id <= 2'd0;
    end
end

// synthesis translate_off
// The registered decision inputs equal what they replace ("SDRAM FLAGS MISMATCH"); (fastrd) an
// early READ finds its bank past its tRCD, and nothing else in the read pipeline when it is dropped
always @(posedge clk)
    if (resetn) begin
        if (state != OPEN && (bk_open & ~z_rcd) != 8'd0)
            $fatal(1, "SDRAM FLAGS MISMATCH: outside OPEN, banks %b open, past tRCD %b", bk_open, z_rcd);
        if (state == OPEN && rd_early && rd_pipe != {{(RD_LAT-1){1'b0}}, 1'b1})
            $fatal(1, "SDRAM FLAGS MISMATCH: read pipeline %b behind an early READ", rd_pipe);
        if (state == OPEN && req_chip_buf !== bi_buf[2] && (sdram_size != 2'd3 || req_large_buf))
            $fatal(1, "SDRAM FLAGS MISMATCH: chip %0d for bank %0d", req_chip_buf, bi_buf);
        for (int i = 0; i < 8; i++)
            if (z_pre[i] !== (cnt_pre[i] == 4'd0) || z_act[i] !== (cnt_act[i] == 4'd0) ||
                z_rcd[i] !== (cnt_rcd[i] == 4'd0))
                $fatal(1, "SDRAM FLAGS MISMATCH: bank %0d counter flags", i);
        for (int c = 0; c < 2; c++)
            if (z_rrd[c] !== (cnt_rrd[c] == 4'd0))
                $fatal(1, "SDRAM FLAGS MISMATCH: chip %0d tRRD flag", c);
        if (state == OPEN && (cur_open !== bk_open[bi_buf] ||
                              cur_hit !== (bk_open[bi_buf] && (bk_row[bi_buf] == row_buf))))
            $fatal(1, "SDRAM FLAGS MISMATCH: open %0d hit %0d for bank %0d", cur_open, cur_hit, bi_buf);
    end
// synthesis translate_on

// Generate cfg_now pulse after initialization delay (normally 200us)
reg  [23:0]   rst_cnt;        // enough for 200us at ~65MHz
reg           rst_done, rst_done_p1;

always @(posedge clk) begin
    rst_done_p1 <= rst_done;
    cfg_now     <= rst_done & ~rst_done_p1;     // rising edge

    if (rst_cnt != (FREQ/1000)*200/1000) begin  // count to 200us
        rst_cnt  <= rst_cnt + 24'd1;
        rst_done <= 1'b0;
    end else begin
        rst_done <= 1'b1;
    end

    if (!resetn) begin
        rst_cnt  <= 24'd0;
        rst_done <= 1'b0;
    end
end

endmodule
