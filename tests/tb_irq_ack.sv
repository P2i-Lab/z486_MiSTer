// tb_irq_ack: the interrupt controllers, the acknowledge bridge and the keyboard controller of the core with a processor that works like
// Windows 95 (specific EOI at the entry of each interrupt). Sources: timer, keyboard, sound, mouse, disk.
// Every vector the processor gets must be the interrupt that the controllers mark as served; every byte of the mouse and of the keyboard must arrive.
// A key that the status shows as a mouse's byte (ps2.v, bit 5) is counted; that is a known limit, not a failure.
// +ends=N  number of disk interrupts (default 200000); +seed=N; +plain  no keyboard, no mouse
`timescale 1ns/1ps
module tb_irq_ack;
    logic clk = 0; always #5 clk = ~clk;
    logic rst_n = 0;
    int unsigned rnd; int ends = 200000; int seed = 1; bit plain, poll;
    function automatic int unsigned r(input int unsigned n); r = $urandom(rnd) % n; rnd = $urandom; endfunction

    // the I/O bus as the adapter makes it: one clock of strobe, the data one clock later
    logic [15:0] io_a = 0; logic io_rd = 0, io_wr = 0; logic [7:0] io_wd = 0; wire [7:0] pic_q, ps2_q;
    wire cs_m = (io_a[15:1] == 15'h0010), cs_s = (io_a[15:1] == 15'h0050), cs_k = (io_a[15:3] == 13'h000C);
    wire irq1, irq12; logic irq0 = 0, irq5 = 0, irq14 = 0;
    wire intr_p; wire [7:0] vec_p; wire done_p; wire intr; logic inta = 0; wire [31:0] inta_d; wire inta_rdy;
    wire [15:0] lines = {1'b0, irq14, 1'b0, irq12, 4'd0, 2'b00, irq5, 3'b000, irq1, irq0};
    pic pic (.clk, .rst_n, .io_address(io_a[0]), .io_read(io_rd), .io_readdata(pic_q), .io_write(io_wr), .io_writedata(io_wd), .io_master_cs(cs_m), .io_slave_cs(cs_s),
             .interrupt_input(lines), .interrupt_do(intr_p), .interrupt_vector(vec_p), .interrupt_done(done_p));
    pic_inta_bridge br (.clk, .reset_n(rst_n), .pic_interrupt_do(intr_p), .pic_interrupt_vector(vec_p), .pic_interrupt_done(done_p),
             .cpu_intr(intr), .cpu_inta(inta), .cpu_inta_din(inta_d), .cpu_inta_ready(inta_rdy));

    // keyboard and mouse: the core's controller, the framework's two devices
    logic ps2c = 0; int dv = 0; always @(posedge clk) if (dv == 24) begin dv <= 0; ps2c <= ~ps2c; end else dv <= dv + 1;
    logic [7:0] kw = 0, mw = 0; logic kwe = 0, mwe = 0; wire kc, kd, mc, md, kco, kdo, mco, mdo, kte, mte; wire [8:0] krd, mrd;
    ps2_device kbd (.clk_sys(clk), .wdata(kw), .we(kwe), .ps2_clk(ps2c), .ps2_clk_out(kc), .ps2_dat_out(kd), .tx_empty(kte), .ps2_clk_in(kco), .ps2_dat_in(kdo), .rdata(krd), .rd(krd[8]));
    ps2_device mou (.clk_sys(clk), .wdata(mw), .we(mwe), .ps2_clk(ps2c), .ps2_clk_out(mc), .ps2_dat_out(md), .tx_empty(mte), .ps2_clk_in(mco), .ps2_dat_in(mdo), .rdata(mrd), .rd(mrd[8]));
    ps2 ps2 (.clk, .rst_n, .irq_keyb(irq1), .irq_mouse(irq12), .io_address(io_a[3:0]), .io_read(io_rd), .io_readdata(ps2_q), .io_write(io_wr), .io_writedata(io_wd), .io_cs(cs_k), .ctl_cs(1'b0),
             .output_a20_enable(), .output_reset_n(), .a20_enable(), .ps2_kbclk(kc), .ps2_kbdat(kd), .ps2_kbclk_out(kco), .ps2_kbdat_out(kdo),
             .ps2_mouseclk(mc), .ps2_mousedat(md), .ps2_mouseclk_out(mco), .ps2_mousedat_out(mdo));

    // what the controllers mark as served
    int marked = -1, wrong = 0, wrong_n[16], acks = 0;
    // (read from their in-service registers, one clock later: the bits that the acknowledge has set)
    logic [7:0] ms_r = 0, sl_r = 0; logic done_r = 0;
    wire  [7:0] ms_new = pic.pic_mas.isr & ~ms_r, sl_new = pic.pic_sla.isr & ~sl_r;
    function automatic int low(input logic [7:0] b); for (int i = 0; i < 8; i++) if (b[i]) return i; return -1; endfunction
    always @(posedge clk) begin
        ms_r <= pic.pic_mas.isr; sl_r <= pic.pic_sla.isr; done_r <= done_p;
        if (done_r) begin
            if (sl_new != 8'd0) marked = 8 + low(sl_new);
            else if (ms_new == 8'd0) marked = 100;
            else if (ms_new == 8'h04) marked = 101;
            else marked = low(ms_new);
        end
    end

    // the sources
    int nk = 0, nm = 0, gk = 0, gm = 0, bad = 0, disks = 0, snds = 0, tims = 0, spur = 0; logic [7:0] mq[$], kq[$];
    initial begin : timer  forever begin repeat (900 + r(200)) @(negedge clk); irq0 = 1; repeat (900) @(negedge clk); irq0 = 0; end end
    initial begin : sound  forever begin @(negedge clk); if (rst_n && !irq5) begin repeat (400 + r(1500)) @(negedge clk); irq5 = 1; @(negedge clk); end end end
    initial begin : disk   forever begin @(negedge clk); if (rst_n && !irq14) begin repeat (60 + r(400)) @(negedge clk); irq14 = 1; @(negedge clk); end end end
    initial begin : mouse
        wait (rst_n); repeat (2000) @(negedge clk);
        forever begin
            repeat (3000 + r(4000)) @(negedge clk);
            if (!plain && nm - gm < 24) for (int i = 0; i < 3; i++) begin mw = 8'(nm); mwe = 1; mq.push_back(8'(nm)); nm++; @(negedge clk); mwe = 0; repeat (20 + r(60)) @(negedge clk); end
        end
    end
    initial begin : keyb
        wait (rst_n); repeat (3000) @(negedge clk);
        forever begin repeat (9000 + r(9000)) @(negedge clk); if (!plain && nk - gk < 8) begin kw = 8'h85; kwe = 1; nk++; @(negedge clk); kwe = 0; end end
    end

    // the processor
    logic [7:0] st, da, vv; int got;
    task wr(input [15:0] a, input [7:0] d); io_a = a; @(negedge clk); io_wd = d; io_wr = 1; @(negedge clk); io_wr = 0; repeat (3 + r(4)) @(negedge clk); endtask
    task rd(input [15:0] a, output [7:0] d); io_a = a; @(negedge clk); io_rd = 1; @(negedge clk); io_rd = 0; d = (a[15:3] == 13'h000C) ? ps2_q : pic_q; repeat (4 + r(4)) @(negedge clk); endtask
    task ack(output [7:0] v);
        inta = 1; do @(negedge clk); while (!inta_rdy); @(negedge clk); inta = 0; repeat (1 + r(6)) @(negedge clk);
        inta = 1; do @(negedge clk); while (!inta_rdy); v = inta_d[7:0]; @(negedge clk); inta = 0; @(negedge clk);
    endtask
    int quiet = 0, last_got = 0, aux = 0;
    initial begin
        void'($value$plusargs("ends=%d", ends)); void'($value$plusargs("seed=%d", seed)); plain = $test$plusargs("plain") != 0; poll = $test$plusargs("poll") != 0; rnd = seed; void'($urandom(seed));
        repeat (20) @(negedge clk); rst_n = 1; repeat (20) @(negedge clk);
        wr(16'h20, 8'h11); wr(16'h21, 8'h50); wr(16'h21, 8'h04); wr(16'h21, 8'h01); wr(16'hA0, 8'h11); wr(16'hA1, 8'h58); wr(16'hA1, 8'h02); wr(16'hA1, 8'h01); wr(16'h21, 8'h00); wr(16'hA1, 8'h00);
        while (disks < ends) begin
            @(negedge clk);
            if (intr) begin
                @(negedge clk); repeat (r(5)) @(negedge clk);
                if (poll && r(4) == 0) begin                    // the program looks at the devices itself just before the interrupt is taken
                    if (r(2) != 0) begin rd(16'h64, st); if (st[0]) begin rd(16'h60, da); if (st[5]) begin if (mq.size() == 0 || da !== mq[0]) bad++; if (mq.size() != 0) void'(mq.pop_front()); gm++; end else begin gk++; if (da !== 8'h85) bad++; end end end
                    else if (irq14) begin irq14 = 0; disks++; end else if (irq5) begin irq5 = 0; snds++; end
                    repeat (r(4)) @(negedge clk);
                end
                ack(vv); acks++; got = (vv[7:4] == 4'h5) ? int'(vv[3:0]) : 200;
                @(negedge clk);
                if (marked < 100 && marked != got) begin
                    wrong++; if (marked >= 0) wrong_n[marked]++;
                    if (wrong <= 6) $display("%0t: the processor gets interrupt %0d, the controllers mark %0d as served", $time, got, marked);
                end
                if (marked >= 100) begin spur++; if (got != ((marked == 100) ? 7 : 15)) begin wrong++; if (wrong <= 6) $display("%0t: no request any more: the processor gets interrupt %0d, the controllers show %0d", $time, got, marked); end end
                // Windows: end of interrupt at the entry, for this very number
                if (got >= 8) begin wr(16'hA0, 8'h60 | 8'(got - 8)); wr(16'h20, 8'h62); end else if (got != 1) wr(16'h20, 8'h60 | 8'(got));
                case (got)
                    0: tims++;
                    1: begin rd(16'h64, st); wr(16'h20, 8'h61); if (st[0]) begin rd(16'h60, da); gk++; if (st[5]) aux++; if (da !== 8'h85) bad++; end end
                    5: begin repeat (20) @(negedge clk); if (irq5) snds++; irq5 = 0; end
                    12: begin rd(16'h64, st); if (st[0] && st[5]) begin rd(16'h60, da); if (mq.size() == 0 || da !== mq[0]) bad++; if (mq.size() != 0) void'(mq.pop_front()); gm++; end end
                    14: begin repeat (10 + r(20)) @(negedge clk); if (irq14) disks++; irq14 = 0; end
                    default: ;
                endcase
                repeat (r(20)) @(negedge clk);
            end
            if (gk + gm != last_got) begin last_got = gk + gm; quiet = 0; end else quiet++;
            if (quiet > 100000 && !plain) begin
                $display("%0t: STANDSTILL: keyboard and mouse dead after %0d disk interrupts, %0d acknowledges. Bytes waiting: mouse %0d, keyboard %0d. Buffer full %b, mouse byte in it %b, lines 1 and 12: %b %b",
                         $time, disks, acks, nm - gm, nk - gk, ps2.status_outputbufferfull, ps2.status_mousebufferfull, irq1, irq12);
                $display("  controllers: master irr %b isr %b, slave irr %b isr %b; served so far: timer %0d sound %0d disk %0d", pic.pic_mas.irr, pic.pic_mas.isr, pic.pic_sla.irr, pic.pic_sla.isr, tims, snds, disks);
                break;
            end
        end
        $display("acknowledges %0d (timer %0d, keyboard bytes %0d, sound %0d, mouse bytes %0d, disk %0d, without a request %0d); WRONGLY MARKED %0d; bytes wrong %0d; keys shown as mouse bytes %0d", acks, tims, gk, snds, gm, disks, spur, wrong, bad, aux);
        if (wrong != 0) begin for (int i = 0; i < 16; i++) if (wrong_n[i] != 0) $display("  interrupt %0d marked as served without being given: %0d times", i, wrong_n[i]); end
        if (wrong == 0 && bad == 0 && quiet <= 100000) $display("PASS"); else $fatal(1, "FAIL");
        $finish;
    end
    initial begin #20s; $fatal(1, "FAIL: time over"); end
endmodule
