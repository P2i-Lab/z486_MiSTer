`timescale 1ns / 1ns

module tb_sdram_size;
    logic clk = 0;
    logic resetn = 0;
    logic [1:0] sdram_size = 3;
    logic valid = 0;
    logic ready;
    logic [26:0] addr = 0;
    logic busy;
    wire [15:0] dq;
    wire [12:0] sdram_a;
    wire [1:0] sdram_ba;
    wire [1:0] sdram_dqm;
    wire sdram_nwe, sdram_nras, sdram_ncas, sdram_ncs, sdram_cke;

    always #5 clk = ~clk;

    sdram #(
        .FREQ(1_000_000),
        .HAS_DQM(1'b0)
    ) dut (
        .clk(clk),
        .resetn(resetn),
        .nce(1'b0),
        .refresh_allowed(1'b1),
        .busy(busy),
        .sdram_size(sdram_size),
        .valid0(valid),
        .ready0(ready),
        .wr0(1'b1),
        .addr0(addr),
        .din0(32'h1234_5678),
        .dout0(),
        .resp_valid0(),
        .be0(4'hF),
        .burst_cnt0(4'd1), .burst_wrap0(1'b0),
        .burst_done0(),
        .valid1(1'b0), .ready1(), .wr1(1'b0), .addr1(27'd0),
        .din1(32'd0), .dout1(), .be1(4'd0), .resp_valid1(),
        .burst_cnt1(4'd0), .burst_wrap1(1'b0), .burst_done1(),
        .valid2(1'b0), .ready2(), .wr2(1'b0), .addr2(27'd0),
        .din2(32'd0), .dout2(), .be2(4'd0), .resp_valid2(),
        .burst_cnt2(4'd0), .burst_wrap2(1'b0), .burst_done2(),
        .SDRAM_DQ(dq),
        .SDRAM_A(sdram_a),
        .SDRAM_DQM(sdram_dqm),
        .SDRAM_BA(sdram_ba),
        .SDRAM_nWE(sdram_nwe),
        .SDRAM_nRAS(sdram_nras),
        .SDRAM_nCAS(sdram_ncas),
        .SDRAM_nCS(sdram_ncs),
        .SDRAM_CKE(sdram_cke)
    );

    logic used [65536];

    task automatic expect_activate(
        input logic [1:0] size,
        input logic [26:0] address,
        input logic expected_cs,
        input logic [1:0] expected_bank,
        input logic [12:0] expected_row,
        input logic [12:0] expected_column
    );
        begin
            while (busy) @(posedge clk);
            @(negedge clk);
            sdram_size = size;
            addr = address;
            valid = 1;
            do begin
                @(posedge clk);
                #1;
            end while (!ready);
            // P2i Lab: the open-page controller activates the row after it takes the request
            // (OPEN), first precharging the bank when an earlier case left another row open in
            // it, and refreshes (every few cycles at this clock) come between: the ACT is the
            // first command that is not a NOP, a PRECHARGE or a REFRESH
            @(negedge clk);
            valid = 0;
            while ({sdram_nras, sdram_ncas, sdram_nwe} === 3'b111 ||
                   {sdram_nras, sdram_ncas, sdram_nwe} === 3'b010 ||
                   {sdram_nras, sdram_ncas, sdram_nwe} === 3'b001) begin
                @(posedge clk);
                #1;
            end
            if ({sdram_nras, sdram_ncas, sdram_nwe} !== 3'b011 ||
                sdram_ncs !== expected_cs || sdram_ba !== expected_bank ||
                sdram_a !== expected_row || sdram_dqm !== expected_row[12:11]) begin
                $error("size=%0d addr=%08h: CMD/CS/BA/A=%b/%b/%b/%h expected 011/%b/%b/%h",
                       size, address, {sdram_nras, sdram_ncas, sdram_nwe}, sdram_ncs, sdram_ba, sdram_a,
                       expected_cs, expected_bank, expected_row);
                $fatal;
            end
            do begin
                @(posedge clk);
                #1;
            end while ({sdram_nras, sdram_ncas, sdram_nwe} != 3'b100);
            if (sdram_ncs !== expected_cs || sdram_ba !== expected_bank ||
                sdram_a !== expected_column) begin
                $error("size=%0d addr=%08h: write CS/BA/A=%b/%b/%h expected %b/%b/%h",
                       size, address, sdram_ncs, sdram_ba, sdram_a,
                       expected_cs, expected_bank, expected_column);
                $fatal;
            end
        end
    endtask

    initial begin
        repeat (3) @(negedge clk);
        resetn = 1;
        while (busy) @(posedge clk);

        // P2i Lab (bankx): every place of a 64 MB and of a 128 MB module is used once, and the
        // three bits above the columns alone choose another bank (chip) each
        for (int s = 2; s <= 3; s++) begin
            int n;
            n = (s == 3) ? 65536 : 32768;
            for (int k = 0; k < 65536; k++) used[k] = 1'b0;
            for (int k = 0; k < n; k++) begin
                logic [26:0] ad;
                logic [2:0] bi;
                logic [12:0] rw;
                ad = 27'(k) << 11;
                bi = dut.f_bi(ad, 2'(s)); rw = dut.f_row(ad, 2'(s));
                if (used[{bi, rw}] || (s == 2 && bi[2])) $fatal(1, "size %0d: %08h shares bank %0d row %0h", s, ad, bi, rw);
                if (bi[2] !== dut.f_chip(ad, 2'(s))) $fatal(1, "size %0d: %08h chip", s, ad);
                used[{bi, rw}] = 1'b1;
            end
        end
`ifdef P2I_CORE_FAST
        if (!$test$plusargs("p2i_bankx_off")) begin
            // the Fast core's split: the XORs are 0 for small addresses, as below; a copy whose
            // two areas are 8 KB, 16 KB, 64 KB or 1 MB apart has them in different banks
            expect_activate(2'd1, 27'h100_0000, 1'b0, 2'b00, 13'h1000, 13'd0);
            expect_activate(2'd2, 27'h100_0000, 1'b0, 2'b00, 13'h0800, 13'd0);
            expect_activate(2'd2, 27'h200_0000, 1'b0, 2'b00, 13'h1000, 13'd0);
            expect_activate(2'd2, 27'h000_1800, 1'b0, 2'b11, 13'd0, 13'd0);
            expect_activate(2'd2, 27'h000_0400, 1'b0, 2'b00, 13'd0, 13'h0200);
            expect_activate(2'd2, 27'h000_4000, 1'b0, 2'b01, 13'h0002, 13'd0);
            expect_activate(2'd2, 27'h010_0000, 1'b0, 2'b01, 13'h0080, 13'd0);
            expect_activate(2'd3, 27'h000_2000, 1'b1, 2'b00, 13'd0, 13'd0);
            expect_activate(2'd3, 27'h001_0000, 1'b1, 2'b00, 13'h0008, 13'd0);
            expect_activate(2'd3, 27'h400_0000, 1'b0, 2'b00, 13'h0001, 13'd0);
            $display("PASS: SDRAM maps 32/64/128MB module geometries (XORed banks)");
            $finish;
        end
`endif

        // P2i Lab: the bank sits right above the columns (src/memory/sdram.v, BANK_INTERLEAVE):
        // 32MB geometry bank = addr[11:10], row = addr[24:12]; 64/128MB bank = addr[12:11],
        // row = addr[25:13]; the columns are unchanged.
        // 16MB is row 1000h of bank 0 under the 32MB module geometry.
        expect_activate(2'd1, 27'h100_0000, 1'b0, 2'b00, 13'h1000, 13'd0);
        // The same address is row 0800h under 64MB geometry.
        expect_activate(2'd2, 27'h100_0000, 1'b0, 2'b00, 13'h0800, 13'd0);
        // Upper row address bits are also mirrored onto the MiSTer DQM pins.
        expect_activate(2'd2, 27'h200_0000, 1'b0, 2'b00, 13'h1000, 13'd0);
        // Neighbouring 2KB blocks are in different banks.
        expect_activate(2'd2, 27'h000_1800, 1'b0, 2'b11, 13'd0, 13'd0);
        // A10 is a column bit on 64/128MB modules, not a row bit as on 32MB.
        expect_activate(2'd2, 27'h000_0400, 1'b0, 2'b00, 13'd0, 13'h0200);
        // The upper 64MB of a 128MB module selects its second chip.
        expect_activate(2'd3, 27'h400_0000, 1'b1, 2'b00, 13'd0, 13'd0);

        $display("PASS: SDRAM maps 32/64/128MB module geometries");
        $finish;
    end
endmodule
