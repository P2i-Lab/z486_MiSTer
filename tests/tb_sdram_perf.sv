// tb_sdram_perf.sv - P2i Lab: src/memory/sdram.v at the production clock (85 MHz, the MiSTer
// module wiring: the chips' DQMH / DQML on A12 / A11, a 128 MB module = two 64 MB chips with
// complementary chip selects)
// against two strict chip models (sdram_chip_model.sv: every SDRAM timing rule checked).
//
// +mode=0 (default): random traffic on the CPU port (0) and the DMA port (1): full, half and
//   partial writes, single reads and wrapping 4-dword line reads, with row locality, sequential
//   runs and random rows; every read is compared with a reference memory updated in the order
//   the controller accepts the requests; refresh on. +seed=N, +ops=N (port 0 requests).
// +mode=1: throughput patterns on port 0 alone, each request issued as soon as the previous one
//   is accepted: the controller's cycles per request for sequential dword writes, half writes,
//   byte writes, line reads, misaligned 32-bit pushes, a copy loop, random-row writes; reads are
//   checked too.
// Ends with PASS or a $fatal (a rule broken, a wrong read, a lost response, a DQ bus conflict).
`timescale 1ps/1ps
module tb_sdram_perf;

localparam integer HALF = 5882;              // 85 MHz: 11.764 ns
reg clk = 1'b0;
always #HALF clk = ~clk;
reg resetn = 1'b0;

// SDRAM pins
wire [15:0] sdram_dq;
wire [12:0] sdram_a;
wire  [1:0] sdram_dqm;
wire  [1:0] sdram_ba;
wire        sdram_nwe, sdram_nras, sdram_ncas, sdram_ncs, sdram_cke;

// the request ports 0 and 1 (port 2 is tied off at the instance)
logic        valid [2] = '{1'b0, 1'b0};
wire         ready [3];
logic        wr [2] = '{1'b0, 1'b0};
logic [26:0] addr [2] = '{27'd0, 27'd0};
logic [31:0] din [2] = '{32'd0, 32'd0};
wire  [31:0] dout [3];
logic  [3:0] be [2] = '{4'hF, 4'hF};
wire         resp_valid [3];
logic  [3:0] burst_cnt [2] = '{4'd1, 4'd1};
logic        burst_wrap [2] = '{1'b0, 1'b0};
wire         burst_done [3];
wire         busy;

// TB_WRAPPER: the harness's guest memory src/memory/sdram_hwsim.v (the controller inside it,
// with its own chips and checks) in place of the controller and the chip models below
sdram #(.FREQ(85_000_000), .HAS_DQM(1'b0), .FAST_GRADE(1'b1)) dut (
    .SDRAM_DQ(sdram_dq), .SDRAM_A(sdram_a), .SDRAM_DQM(sdram_dqm), .SDRAM_BA(sdram_ba),
    .SDRAM_nWE(sdram_nwe), .SDRAM_nRAS(sdram_nras), .SDRAM_nCAS(sdram_ncas),
    .SDRAM_nCS(sdram_ncs), .SDRAM_CKE(sdram_cke),
    .clk(clk), .resetn(resetn), .nce(1'b0), .refresh_allowed(1'b1), .busy(busy),
    .sdram_size(2'd3),
    .valid0(valid[0]), .ready0(ready[0]), .wr0(wr[0]), .addr0(addr[0]), .din0(din[0]),
    .dout0(dout[0]), .be0(be[0]), .resp_valid0(resp_valid[0]), .burst_cnt0(burst_cnt[0]),
    .burst_wrap0(burst_wrap[0]), .burst_done0(burst_done[0]),
    .valid1(valid[1]), .ready1(ready[1]), .wr1(wr[1]), .addr1(addr[1]), .din1(din[1]),
    .dout1(dout[1]), .be1(be[1]), .resp_valid1(resp_valid[1]), .burst_cnt1(burst_cnt[1]),
    .burst_wrap1(burst_wrap[1]), .burst_done1(burst_done[1]),
    .valid2(1'b0), .ready2(ready[2]), .wr2(1'b0), .addr2(27'd0), .din2(32'd0),
    .dout2(dout[2]), .be2(4'd0), .resp_valid2(resp_valid[2]), .burst_cnt2(4'd0),
    .burst_wrap2(1'b0), .burst_done2(burst_done[2])
);

`ifndef TB_WRAPPER
wire chip_clk = ~clk;                        // SDRAM_CLK: 180 degrees
wire drive0, drive1;
sdram_chip_model #(.COL_BITS(10), .NAME("chip0")) chip0 (
    .clk(chip_clk), .dq(sdram_dq), .a(sdram_a), .ba(sdram_ba), .ncs(sdram_ncs),
    .nras(sdram_nras), .ncas(sdram_ncas), .nwe(sdram_nwe), .drive(drive0));
sdram_chip_model #(.COL_BITS(10), .NAME("chip1")) chip1 (
    .clk(chip_clk), .dq(sdram_dq), .a(sdram_a), .ba(sdram_ba), .ncs(~sdram_ncs),
    .nras(sdram_nras), .ncas(sdram_ncas), .nwe(sdram_nwe), .drive(drive1));

// DQ bus: one driver at a time
always @(clk) begin
    #(HALF / 2);
    if (drive0 && drive1) $fatal(1, "DQ CONFLICT: both chips drive at %0t", $time);
    if ((drive0 || drive1) && !dut.dq_oen) $fatal(1, "DQ CONFLICT: a chip and the controller drive at %0t", $time);
end
`endif

// ---------------------------------------------------------------------------------------------
int seed = 1;
int ops = 20000;
int mode = 0;
longint cyc = 0;
always @(posedge clk) cyc <= cyc + 1;

// reference memory (bytes) and the reads' expected dwords, per port
logic [7:0] ref_mem [int unsigned];
logic [31:0] exp_q0 [$];
logic [31:0] exp_q1 [$];
longint n_acc [2], n_wr_acc [2], n_rd_acc [2], n_resp [2];

function automatic logic [31:0] ref_dword(input [26:0] a);
    logic [31:0] d;
    for (int b = 0; b < 4; b++) begin
        int unsigned k = {a[26:2], 2'(b)};
        d[8*b +: 8] = ref_mem.exists(k) ? ref_mem[k] : 8'h00;
    end
    ref_dword = d;
endfunction

// ---------------------------------------------------------------------------------------------
// requesters, as the system's: a request is held (valid and its fields) until the controller's
// ready pulse is seen on a clock edge, and the next one is presented from that edge on (the
// outputs change after it, so on the edge right after an acceptance the controller still sees
// the accepted request: it must not take it twice). One block: the accepted request is
// recorded (the reference memory, the reads' expected dwords) before the next one is made.
// st 0 = gap, 1 = request held. cur_*: the request presented (the outputs follow it).
int st [2], gap [2];
longint want [2];
logic        last_ready [2];
logic [26:0] last [2];
logic [26:0] hot [4];
logic        cur_wr [2];
logic [26:0] cur_addr [2];
logic [31:0] cur_din [2];
logic  [3:0] cur_be [2];
logic  [3:0] cur_bc [2];
logic        cur_wrap [2];
// mode 1: the pattern list of port 0
int pat_n = 0, pat_i = 0;
logic        pat_wr [8192];
logic [26:0] pat_addr [8192];
logic  [3:0] pat_be [8192];
logic  [3:0] pat_bc [8192];

task automatic record_accept(input int p);
    n_acc[p]++;
    if (cur_wr[p]) begin
        n_wr_acc[p]++;
        for (int b = 0; b < 4; b++)
            if (cur_be[p][b]) ref_mem[{cur_addr[p][26:2], 2'(b)}] = cur_din[p][8*b +: 8];
    end else begin
        int n = (cur_bc[p] == 0) ? 1 : cur_bc[p];
        n_rd_acc[p]++;
        for (int i = 0; i < n; i++) begin
            logic [26:0] ai;
            if (cur_wrap[p] && cur_bc[p] == 4)
`ifdef P2I_CORE_FAST
                ai = {cur_addr[p][26:4], $test$plusargs("p2i_xord_off") ? 2'(cur_addr[p][3:2] + i) : cur_addr[p][3:2] ^ 2'(i), 2'b00};    // (xord)
`else
                ai = {cur_addr[p][26:4], 2'(cur_addr[p][3:2] + i), 2'b00};
`endif
            else
                ai = {cur_addr[p][26:2] + 25'(i), 2'b00};
            if (p == 0) exp_q0.push_back(ref_dword(ai)); else exp_q1.push_back(ref_dword(ai));
        end
    end
endtask

task automatic next_random(input int p);
    int unsigned r = $urandom % 100;
    int unsigned l = $urandom % 100;
    logic [26:0] a;
    // the address: the same row, the next dword, a hot row (rows shared by the two streams in
    // the same banks), anywhere
    if (l < 45)      a = {last[p][26:11], 9'($urandom), 2'b00};
    else if (l < 70) a = last[p] + 27'd4;
    else if (l < 85) a = {hot[$urandom % 4][26:11], 9'($urandom), 2'b00};
    else             a = {27'($urandom)} & 27'h7FF_FFFC;
    cur_wr[p] = 1'b0; cur_be[p] = 4'hF; cur_bc[p] = 4'd1; cur_wrap[p] = 1'b0; cur_din[p] = $urandom;
    if (p == 1) begin                          // DMA: single dwords, reads and writes
        cur_wr[p] = r < 50;
    end else if (r < 35) begin
        cur_wr[p] = 1'b1;
    end else if (r < 45) begin
        cur_wr[p] = 1'b1; cur_be[p] = ($urandom % 2) ? 4'b0011 : 4'b1100;
    end else if (r < 55) begin
        cur_wr[p] = 1'b1; cur_be[p] = 4'(1 + $urandom % 15);
    end else if (r < 75) begin
        cur_bc[p] = 4'd1;
    end else begin
        cur_bc[p] = 4'd4; cur_wrap[p] = 1'b1;
    end
    cur_addr[p] = a;
    last[p] = a;
endtask

// +stale=1: a requester like system.sv's boot copier, which shows the accepted request once
// more after the edge it saw ready (st 2), then the next one: the next request is visible three
// edges after an acceptance, and a ready seen two edges after the last one means that the
// controller took the stale copy
int stale = 0;
longint last_rdy [2] = '{-10, -10};
always @(posedge clk) begin
    if (!resetn) begin
        for (int p = 0; p < 2; p++) begin valid[p] <= 1'b0; st[p] = 0; gap[p] = 0; last_ready[p] = 1'b0; end
    end else begin
        for (int p = 0; p < 2; p++) begin
            if (ready[p] && last_ready[p])
                $fatal(1, "port %0d: ready on two edges in a row (a request taken twice) at cycle %0d", p, cyc);
            if (ready[p] && stale && cyc == last_rdy[p] + 2)
                $fatal(1, "port %0d: ready two edges after the last (the stale copy taken) at cycle %0d", p, cyc);
            if (ready[p] && st[p] != 1)
                $fatal(1, "port %0d: ready with no request at cycle %0d", p, cyc);
            last_ready[p] = ready[p];
            if (ready[p]) last_rdy[p] = cyc;
            if (st[p] == 1 && ready[p]) begin
                record_accept(p);
                st[p] = stale ? 2 : 0;
                gap[p] = (mode == 1) ? 0 : (p == 1 ? 8 + $urandom % 60 : $urandom % 4);
            end else if (st[p] == 2) begin
                st[p] = 0;
            end
            if (st[p] == 0 && want[p] > 0) begin
                if (gap[p] > 0) gap[p]--;
                else if (mode == 1 && p == 0) begin
                    if (pat_i < pat_n) begin
                        cur_wr[0] = pat_wr[pat_i]; cur_addr[0] = pat_addr[pat_i]; cur_be[0] = pat_be[pat_i];
                        cur_bc[0] = pat_bc[pat_i]; cur_wrap[0] = (pat_bc[pat_i] == 4);
                        cur_din[0] = $urandom;
                        pat_i++;
                        want[0]--;
                        st[0] = 1;
                    end
                end else if (mode == 0) begin
                    next_random(p);
                    want[p]--;
                    st[p] = 1;
                end
            end
            valid[p] <= (st[p] != 0);
            wr[p] <= cur_wr[p]; addr[p] <= cur_addr[p]; din[p] <= cur_din[p]; be[p] <= cur_be[p];
            burst_cnt[p] <= cur_bc[p]; burst_wrap[p] <= cur_wrap[p];
        end
        // read responses, oldest first
        for (int p = 0; p < 2; p++)
            if (resp_valid[p]) begin
                logic [31:0] e;
                if ((p == 0 ? exp_q0.size() : exp_q1.size()) == 0)
                    $fatal(1, "port %0d: a read response with none expected at cycle %0d", p, cyc);
                e = (p == 0) ? exp_q0.pop_front() : exp_q1.pop_front();
                n_resp[p]++;
                if (dout[p] !== e)
                    $fatal(1, "port %0d: READ DATA %08x, expected %08x at cycle %0d", p, dout[p], e, cyc);
            end
    end
end

// ---------------------------------------------------------------------------------------------
task automatic wait_quiet;
    int idle = 0;
    while (idle < 40) begin
        @(posedge clk);
        if (!busy && !valid[0] && !valid[1] && exp_q0.size() == 0 && exp_q1.size() == 0) idle++;
        else idle = 0;
    end
endtask

task automatic run_pattern(input string name);
    longint t0, t1;
    pat_i = 0;
    want[0] = pat_n;
    t0 = cyc;
    while (pat_i < pat_n || st[0] == 1) @(posedge clk);
    while (busy || exp_q0.size() != 0) @(posedge clk);
    t1 = cyc;
    $display("  %-44s %5d requests, %7d cycles: %6.2f cycles per request", name, pat_n, t1 - t0,
             real'(t1 - t0) / pat_n);
    wait_quiet();
endtask

task automatic pat_add(input logic w, input logic [26:0] a, input logic [3:0] m, input logic [3:0] c);
    pat_wr[pat_n] = w; pat_addr[pat_n] = a; pat_be[pat_n] = m; pat_bc[pat_n] = c;
    pat_n++;
endtask

initial begin
    void'($value$plusargs("seed=%d", seed));
    void'($value$plusargs("ops=%d", ops));
    void'($value$plusargs("mode=%d", mode));
    void'($value$plusargs("stale=%d", stale));
    void'($urandom(seed));
    for (int p = 0; p < 2; p++) begin
        st[p] = 0; gap[p] = 0; want[p] = 0; n_acc[p] = 0; n_wr_acc[p] = 0; n_rd_acc[p] = 0; n_resp[p] = 0;
    end
    // a few hot rows in the same banks (row conflicts between the two ports' streams)
    hot[0] = 27'h0012000; hot[1] = 27'h0016800; hot[2] = 27'h4012000; hot[3] = 27'h0812000;
    last[0] = 27'h0100000; last[1] = 27'h0016800;
    for (int p = 0; p < 2; p++) begin
        cur_wr[p] = 1'b0; cur_addr[p] = 27'd0; cur_din[p] = 32'd0; cur_be[p] = 4'hF;
        cur_bc[p] = 4'd1; cur_wrap[p] = 1'b0;
    end
    // +noreset=1: the controller runs from time 0 with no reset pulse (as the harness may start)
    if ($test$plusargs("noreset")) resetn = 1'b1;
    repeat (4) @(posedge clk);
    resetn = 1'b1;
    // the controller's power-up wait and configuration
    while (busy) @(posedge clk);
    repeat (20) @(posedge clk);
    if (mode == 0) begin
        longint t0 = cyc;
        want[0] = ops;
        want[1] = ops / 8;
        while (want[0] > 0 || want[1] > 0 || st[0] == 1 || st[1] == 1) @(posedge clk);
        wait_quiet();
        $display("random: port 0 %0d requests (%0d writes, %0d reads, %0d dwords back), port 1 %0d (%0d writes, %0d reads) in %0d cycles",
                 n_acc[0], n_wr_acc[0], n_rd_acc[0], n_resp[0], n_acc[1], n_wr_acc[1], n_rd_acc[1], cyc - t0);
    end else begin
        pat_n = 0; for (int i = 0; i < 512; i++) pat_add(1, 27'h0100000 + 27'(4 * i), 4'hF, 1);
        run_pattern("sequential dword writes");
        pat_n = 0; for (int i = 0; i < 512; i++) pat_add(1, 27'h0110000 + 27'(4 * i), (i % 2) ? 4'b1100 : 4'b0011, 1);
        run_pattern("sequential half writes (0011 / 1100)");
        pat_n = 0; for (int i = 0; i < 256; i++) pat_add(1, 27'h0120000 + 27'(4 * i), 4'b0001 << (i % 4), 1);
        run_pattern("sequential byte writes");
        pat_n = 0; for (int i = 0; i < 256; i++) pat_add(1, 27'h0128000 + 27'(4 * i), (i % 2) ? 4'b0111 : 4'b1110, 1);
        run_pattern("sequential 3-byte writes (1110 / 0111)");
        pat_n = 0; for (int i = 0; i < 256; i++) pat_add(1, 27'h012C000 + 27'(4 * i), 4'b0110, 1);
        run_pattern("sequential 2-byte writes across the halves");
        // the bytes next to the ones written must be as before: read all of it back
        pat_n = 0; for (int i = 0; i < 64; i++) pat_add(0, 27'h0120000 + 27'(16 * i), 4'hF, 4);
        run_pattern("the byte writes read back");
        pat_n = 0; for (int i = 0; i < 64; i++) pat_add(0, 27'h0128000 + 27'(16 * i), 4'hF, 4);
        run_pattern("the 3-byte writes read back");
        pat_n = 0; for (int i = 0; i < 64; i++) pat_add(0, 27'h012C000 + 27'(16 * i), 4'hF, 4);
        run_pattern("the 2-byte writes read back");
        pat_n = 0; for (int i = 0; i < 256; i++) begin
            pat_add(1, 27'h0130002 + 27'(4 * i) - 27'd2, 4'b1100, 1);
            pat_add(1, 27'h0130000 + 27'(4 * i) + 27'd4, 4'b0011, 1);
        end
        run_pattern("misaligned 32-bit stores (two halves each)");
        pat_n = 0; for (int i = 0; i < 256; i++) pat_add(0, 27'h0100000 + 27'(16 * i), 4'hF, 4);
        run_pattern("sequential line reads (4 dwords)");
        pat_n = 0; for (int i = 0; i < 256; i++) pat_add(0, 27'h0100000 + 27'(4 * i), 4'hF, 1);
        run_pattern("sequential single reads");
        pat_n = 0; for (int i = 0; i < 128; i++) begin
            pat_add(0, 27'h0100000 + 27'(16 * i), 4'hF, 4);
            for (int j = 0; j < 4; j++) pat_add(1, 27'h0140000 + 27'(16 * i + 4 * j), 4'hF, 1);
        end
        run_pattern("copy loop (line read, 4 dword writes)");
        pat_n = 0; for (int i = 0; i < 256; i++) pat_add(1, {5'($urandom), 9'($urandom), 11'(4 * i), 2'b00} & 27'h7FF_FFFC, 4'hF, 1);
        run_pattern("random-row dword writes");
        pat_n = 0; for (int i = 0; i < 256; i++) pat_add(0, {5'($urandom), 9'($urandom), 9'($urandom), 4'b0000}, 4'hF, 4);
        run_pattern("random-row line reads");
    end
`ifndef TB_WRAPPER
    $display("chip0: %0d ACT, %0d READ, %0d WRITE (%0d masked), %0d PRECHARGE, %0d REFRESH, longest refresh gap %0d cycles",
             chip0.n_act, chip0.n_rd, chip0.n_wr, chip0.n_masked, chip0.n_pre, chip0.n_ref, chip0.max_refresh_gap);
    $display("chip1: %0d ACT, %0d READ, %0d WRITE (%0d masked), %0d PRECHARGE, %0d REFRESH, longest refresh gap %0d cycles",
             chip1.n_act, chip1.n_rd, chip1.n_wr, chip1.n_masked, chip1.n_pre, chip1.n_ref, chip1.max_refresh_gap);
`else
    $display("sdram_hwsim: %0d cycles, %0d rules broken", dut.cyc, dut.n_rule);
`endif
    $display("PASS");
    $finish;
end

initial begin
    #(64'd400_000_000_000);                     // 400 ms of simulated time
    $fatal(1, "TIMEOUT");
end

endmodule
