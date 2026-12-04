`timescale 1ns/1ps

// P2i Lab (vgabyte): main_memory's VGA_WRITE state hands vga.v a byte every clock with
// VGA_BYTE_A_CLOCK (the Fast core) and every other clock without it. Two systems, main_memory +
// vga each, one of each kind, run the same pseudo-random accesses through main_memory's CPU port:
// writes of every contiguous byte-enable pattern and reads (which load the latches), in planar,
// odd/even and chain-4 modes, write modes 0-3 with rotations, functions, set/reset, map and bit
// masks. Their plane RAMs, every read's data and every write's byte count must be the same, and
// the byte-a-clock system must take fewer clocks.
module tb_vga_byte_clock;
    logic clk = 0;
    logic reset = 1;
    always #5 clk = ~clk;

    localparam int CONFIGS = 64;     // VGA register settings
    localparam int OPS     = 48;     // accesses with each
    localparam int SPAN    = 64;     // dwords of the window the accesses land in (overlaps)

    // The access list, made once, run by both systems.
    typedef struct packed {
        logic        cfg;            // apply cfg_* below (the system idle first) before this access
        logic        chain4, oddeven_off, read_mode;
        logic [3:0]  map_mask, enable_map, set_map;
        logic [1:0]  write_mode, function_sel, read_map;
        logic [2:0]  rotate;
        logic [7:0]  bit_mask;
        logic        write;
        logic [31:0] addr;
        logic [3:0]  be;
        logic [31:0] data;
    } op_t;
    op_t ops [CONFIGS * OPS];

    logic [31:0] rng = 32'h2486_0D46;
    function automatic logic [31:0] next_rand();
        rng ^= rng << 13; rng ^= rng >> 17; rng ^= rng << 5;
        return rng;
    endfunction

    // contiguous byte enables, as the CPU's bus unit sends them
    localparam logic [3:0] BE_LIST [10] = '{4'h1, 4'h2, 4'h4, 4'h8, 4'h3, 4'h6, 4'hC, 4'h7, 4'hE, 4'hF};

    initial begin
        for (int c = 0; c < CONFIGS; c++)
            for (int k = 0; k < OPS; k++) begin
                op_t o;
                logic [31:0] r;
                o = '0;
                if (k == 0) begin
                    r = next_rand();
                    o.cfg = 1'b1;
                    o.chain4 = r[0] && r[1];              // a quarter chain-4
                    o.oddeven_off = !(r[2] && r[3]);      // a quarter odd/even
                    o.read_mode = r[4] && r[5] && r[6];
                    o.map_mask = r[7] ? 4'hF : r[11:8];
                    o.write_mode = r[13:12];
                    o.function_sel = r[14] ? 2'd0 : r[16:15];
                    o.rotate = r[17] ? 3'd0 : r[20:18];
                    o.enable_map = r[21] ? 4'h0 : r[25:22];
                    o.set_map = r[29:26];
                    o.read_map = r[31:30];
                    r = next_rand();
                    o.bit_mask = r[0] ? 8'hFF : r[15:8];
                    if (c == 0) begin                     // first: plain planar, the dword path's opposite
                        o.chain4 = 1'b0; o.oddeven_off = 1'b1; o.map_mask = 4'hF; o.write_mode = 2'd0;
                        o.function_sel = 2'd0; o.rotate = 3'd0; o.enable_map = 4'h0; o.bit_mask = 8'hFF;
                    end
                end
                r = next_rand();
                o.write = (r[3:0] < 4'd11);              // about 70 % writes
                o.addr = 32'h000A_0000 + {r[13:8] % SPAN, 2'b00};
                o.be = BE_LIST[r[23:16] % 10];
                o.data = next_rand();
                ops[c * OPS + k] = o;
            end
    end

    // ---------------------------------------------------------------- the two systems
    logic [31:0] s_addr, f_addr, s_din, f_din;
    logic [3:0]  s_be, f_be;
    logic        s_valid = 0, f_valid = 0, s_write = 0, f_write = 0;
    wire         s_ready, f_ready, s_resp, f_resp, s_busy, f_busy;
    wire  [31:0] s_dout, f_dout;

    vbc_system #(.FAST(1'b0)) sys_s (.clk, .reset, .cpu_addr(s_addr), .cpu_din(s_din), .cpu_be(s_be),
        .cpu_valid(s_valid), .cpu_write(s_write), .cpu_ready(s_ready), .cpu_resp_valid(s_resp),
        .cpu_dout(s_dout), .busy(s_busy));
    vbc_system #(.FAST(1'b1)) sys_f (.clk, .reset, .cpu_addr(f_addr), .cpu_din(f_din), .cpu_be(f_be),
        .cpu_valid(f_valid), .cpu_write(f_write), .cpu_ready(f_ready), .cpu_resp_valid(f_resp),
        .cpu_dout(f_dout), .busy(f_busy));

    // The VGA registers of a system, forced as tb_vga_dword_write.sv does (the A0000-AFFFF window)
    // from its cfg variable, again at every change: Verilator takes a forced value when the force
    // runs, it does not follow the variable.
    op_t s_cfg = '0, f_cfg = '0;
`define VBC_FORCE(S, C) \
        force S.v.general_enable_ram = 1'b1; \
        force S.v.graph_system_memory = 2'd1; \
        force S.v.seq_access_chain4 = C.chain4; \
        force S.v.seq_access_odd_even_disabled = C.oddeven_off; \
        force S.v.seq_map_write_enable = C.map_mask; \
        force S.v.graph_write_mode = C.write_mode; \
        force S.v.graph_write_rotate = C.rotate; \
        force S.v.graph_write_function = C.function_sel; \
        force S.v.graph_write_enable_map = C.enable_map; \
        force S.v.graph_write_set_map = C.set_map; \
        force S.v.graph_write_mask = C.bit_mask; \
        force S.v.graph_read_map_select = C.read_map; \
        force S.v.graph_read_mode = C.read_mode;

    logic [31:0] s_reads [CONFIGS * OPS], f_reads [CONFIGS * OPS];
    int s_clocks, f_clocks, s_done = 0, f_done = 0, s_n = 0, f_n = 0;
    initial begin
        #20_000_000;
        $fatal(1, "TIMEOUT: access %0d / %0d (every other clock / every clock) of %0d; states %0d / %0d, vga_rgn %b / %b, memmode %b",
               s_n, f_n, CONFIGS * OPS, sys_s.mm.state, sys_f.mm.state, sys_s.mm.vga_rgn, sys_f.mm.vga_rgn,
               sys_s.vga_memmode);
    end

    // One driver per system (a macro: the two differ only in their signals).
`define VBC_DRIVER(P, S) \
    initial begin : drv_``P \
        int t0; \
        wait (!reset); \
        repeat (4) @(negedge clk); \
        t0 = $time; \
        for (int n = 0; n < CONFIGS * OPS; n++) begin \
            P``_n = n; \
            if (ops[n].cfg) begin \
                while (P``_busy) @(negedge clk); \
                P``_cfg = ops[n]; \
                `VBC_FORCE(S, P``_cfg) \
                repeat (2) @(negedge clk); \
            end \
            P``_addr = ops[n].addr; P``_din = ops[n].data; P``_be = ops[n].be; \
            P``_write = ops[n].write; P``_valid = 1'b1; \
            do @(negedge clk); while (!P``_ready); \
            P``_valid = 1'b0; \
            P``_reads[n] = 32'h0; \
            if (!ops[n].write) begin \
                while (!P``_resp) @(negedge clk); \
                P``_reads[n] = P``_dout; \
            end \
        end \
        while (P``_busy) @(negedge clk); \
        P``_clocks = ($time - t0) / 10; \
        P``_done = 1; \
    end

    `VBC_DRIVER(s, sys_s)
    `VBC_DRIVER(f, sys_f)

    initial begin
        int bad, nonzero, rd_nonzero;
        repeat (4) @(posedge clk);
        reset = 0;
        wait (s_done && f_done);
        bad = 0;
        nonzero = 0;
        rd_nonzero = 0;
        for (int a = 0; a < 1024; a++) begin
            logic [31:0] ws, wf;
            ws = {sys_s.v.plane_ram_3.default_ram.ram.mem[a], sys_s.v.plane_ram_2.default_ram.ram.mem[a],
                  sys_s.v.plane_ram_1.default_ram.ram.mem[a], sys_s.v.plane_ram_0.default_ram.ram.mem[a]};
            wf = {sys_f.v.plane_ram_3.default_ram.ram.mem[a], sys_f.v.plane_ram_2.default_ram.ram.mem[a],
                  sys_f.v.plane_ram_1.default_ram.ram.mem[a], sys_f.v.plane_ram_0.default_ram.ram.mem[a]};
            for (int b = 0; b < 4; b++) if (ws[8*b +: 8] != 8'h00) nonzero++;
            if (ws !== wf) begin
                if (bad < 8) $display("plane address %04x: every other clock %08x, every clock %08x", a, ws, wf);
                bad++;
            end
        end
        for (int n = 0; n < CONFIGS * OPS; n++) if (s_reads[n] != 32'h0) rd_nonzero++;
        $display("plane bytes not zero %0d of 4096, reads not zero %0d", nonzero, rd_nonzero);
        if (nonzero < 512 || rd_nonzero < 100) $fatal(1, "FAIL: the planes or the reads hold too little to compare");
        for (int n = 0; n < CONFIGS * OPS; n++)
            if (s_reads[n] !== f_reads[n]) begin
                if (bad < 16) $display("access %0d (read %08x be %h): %08x vs %08x", n, ops[n].addr, ops[n].be,
                                       s_reads[n], f_reads[n]);
                bad++;
            end
        if (sys_s.writes !== sys_f.writes) begin
            $display("plane writes: %0d vs %0d", sys_s.writes, sys_f.writes);
            bad++;
        end
        $display("accesses %0d, plane writes %0d, clocks: every other clock %0d, every clock %0d",
                 CONFIGS * OPS, sys_s.writes, s_clocks, f_clocks);
        if (bad != 0) $fatal(1, "FAIL: %0d differences between the two VGA write paces", bad);
        if (f_clocks >= s_clocks) $fatal(1, "FAIL: a byte a clock was not faster");
        $display("PASS: a byte a clock writes the same planes as a byte every other clock");
        $finish;
    end
endmodule

// main_memory + vga, connected as in system.sv (no framebuffer, no SDRAM traffic)
module vbc_system #(parameter bit FAST = 1'b0) (
    input  logic        clk,
    input  logic        reset,
    input  logic [31:0] cpu_addr,
    input  logic [31:0] cpu_din,
    input  logic [3:0]  cpu_be,
    input  logic        cpu_valid,
    input  logic        cpu_write,
    output logic        cpu_ready,
    output logic        cpu_resp_valid,
    output logic [31:0] cpu_dout,
    output logic        busy
);
    wire [127:0] cpu_line_dout; wire cpu_line_resp_valid;
    wire [31:0] mem_addr, mem_din; wire [3:0] mem_be; wire [7:0] mem_burstcount;
    wire mem_line_read, mem_valid, mem_write;
    wire [16:0] vga_address; wire [7:0] vga_readdata, vga_writedata; wire [2:0] vga_memmode;
    wire vga_read, vga_write, vga_write_dword, vga_dword_write_ok; wire [31:0] vga_writedata_dword;
    wire [5:0] vga_wr_seg, vga_rd_seg; wire vga_chain4; wire [3:0] vga_map_mask;
    wire [1:0] vga_read_plane, vga_write_mode; wire vga_wr_done, vga_busy_o;
    wire [28:0] fb_ddram_addr; wire [63:0] fb_ddram_din; wire [7:0] fb_ddram_be;
    wire fb_ddram_we, fb_ddram_rd; wire [7:0] fb_ddram_burstcnt;

    main_memory #(.VGA_BYTE_A_CLOCK(FAST)) mm (
        .clk(clk), .reset(reset),
        .cpu_addr(cpu_addr), .cpu_din(cpu_din), .cpu_dout(cpu_dout), .cpu_resp_valid(cpu_resp_valid),
        .cpu_line_dout(cpu_line_dout), .cpu_line_resp_valid(cpu_line_resp_valid),
        .cpu_be(cpu_be), .cpu_burstcount(8'd1), .cpu_line_read(1'b0), .cpu_ready(cpu_ready),
        .cpu_valid(cpu_valid), .cpu_write(cpu_write), .ram_size(2'd0),
        .mem_addr(mem_addr), .mem_din(mem_din), .mem_dout(32'd0), .mem_resp_valid(1'b0),
        .mem_line_dout(128'd0), .mem_line_resp_valid(1'b0), .mem_be(mem_be),
        .mem_burstcount(mem_burstcount), .mem_line_read(mem_line_read), .mem_ready(1'b0),
        .mem_valid(mem_valid), .mem_write(mem_write),
        .vga_address(vga_address), .vga_readdata(vga_readdata), .vga_writedata(vga_writedata),
        .vga_memmode(vga_memmode), .vga_read(vga_read), .vga_write(vga_write),
        .vga_write_dword(vga_write_dword), .vga_writedata_dword(vga_writedata_dword),
        .vga_dword_write_ok(vga_dword_write_ok), .vga_wr_seg(vga_wr_seg), .vga_rd_seg(vga_rd_seg),
        .vga_fb_en(1'b0), .vga_chain4(vga_chain4), .vga_map_mask(vga_map_mask),
        .vga_read_plane(vga_read_plane), .vga_write_mode(vga_write_mode),
        .vga_wr_done(vga_wr_done), .vga_busy_o(vga_busy_o),
        .fb_ddram_addr(fb_ddram_addr), .fb_ddram_din(fb_ddram_din), .fb_ddram_be(fb_ddram_be),
        .fb_ddram_we(fb_ddram_we), .fb_ddram_rd(fb_ddram_rd), .fb_ddram_dout(64'd0),
        .fb_ddram_dout_ready(1'b0), .fb_ddram_burstcnt(fb_ddram_burstcnt), .fb_ddram_busy(1'b0)
    );
    assign busy = vga_busy_o || cpu_valid;

    wire irq, vga_ce, vga_blank_n, vga_off, vga_horiz_sync, vga_vert_sync, vga_pal_we;
    wire [7:0] vga_r, vga_g, vga_b, vga_pal_a, io_readdata; wire [17:0] vga_pal_d;
    wire [19:0] vga_start_addr; wire [8:0] vga_width, vga_stride; wire [10:0] vga_height;
    wire [3:0] vga_flags; wire scanline_req_ready, scanline_done;
    wire [10:0] scanline_width, scanline_height; wire [31:0] scanline_native_frames;
    vga v (
        .clk_sys(clk), .rst_n(!reset), .clk_vga(clk), .clock_rate_vga(28'd25_175_000),
        .io_address(4'd0), .io_read(1'b0), .io_readdata(io_readdata), .io_write(1'b0),
        .io_writedata(8'd0), .io_b_cs(1'b0), .io_c_cs(1'b0), .io_d_cs(1'b0),
        .mem_address(vga_address), .mem_read(vga_read), .mem_readdata(vga_readdata),
        .mem_write(vga_write), .mem_writedata(vga_writedata), .mem_write_dword(vga_write_dword),
        .mem_writedata_dword(vga_writedata_dword), .mem_dword_write_ok(vga_dword_write_ok),
        .irq(irq), .vga_ce(vga_ce), .vga_f60(1'b0), .vga_memmode(vga_memmode),
        .vga_blank_n(vga_blank_n), .vga_off(vga_off), .vga_horiz_sync(vga_horiz_sync),
        .vga_vert_sync(vga_vert_sync), .vga_r(vga_r), .vga_g(vga_g), .vga_b(vga_b),
        .vga_pal_d(vga_pal_d), .vga_pal_a(vga_pal_a), .vga_pal_we(vga_pal_we),
        .vga_start_addr(vga_start_addr), .vga_wr_seg(vga_wr_seg), .vga_rd_seg(vga_rd_seg),
        .vga_width(vga_width), .vga_stride(vga_stride), .vga_height(vga_height),
        .vga_flags(vga_flags), .vga_chain4(vga_chain4), .vga_map_mask(vga_map_mask),
        .vga_read_plane(vga_read_plane), .vga_write_mode(vga_write_mode),
        .vga_lores(1'b1), .vga_border(1'b0),
        .scanline_req_valid(1'b0), .scanline_req_ready(scanline_req_ready),
        .scanline_frame_start(1'b0), .scanline_y(11'd0), .scanline_width(scanline_width),
        .scanline_height(scanline_height), .scanline_native_frames(scanline_native_frames),
        .scanline_done(scanline_done)
    );

    // plane RAM writes seen by vga.v (a byte lost or written twice changes the count)
    int writes = 0;
    always @(posedge clk) if (vga_write || vga_write_dword) writes <= writes + 1;

    initial
        for (int i = 0; i < 65536; i++) begin
            v.plane_ram_0.default_ram.ram.mem[i] = 8'h00;
            v.plane_ram_1.default_ram.ram.mem[i] = 8'h00;
            v.plane_ram_2.default_ram.ram.mem[i] = 8'h00;
            v.plane_ram_3.default_ram.ram.mem[i] = 8'h00;
        end
endmodule
