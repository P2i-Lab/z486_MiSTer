// sdram_hwsim.v - P2i Lab: the Verilator harness's guest memory with the REAL controller.
//
// Built instead of sdram_sim.v (verilator/Makefile, SDRAM_MODEL=hw): module sdram here wraps the
// hardware controller src/memory/sdram.v (compiled with SDRAM_HWSIM defined, under the name
// sdram_ctrl) and the module's SDRAM chips, so that the whole-system simulation runs with the
// timing of the board (the controller's cycles, its refreshes, its byte masks) rather
// than sdram_sim.v's behavioural timing. The chips hold their data in the flat array mem (16-bit
// words by byte address / 2), the one sdram_sim.v exposes to the harness (RAM images, cosim,
// checkpoints): the chip's (chip, bank, row, column) is turned back into the byte address with
// the controller's address split (SDRAM_INTERLEAVE: the bank above the columns; else the bank
// at the top, the original layout). A 128MB module (sdram_size 3) is two 64MB chips with
// complementary chip selects; the chip clock is the controller's inverted (the board's 180
// degree SDRAM_CLK). The SDRAM rules are checked as in tests/sdram_chip_model.sv (tRCD, tRP,
// tRC, tRAS, tRRD, tWR, tRFC, tMRD, a command to a bank in the wrong state, a DQ conflict):
// a broken rule stops the simulation with "SDRAM RULE BROKEN".
module sdram
#(
    parameter         FREQ = 50_000_000,
    parameter         HAS_DQM = 1'b1,
    parameter         FAST_GRADE = 1'b1,
    parameter bit     SRC_BANK = 1'b0             // P2i Lab (bisel)
)
(
    inout      [15:0] SDRAM_DQ,
    output     [12:0] SDRAM_A,
    output     [1:0]  SDRAM_DQM,
    output     [1:0]  SDRAM_BA,
    output            SDRAM_nWE,
    output            SDRAM_nRAS,
    output            SDRAM_nCAS,
    output            SDRAM_nCS,
    output            SDRAM_CKE,

    input             clk,
    input             resetn,
    input             nce,
    input             refresh_allowed,
    output            busy,
    input       [1:0] sdram_size,

    input             valid0,
    output            ready0,
    input             wr0,
    input      [26:0] addr0,
    input      [31:0] din0,
    output     [31:0] dout0,
    input       [3:0] be0,
    output            resp_valid0,
    input       [3:0] burst_cnt0,
    input             burst_wrap0,
    output            burst_done0,
    input       [3:0] src_v0,
    input       [3:0] src_s0,
    input      [67:0] src_a0,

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

reg [15:0] mem [0:64*1024*1024-1] /* verilator public_flat_rw */ ;  // 128MB maximum

wire [15:0] dq;
wire [12:0] a;
wire  [1:0] ba;
wire  [1:0] dqm;
wire        nwe, nras, ncas, ncs, cke;
assign SDRAM_A = a;
assign SDRAM_DQM = dqm;
assign SDRAM_BA = ba;
assign SDRAM_nWE = nwe;
assign SDRAM_nRAS = nras;
assign SDRAM_nCAS = ncas;
assign SDRAM_nCS = ncs;
assign SDRAM_CKE = cke;

sdram_ctrl #(.FREQ(FREQ), .HAS_DQM(HAS_DQM), .FAST_GRADE(FAST_GRADE), .SRC_BANK(SRC_BANK)) ctrl (
    .SDRAM_DQ(dq), .SDRAM_A(a), .SDRAM_DQM(dqm), .SDRAM_BA(ba), .SDRAM_nWE(nwe),
    .SDRAM_nRAS(nras), .SDRAM_nCAS(ncas), .SDRAM_nCS(ncs), .SDRAM_CKE(cke),
    .clk(clk), .resetn(resetn), .nce(nce), .refresh_allowed(refresh_allowed), .busy(busy),
    .sdram_size(sdram_size),
    .valid0(valid0), .ready0(ready0), .wr0(wr0), .addr0(addr0), .din0(din0), .dout0(dout0),
    .be0(be0), .resp_valid0(resp_valid0), .burst_cnt0(burst_cnt0), .burst_wrap0(burst_wrap0),
    .burst_done0(burst_done0), .src_v0(src_v0), .src_s0(src_s0), .src_a0(src_a0),
    .valid1(valid1), .ready1(ready1), .wr1(wr1), .addr1(addr1), .din1(din1), .dout1(dout1),
    .be1(be1), .resp_valid1(resp_valid1), .burst_cnt1(burst_cnt1), .burst_wrap1(burst_wrap1),
    .burst_done1(burst_done1),
    .valid2(valid2), .ready2(ready2), .wr2(wr2), .addr2(addr2), .din2(din2), .dout2(dout2),
    .be2(be2), .resp_valid2(resp_valid2), .burst_cnt2(burst_cnt2), .burst_wrap2(burst_wrap2),
    .burst_done2(burst_done2)
);

// ---------------------------------------------------------------------------------------------
// the chips (the cycle counts of an -6 / -7 part at the controller's clock)
function integer ns_cyc(input integer ns);
    integer prod;
    begin
        prod = ns * ((FREQ + 999) / 1000);
        ns_cyc = (prod + 1_000_000 - 1) / 1_000_000;
        if (ns_cyc < 1) ns_cyc = 1;
    end
endfunction
localparam integer CL    = (FREQ <= 100_000_000) ? 2 : 3;
localparam integer T_RCD = (FREQ <= 75_000_000) ? 1 : ns_cyc(18);
localparam integer T_RP  = (FREQ <= 75_000_000) ? 1 : ns_cyc(18);
localparam integer T_RC  = (FREQ <= 75_000_000) ? 4 : ns_cyc(60);
localparam integer T_RAS = (FREQ <= 75_000_000) ? 3 : ns_cyc(42);
localparam integer T_RRD = (FREQ <= 75_000_000) ? 1 : ns_cyc(12);
localparam integer T_WR  = (FREQ <= 75_000_000) ? 1 : ns_cyc(12);
localparam integer T_RFC = T_RC;
localparam integer T_MRD = 2;

localparam [2:0] CMD_MRS = 3'b000, CMD_REF = 3'b001, CMD_PRE = 3'b010, CMD_ACT = 3'b011,
                 CMD_WR  = 3'b100, CMD_RD  = 3'b101, CMD_NOP = 3'b111;

// P2i Lab (bankx): the controller's XORed split (64/128MB modules), the Fast core's
`ifdef P2I_CORE_FAST
logic bankx_sim = 1'b1;
`else
logic bankx_sim = 1'b0;
`endif
initial if ($test$plusargs("p2i_bankx_off")) bankx_sim = 1'b0;

// the byte address / 2 of a chip's (bank, row, 16-bit column)
function [25:0] word_index(input chip, input [1:0] b, input [12:0] r, input [9:0] c, input [1:0] size);
    reg [26:0] ad;
`ifdef SDRAM_INTERLEAVE
    word_index = size[1] ? {chip, r, b, c} : {1'b0, r, b, c[8:0]};
    if (bankx_sim && size[1]) begin
        ad = 27'd0;
        ad[25:14] = r[12:1];
        ad[11] = b[0] ^ ad[14] ^ ad[17] ^ ad[20];
        ad[12] = b[1] ^ ad[15] ^ ad[18] ^ ad[21];
        ad[13] = (size == 2'd3) ? chip ^ ad[16] ^ ad[19] ^ ad[22] : r[0];
        ad[26] = (size == 2'd3) && r[0];
        word_index = {ad[26:11], c};
    end
`else
    word_index = size[1] ? {chip, b, r, c} : {1'b0, b, r, c[8:0]};
`endif
endfunction

longint cyc = 0;
bit     active [2][4];
bit     closing [2][4];
logic [12:0] row [2][4];
longint t_act [2][4];
longint t_idle [2][4];
longint t_wr [2][4];
longint ap_start [2][4];
longint t_act_any [2];
longint t_ref_end [2];
longint t_mrs [2];
bit     mode_set [2];
longint n_rule = 0;

logic        rd_v [CL + 1];
logic [15:0] rd_d [CL + 1];
logic        drive_r = 1'b0;
logic [15:0] dout_r = 16'h0000;
assign dq = drive_r ? dout_r : 16'hzzzz;

initial begin
    for (int c = 0; c < 2; c++) begin
        for (int b = 0; b < 4; b++) begin
            active[c][b] = 1'b0; closing[c][b] = 1'b0; row[c][b] = 13'd0;
            t_act[c][b] = -1000; t_idle[c][b] = 0; t_wr[c][b] = -1000; ap_start[c][b] = 0;
        end
        t_act_any[c] = -1000; t_ref_end[c] = 0; t_mrs[c] = -1000; mode_set[c] = 1'b0;
    end
    for (int i = 0; i <= CL; i++) begin rd_v[i] = 1'b0; rd_d[i] = 16'h0000; end
end

task automatic rule(input integer chip, input string what);
    $display("SDRAM RULE BROKEN (chip %0d) at cycle %0d: %s", chip, cyc, what);
    n_rule++;
    $fatal(1, "sdram_hwsim");
endtask

// DQ: the controller (ctrl.dq_oen low) and a chip never drive it together
always @(posedge clk)
    if (resetn && drive_r && !ctrl.dq_oen) rule(0, "DQ driven by a chip and the controller");

always @(negedge clk) begin
    logic [2:0] cmd;
    integer ch;
    if (resetn && drive_r && !ctrl.dq_oen) rule(0, "DQ driven by a chip and the controller");
    cyc <= cyc + 1;
    // a 128MB module: chip 1 has the inverted chip select; a single chip ignores nCS high
    ch = (sdram_size == 2'd3) ? (ncs ? 1 : 0) : 0;
    cmd = (sdram_size != 2'd3 && ncs) ? CMD_NOP : {nras, ncas, nwe};

    for (int i = 0; i < CL; i++) begin rd_v[i] = rd_v[i + 1]; rd_d[i] = rd_d[i + 1]; end
    rd_v[CL] = 1'b0;
    drive_r <= rd_v[0];
    dout_r  <= rd_d[0];

    for (int c = 0; c < 2; c++)
        for (int b = 0; b < 4; b++)
            if (closing[c][b] && cyc >= ap_start[c][b]) begin
                closing[c][b] = 1'b0;
                active[c][b] = 1'b0;
                t_idle[c][b] = ap_start[c][b] + T_RP;
            end

    if (resetn && cmd != CMD_NOP) begin
        if (cyc < t_ref_end[ch]) rule(ch, $sformatf("command %b during a refresh", cmd));
        case (cmd)
        CMD_ACT: begin
            if (!mode_set[ch]) rule(ch, "ACT before the mode register set");
            if (cyc < t_mrs[ch] + T_MRD) rule(ch, "ACT within tMRD");
            if (active[ch][ba] || closing[ch][ba]) rule(ch, $sformatf("ACT bank %0d while open", ba));
            if (cyc < t_idle[ch][ba]) rule(ch, $sformatf("ACT bank %0d within tRP", ba));
            if (cyc < t_act[ch][ba] + T_RC) rule(ch, $sformatf("ACT bank %0d within tRC", ba));
            if (cyc < t_act_any[ch] + T_RRD) rule(ch, $sformatf("ACT bank %0d within tRRD", ba));
            active[ch][ba] = 1'b1;
            row[ch][ba] = a;
            t_act[ch][ba] = cyc;
            t_act_any[ch] = cyc;
        end
        CMD_RD, CMD_WR: begin
            logic [25:0] w;
            if (!active[ch][ba] || closing[ch][ba]) rule(ch, $sformatf("READ/WRITE bank %0d with no open row", ba));
            if (cyc < t_act[ch][ba] + T_RCD) rule(ch, $sformatf("READ/WRITE bank %0d within tRCD", ba));
            w = word_index(ch[0], ba, row[ch][ba], a[9:0], sdram_size);
            if (cmd == CMD_WR) begin
                // the byte masks: the chips' DQMH / DQML are wired to A12 / A11 on a MiSTer module
                if (!a[12]) mem[w][15:8] = dq[15:8];
                if (!a[11]) mem[w][7:0]  = dq[7:0];
                t_wr[ch][ba] = cyc;
            end else begin
                if (a[12:11] != 2'b00) rule(ch, "READ with a byte masked (A12 / A11 are DQMH / DQML)");
                rd_v[CL] = 1'b1;
                rd_d[CL] = mem[w];
            end
            if (a[10]) begin
                longint s;
                s = (cmd == CMD_WR) ? cyc + T_WR : cyc + 1;
                if (s < t_act[ch][ba] + T_RAS) s = t_act[ch][ba] + T_RAS;
                closing[ch][ba] = 1'b1;
                ap_start[ch][ba] = s;
            end
        end
        CMD_PRE: begin
            for (int b = 0; b < 4; b++)
                if (a[10] || b == ba) begin
                    if (closing[ch][b]) rule(ch, $sformatf("PRECHARGE bank %0d during its auto precharge", b));
                    if (active[ch][b]) begin
                        if (cyc < t_act[ch][b] + T_RAS) rule(ch, $sformatf("PRECHARGE bank %0d within tRAS", b));
                        if (cyc < t_wr[ch][b] + T_WR) rule(ch, $sformatf("PRECHARGE bank %0d within tWR", b));
                        active[ch][b] = 1'b0;
                        t_idle[ch][b] = cyc + T_RP;
                    end
                end
        end
        CMD_REF: begin
            for (int b = 0; b < 4; b++)
                if (active[ch][b] || closing[ch][b] || cyc < t_idle[ch][b])
                    rule(ch, $sformatf("AUTO REFRESH with bank %0d not idle", b));
            t_ref_end[ch] = cyc + T_RFC;
        end
        CMD_MRS: begin
            for (int b = 0; b < 4; b++)
                if (active[ch][b] || closing[ch][b] || cyc < t_idle[ch][b]) rule(ch, "MODE REGISTER SET with a bank not idle");
            if (a[2:0] != 3'b000) rule(ch, "burst length other than 1");
            if (a[6:4] != CL) rule(ch, "CAS latency");
            mode_set[ch] = 1'b1;
            t_mrs[ch] = cyc;
        end
        default: ;
        endcase
    end
end

endmodule
