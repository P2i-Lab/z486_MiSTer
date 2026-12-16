// sdram_chip_model.sv - P2i Lab: a strict behavioural model of one x16 SDR SDRAM chip (4 banks,
// burst length 1), for the tests of src/memory/sdram.v.
//
// The chip takes commands on the rising edge of its own clock. On the board SDRAM_CLK is the
// controller's clock shifted by 180 degrees (the production PLL's outclk_1, half a period), so
// the benches give it ~clk: commands are seen on the controller's falling edges, as in
// tb_sdram_partial.sv. READ data is driven CL chip cycles after the command for one cycle (with
// CL = 2 the controller samples it into its DQ register CL + 1 controller edges after it issued
// the command: the convention the controller's capture counters were written for).
//
// Every rule a controller must keep is checked, in chip cycles of the bench's clock:
//   ACT: the bank idle and its precharge done (tRP), tRC since its last ACT, tRRD since the
//        chip's last ACT, not during a refresh (tRFC), tMRD after a mode register set;
//   READ / WRITE: the bank active, tRCD since its ACT, not after an auto precharge of the bank;
//   PRECHARGE: tRAS since the ACT and tWR since the bank's last write (an idle bank: no-op);
//   READ / WRITE with auto precharge (A10): the precharge starts one cycle after a READ,
//        tWR after a WRITE, never before tRAS (tRAS lockout, as Alliance and Micron parts do);
//   AUTO REFRESH: every bank idle; MODE REGISTER SET: every bank idle, burst length 1.
// The byte masks are those of a MiSTer module: the chip's DQMH / DQML pins are wired to A12 / A11.
// A WRITE leaves a masked byte as it was; a READ must not mask (with CL = 2 the mask seen with the
// READ is the one that applies to its data).
// The refresh gaps are measured (the longest one is in max_refresh_gap). Errors stop the run.
`timescale 1ps/1ps
module sdram_chip_model #(
    parameter integer COL_BITS = 10,  // 64 MB part (32M x 16): 1024 columns; 32 MB part: 512
    parameter integer CL    = 2,
    parameter integer T_RCD = 2,      // the cycle counts of an -6 / -7 part at 85 MHz
    parameter integer T_RP  = 2,
    parameter integer T_RC  = 6,
    parameter integer T_RAS = 4,
    parameter integer T_RRD = 2,
    parameter integer T_WR  = 2,
    parameter integer T_RFC = 6,
    parameter integer T_MRD = 2,
    parameter string  NAME  = "chip"
) (
    input         clk,
    inout  [15:0] dq,
    input  [12:0] a,
    input   [1:0] ba,
    input         ncs,
    input         nras,
    input         ncas,
    input         nwe,
    output        drive        // the chip drives dq in this cycle
);

localparam [2:0] CMD_MRS = 3'b000, CMD_REF = 3'b001, CMD_PRE = 3'b010, CMD_ACT = 3'b011,
                 CMD_WR  = 3'b100, CMD_RD  = 3'b101, CMD_NOP = 3'b111;

logic [15:0] mem [int unsigned];

longint cyc = 0;
bit     active [4];
bit     closing [4];               // auto precharge issued: no more access until idle
logic [12:0] row [4];
longint t_act [4];                 // the bank's last ACT (-1000: none)
longint t_idle [4];                // the earliest cycle of the bank's next ACT
longint t_wr [4];                  // the bank's last write
longint ap_start [4];              // the cycle its auto precharge starts (when closing)
longint t_act_any = -1000;
longint t_ref_end = 0;
longint t_mrs = -1000;
bit     mode_set = 1'b0;
longint last_ref = -1;
longint max_refresh_gap = 0;
longint n_act = 0, n_rd = 0, n_wr = 0, n_pre = 0, n_ref = 0;
longint n_masked = 0;              // WRITEs with a byte masked
int     errors = 0;

logic        rd_v [CL + 1];
logic [15:0] rd_d [CL + 1];
logic        drive_r = 1'b0;
logic [15:0] dout_r = 16'h0000;
assign dq = drive_r ? dout_r : 16'hzzzz;
assign drive = drive_r;

initial begin
    for (int b = 0; b < 4; b++) begin
        active[b] = 1'b0; closing[b] = 1'b0; row[b] = 13'd0;
        t_act[b] = -1000; t_idle[b] = 0; t_wr[b] = -1000; ap_start[b] = 0;
    end
    for (int i = 0; i <= CL; i++) begin rd_v[i] = 1'b0; rd_d[i] = 16'h0000; end
end

function automatic int unsigned key(input [1:0] b, input [12:0] r, input [COL_BITS-1:0] c);
    key = {b, r, c};
endfunction

task automatic fail(input string what);
    $display("[%s] SDRAM RULE BROKEN at chip cycle %0d (%0t ps): %s", NAME, cyc, $time, what);
    errors++;
    $fatal(1, "sdram_chip_model");
endtask

// a bench writes or reads the array directly (preload, final compare)
function automatic logic [15:0] peek(input [1:0] b, input [12:0] r, input [COL_BITS-1:0] c);
    int unsigned k = key(b, r, c);
    peek = mem.exists(k) ? mem[k] : 16'h0000;
endfunction

always @(posedge clk) begin
    logic [2:0] cmd;
    cyc <= cyc + 1;
    cmd = ncs ? CMD_NOP : {nras, ncas, nwe};

    // the read pipeline: a READ's data leaves CL cycles after the command, for one cycle (the
    // shift first, then the output: a READ at cycle c is driven from c + CL to c + CL + 1)
    for (int i = 0; i < CL; i++) begin rd_v[i] = rd_v[i + 1]; rd_d[i] = rd_d[i + 1]; end
    rd_v[CL] = 1'b0;
    drive_r <= rd_v[0];
    dout_r  <= rd_d[0];

    // auto precharges reaching their start
    for (int b = 0; b < 4; b++)
        if (closing[b] && cyc >= ap_start[b]) begin
            closing[b] = 1'b0;
            active[b] = 1'b0;
            t_idle[b] = ap_start[b] + T_RP;
        end

    if (cyc < t_ref_end && cmd != CMD_NOP)
        fail($sformatf("command %b during a refresh (tRFC until %0d)", cmd, t_ref_end));

    case (cmd)
    CMD_ACT: begin
        if (!mode_set) fail("ACT before the mode register is set");
        if (cyc < t_mrs + T_MRD) fail("ACT within tMRD of the mode register set");
        if (active[ba] || closing[ba]) fail($sformatf("ACT bank %0d while it is open (row %0h)", ba, row[ba]));
        if (cyc < t_idle[ba]) fail($sformatf("ACT bank %0d before its precharge ends (tRP: %0d)", ba, t_idle[ba]));
        if (cyc < t_act[ba] + T_RC) fail($sformatf("ACT bank %0d within tRC of its last ACT (%0d)", ba, t_act[ba]));
        if (cyc < t_act_any + T_RRD) fail($sformatf("ACT bank %0d within tRRD of the last ACT (%0d)", ba, t_act_any));
        active[ba] = 1'b1;
        row[ba] = a;
        t_act[ba] = cyc;
        t_act_any = cyc;
        n_act++;
    end
    CMD_RD, CMD_WR: begin
        int unsigned k;
        if (!active[ba] || closing[ba])
            fail($sformatf("%s bank %0d with no open row", cmd == CMD_RD ? "READ" : "WRITE", ba));
        if (cyc < t_act[ba] + T_RCD)
            fail($sformatf("%s bank %0d within tRCD of its ACT (%0d)", cmd == CMD_RD ? "READ" : "WRITE", ba, t_act[ba]));
        k = key(ba, row[ba], a[COL_BITS-1:0]);
        if (cmd == CMD_WR) begin
            logic [15:0] old;
            old = mem.exists(k) ? mem[k] : 16'h0000;
            mem[k] = {a[12] ? old[15:8] : dq[15:8], a[11] ? old[7:0] : dq[7:0]};
            t_wr[ba] = cyc;
            n_wr++;
            if (a[12:11] != 2'b00) n_masked++;
        end else begin
            if (a[12:11] != 2'b00) fail("READ with a byte masked (A12 / A11 are DQMH / DQML)");
            rd_v[CL] = 1'b1;
            rd_d[CL] = mem.exists(k) ? mem[k] : 16'h0000;
            n_rd++;
        end
        if (a[10]) begin
            longint s;
            s = (cmd == CMD_WR) ? cyc + T_WR : cyc + 1;
            if (s < t_act[ba] + T_RAS) s = t_act[ba] + T_RAS;   // tRAS lockout
            closing[ba] = 1'b1;
            ap_start[ba] = s;
        end
    end
    CMD_PRE: begin
        for (int b = 0; b < 4; b++)
            if (a[10] || (b == ba)) begin
                if (closing[b]) fail($sformatf("PRECHARGE bank %0d during its auto precharge", b));
                if (active[b]) begin
                    if (cyc < t_act[b] + T_RAS) fail($sformatf("PRECHARGE bank %0d within tRAS of its ACT (%0d)", b, t_act[b]));
                    if (cyc < t_wr[b] + T_WR) fail($sformatf("PRECHARGE bank %0d within tWR of its write (%0d)", b, t_wr[b]));
                    active[b] = 1'b0;
                    t_idle[b] = cyc + T_RP;
                end
            end
        n_pre++;
    end
    CMD_REF: begin
        for (int b = 0; b < 4; b++) begin
            if (active[b] || closing[b]) fail($sformatf("AUTO REFRESH with bank %0d open", b));
            if (cyc < t_idle[b]) fail($sformatf("AUTO REFRESH before bank %0d's precharge ends", b));
        end
        if (last_ref >= 0 && cyc - last_ref > max_refresh_gap) max_refresh_gap = cyc - last_ref;
        last_ref = cyc;
        t_ref_end = cyc + T_RFC;
        n_ref++;
    end
    CMD_MRS: begin
        for (int b = 0; b < 4; b++)
            if (active[b] || closing[b] || cyc < t_idle[b]) fail("MODE REGISTER SET with a bank not idle");
        if (a[2:0] != 3'b000) fail($sformatf("burst length %0d (the model has 1 only)", a[2:0]));
        if (a[6:4] != CL) fail($sformatf("CAS latency %0d, the model is built for %0d", a[6:4], CL));
        mode_set = 1'b1;
        t_mrs = cyc;
    end
    default: ;
    endcase
end

endmodule
