// Main memory mux - most accesses go to SDRAM, VGA accesses go to vga module.
// nand2mario, 7/2025
module main_memory #(
    parameter ENABLE_SHARED_MAILBOX = 1'b0,
    // P2i Lab (vgabyte): VGA_WRITE hands vga.v a byte every clock (1) or every other clock (0).
    // vga.v writes the plane RAMs in the clock its mem_write is high, from that clock's address
    // and data (all three registered here and changed together), and keeps no state between two
    // writes (its latches load on reads), so the bytes of a planar dword need not be a clock
    // apart: 5 clocks a dword instead of 9. The Fast core takes 1; the 486 core keeps the
    // original pace. tests/tb_vga_byte_clock.sv checks that both give the same planes.
`ifdef P2I_CORE_FAST
    parameter bit VGA_BYTE_A_CLOCK = 1'b1,
`else
    parameter bit VGA_BYTE_A_CLOCK = 1'b0,
`endif
    // P2i Lab (ramsel, timing, 2026-12-16): 1 = the request's sources come in apart (cpu_src_v,
    // cpu_src_a): each address is decoded on its own and mem_valid selects the results. The decode of
    // the selected address (cpu_addr) stood between the CPU's request registers and the SDRAM's
    // first READ command, the longest path of the memory side. Same value in every cycle ("P2I
    // RAMSEL MISMATCH"); 0: from cpu_addr, as before (the benches that drive cpu_addr alone).
    parameter bit SRC_DECODE = 1'b0
) (
    input             clk,
    input             reset,
    input      [31:0] cpu_addr,
    input      [31:0] cpu_din,
    output reg [31:0] cpu_dout,
    output            cpu_resp_valid,   // read data available (pulse)
    output    [127:0] cpu_line_dout,
    output            cpu_line_resp_valid,
    input      [3:0]  cpu_be,           // byte enable for writes, assumed consecutive 1's
    input      [7:0]  cpu_burstcount,   // burst count for reads
    input             cpu_line_read,    // complete cache-line request
    output            cpu_ready,        // accepted this cycle
    input             cpu_valid,        // request valid
    // P2i Lab (ramsel): the sources of cpu_valid and cpu_addr; at most one valid at a time
    input      [3:0]  cpu_src_v,
    input     [75:0]  cpu_src_a,        // four addresses, bits 31:13 of each
    input             cpu_write,        // 1=write, 0=read
    // P2i Lab (vpost): the request is a posted write to the video memory (z486, bus_unit.sv): nothing waits for its answer; cpu_post_ready: it is taken
    input             cpu_posted,
    output            cpu_post_ready,
    input      [1:0]  ram_size,         // 0/1/2/3 = 16/32/64/128MB

    // Memory interface - goes to SDRAM (valid/ready)
    output     [31:0] mem_addr,
    output     [31:0] mem_din,
    input      [31:0] mem_dout,
    input             mem_resp_valid,
    input     [127:0] mem_line_dout,
    input             mem_line_resp_valid,
    output     [3:0]  mem_be,
    output     [7:0]  mem_burstcount,
    output            mem_line_read,
    input             mem_ready,        // SDRAM accepted this request
    output            mem_valid,        // held until ready
    output            mem_write,        // 1=write, 0=read
    // P2i Lab (bisel, timing): mem_valid's sources (those of cpu_src_v; without SRC_DECODE all as source 0)
    output     [3:0]  mem_src_v,

    // VGA memory interface - goes to vga.v
    output reg [16:0] vga_address,
    input      [7:0]  vga_readdata,
    output reg [7:0]  vga_writedata,
    input      [2:0]  vga_memmode,
    output reg        vga_read,
    output reg        vga_write,
    // Chain-4 dword writes go to the VGA in one cycle when it allows them.
    output reg        vga_write_dword,
    output reg [31:0] vga_writedata_dword,
    input             vga_dword_write_ok,

    input      [5:0]  vga_wr_seg,
    input      [5:0]  vga_rd_seg,
    input             vga_fb_en,
    input             vga_chain4,
    input      [3:0]  vga_map_mask,
    input      [1:0]  vga_read_plane,
    input      [1:0]  vga_write_mode,

    output reg        vga_wr_done,    // pulses 1 cycle when VGA write completes
    // P2i Lab: a VGA / framebuffer access accepted and not finished yet (a planar dword
    // writes its four bytes in the 4 cycles after its acceptance, 8 without VGA_BYTE_A_CLOCK)
    output            vga_busy_o,

    // DDR3 SVGA framebuffer read/write port (used when vga_fb_en; post-boot).
    // ET4000 linear address = bank(vga_wr_seg/rd_seg)*64KB + window offset.
    output reg [28:0] fb_ddram_addr,
    output reg [63:0] fb_ddram_din,
    output reg  [7:0] fb_ddram_be,
    output            fb_ddram_we,
    output            fb_ddram_rd,
    input      [63:0] fb_ddram_dout,
    input             fb_ddram_dout_ready,
    output     [7:0]  fb_ddram_burstcnt,
    input             fb_ddram_busy
);

reg vga_busy;
assign vga_busy_o = vga_busy || vga_write || vga_write_dword;        // (vpost) or on its way to the card
reg   [1:0] vga_mask;
reg   [1:0] vga_cmp;
reg vga_dout_ready;
reg [31:0] vga_dout;
reg vga_accepted;
reg fb_read_high_dword;
reg fb_linear;              // FB access through the linear aperture (packed dwords)
// P2i Lab (svpl, 2026-12-29): THE FRAME BUFFER WITHOUT CHAIN-4: every byte of the window is a group of four
// pixels, and a 64-bit word of the DDR3 holds the groups of two neighbours. An access of the processor is all
// its bytes: those of one half of the double word take one access of the DDR3, those of both halves two, the
// lower half first. (It was one group, that of the lowest byte: a word or a double word written there left the
// other groups as they were, and one read there gave the same byte in all its places.)
reg fb_more;                // the upper half comes behind this access
reg fb_second;              // this access is that upper half's
reg fb_hi_odd;              // a read's: its last byte is the odd one (whose group the latches keep)
reg fb_hi_latch;            // a write's: its data are the latches (write mode 1)
reg  [7:0] fb_hi_be;        //   its byte enables
reg [15:0] fb_hi_din;       //   and its two bytes
wire [1:0] fb_pl_en = (|cpu_be[1:0]) ? cpu_be[1:0] : cpu_be[3:2];         // the first access: its two bytes
wire [15:0] fb_pl_d = (|cpu_be[1:0]) ? cpu_din[15:0] : cpu_din[31:16];
wire       fb_pl_two = (|cpu_be[1:0]) && (|cpu_be[3:2]);
reg shared_enabled;
reg fb_shared;
reg [7:0] shared_read_left;
wire shared_rgn = ENABLE_SHARED_MAILBOX && (cpu_addr[31:13] == 19'h67);
wire shared_unlock = cpu_write && (cpu_addr[12:0] == 13'd0) &&
                     (&cpu_be[1:0]) && (cpu_din[15:0] == 16'ha345);
// = 0xA0000-0xBFFFF (VGA: exact region depends on VGA_MODE)
wire vga_rgn = (cpu_addr[31:17] == 'h5) && ((cpu_addr[16:15] & vga_mask) == vga_cmp);
// = 0x0F800000-0x0FBFFFFF: SVGA linear framebuffer, the DDR3 framebuffer
// itself (as ao486, whose CPU address 248 MB is DDR3 0x3F800000). UniVBE
// finds it there and reports the ET4000/W32 linear aperture at 248 MB; without
// it the aperture it picks (240 MB) dropped every write. Above any RAM size.
wire lfb_rgn = (cpu_addr[31:22] == 10'h03E);

// Keep the configured guest RAM size as a real decode boundary. CMOS reports
// the same limit, but the physical SDRAM module may be larger.
function automatic ram_address_in_range(input [31:0] address, input [1:0] size);
    ram_address_in_range =
        (size == 2'd0) ? ~|address[31:24] :
        (size == 2'd1) ? ~|address[31:25] :
        (size == 2'd2) ? ~|address[31:26] :
                         ~|address[31:27];
endfunction

// P2i Lab (romlow, 2026-12-23): no second view of the BIOS at FFFC0000h any more (system.sv, the boot loader): the RAM's range is all
wire cpu_in_ram = ram_address_in_range(cpu_addr, ram_size);

// SDRAM path: pass through when not VGA region and VGA FSM is idle
assign mem_addr       = cpu_addr;
assign mem_din        = cpu_din;
assign mem_be         = cpu_be;
assign mem_burstcount = cpu_burstcount;
assign mem_line_read  = cpu_line_read;
// (ramsel) cpu_in_ram, vga_rgn and shared_rgn of one source (bits 31:13 are enough)
function automatic ram_request(input [31:13] a, input [1:0] size, input [1:0] mask, input [1:0] cmp);
    ram_request = ram_address_in_range({a, 13'd0}, size) &&
                  !((a[31:17] == 15'h5) && ((a[16:15] & mask) == cmp)) &&
                  !(ENABLE_SHARED_MAILBOX && (a == 19'h67));
endfunction
// P2i Lab (unmsel, timing only, 2026-12-17): a request to no memory at all is accepted here in its own clock. Its decode is also
// made per source: the one of the selected address stood between the data cache's request, which only selects that address,
// and the paging unit's registers, which wait for the acceptance. Check "P2I UNMSEL MISMATCH" (simulation).
function automatic ram_unmapped(input [31:13] a, input [1:0] size, input [1:0] mask, input [1:0] cmp);
    ram_unmapped = !ram_address_in_range({a, 13'd0}, size) &&
                   !((a[31:17] == 15'h5) && ((a[16:15] & mask) == cmp)) &&
                   (a[31:22] != 10'h03E) &&
                   !(ENABLE_SHARED_MAILBOX && (a == 19'h67));
endfunction
wire   cpu_unmapped_sel = cpu_valid && !vga_rgn && !lfb_rgn && !shared_rgn && !cpu_in_ram;
wire   cpu_unmapped;
wire   mem_valid_sel  = cpu_valid && !vga_rgn && !shared_rgn && !vga_busy && cpu_in_ram;
// +p2i_ramsel_break=1..4 (simulation only, broken versions for the check): source N-1 is RAM. Declared
// outside the generate block: Quartus 17 stops with an internal error on it inside.
logic [3:0] ramsel_break_sim = 4'd0;
// synthesis translate_off
initial if (!$value$plusargs("p2i_ramsel_break=%d", ramsel_break_sim)) ramsel_break_sim = 4'd0;
// synthesis translate_on
logic       unmsel_break_sim = 1'b0;     // +p2i_unmsel_break (simulation only): an unmapped request of source 0 is not seen
// synthesis translate_off
initial if ($test$plusargs("p2i_unmsel_break")) unmsel_break_sim = 1'b1;
// synthesis translate_on
generate
if (SRC_DECODE) begin : g_ramsel
    wire [3:0] src_ram = {ram_request(cpu_src_a[75:57], ram_size, vga_mask, vga_cmp) || (ramsel_break_sim == 4'd4),
                          ram_request(cpu_src_a[56:38], ram_size, vga_mask, vga_cmp) || (ramsel_break_sim == 4'd3),
                          ram_request(cpu_src_a[37:19], ram_size, vga_mask, vga_cmp) || (ramsel_break_sim == 4'd2),
                          ram_request(cpu_src_a[18:0],  ram_size, vga_mask, vga_cmp) || (ramsel_break_sim == 4'd1)};
    assign mem_valid = |(cpu_src_v & src_ram) && !vga_busy;
    assign mem_src_v = cpu_src_v & src_ram & {4{!vga_busy}};                                          // (bisel)
    wire [3:0] src_unm = {ram_unmapped(cpu_src_a[75:57], ram_size, vga_mask, vga_cmp),               // (unmsel)
                          ram_unmapped(cpu_src_a[56:38], ram_size, vga_mask, vga_cmp),
                          ram_unmapped(cpu_src_a[37:19], ram_size, vga_mask, vga_cmp),
                          ram_unmapped(cpu_src_a[18:0],  ram_size, vga_mask, vga_cmp) && !unmsel_break_sim};
    assign cpu_unmapped = |(cpu_src_v & src_unm);
    // synthesis translate_off
    always @(posedge clk)
        if (!reset && (mem_valid !== mem_valid_sel))
            $fatal(1, "P2I RAMSEL MISMATCH: request %b from the sources (%b, RAM %b), %b from the bus (address %08x)",
                   mem_valid, cpu_src_v, src_ram, mem_valid_sel, cpu_addr);
    always @(posedge clk)
        if (!reset && (cpu_unmapped !== cpu_unmapped_sel))
            $fatal(1, "P2I UNMSEL MISMATCH: unmapped %b from the sources (%b, %b), %b from the bus (address %08x)",
                   cpu_unmapped, cpu_src_v, src_unm, cpu_unmapped_sel, cpu_addr);
    // synthesis translate_on
end else begin : g_addrsel
    assign mem_valid = mem_valid_sel;
    assign mem_src_v = {3'b000, mem_valid_sel};
    assign cpu_unmapped = cpu_unmapped_sel;
end
endgenerate
assign mem_write      = cpu_write;

// CPU acceptance: either SDRAM accepted or VGA accepted
assign cpu_ready      = mem_ready | vga_accepted |
                        (cpu_unmapped && (state == IDLE));                                         // (unmsel)
assign cpu_resp_valid = mem_resp_valid | vga_dout_ready;
assign cpu_dout       = vga_dout_ready ? vga_dout : mem_dout;
assign cpu_line_dout = mem_line_dout;
assign cpu_line_resp_valid = mem_line_resp_valid;

logic [2:0] state;
localparam IDLE = 0;
localparam VGA_READ = 1;
localparam VGA_WRITE = 2;
localparam FB_WRITE = 3;
localparam FB_READ  = 4;   // issue DDR3 read
localparam FB_READ_WAIT = 5;   // await read data
localparam UNMAPPED_READ = 6;
localparam SHARED_DROP = 7;

// P2i Lab (vpost, the Fast core, 2026-12-29): A POSTED VIDEO WRITE THAT THE CARD TAKES IN ONE CLOCK IS TAKEN IN THE CLOCK IN WHICH IT IS SEEN: a byte in every
// mode, a double word where the card writes its four planes at once (vga_dword_write_ok). The card gets it a clock later, as before, and this state
// machine is ready for the next one then. (Each stood here for a clock, waited a second one for its acceptance and left the bus empty for a third.) Everything
// else, the bytes of a word or of a planar double word, the frame buffer in the DDR3, goes the former way; its acceptance (vga_accepted) ends the
// posted request too, and the next one follows without an empty clock. The window's test takes the address of source 0, where posted writes stand.
// +p2i_vpostm_break=N (simulation only, broken versions for tb_vga_post.sv): 1, a word is taken like a byte; 2, the window is not looked at; 3, the frame buffer is not.
logic [1:0] vpostm_break_sim = 2'd0;
// synthesis translate_off
initial if (!$value$plusargs("p2i_vpostm_break=%d", vpostm_break_sim)) vpostm_break_sim = 2'd0;
// synthesis translate_on
wire post_win = (((SRC_DECODE ? cpu_src_a[3:2] : cpu_addr[16:15]) & vga_mask) == vga_cmp) || (vpostm_break_sim == 2'd2);
wire post_one = (cpu_be == 4'b0001) || (cpu_be == 4'b0010) || (cpu_be == 4'b0100) || (cpu_be == 4'b1000) || ((vpostm_break_sim == 2'd1) && (cpu_be == 4'b0011));
wire post_dw  = vga_dword_write_ok && (&cpu_be);
wire post_now = cpu_posted && (state == IDLE) && (!vga_fb_en || (vpostm_break_sim == 2'd3)) && post_win && (post_dw || post_one);
assign cpu_post_ready = vga_accepted || post_now;
// synthesis translate_off
always @(posedge clk) if (!reset) begin
    if (cpu_posted && !(cpu_valid && cpu_write && (cpu_addr[31:17] == 15'h5)))
        $fatal(1, "P2I VPOSTM MISMATCH: a posted write that is none: valid %b write %b at %08x", cpu_valid, cpu_write, cpu_addr);
    if (post_now && !vga_rgn && (vpostm_break_sim == 2'd0))
        $fatal(1, "P2I VPOSTM MISMATCH: a posted write at %08x is taken for the card, the window is not there", cpu_addr);
end
// synthesis translate_on

// DDR3 framebuffer write: assert WE while in FB_WRITE; accepted when ~busy.
assign fb_ddram_we       = (state == FB_WRITE);
// Avalon-MM requires a master to HOLD read asserted until the slave reports
// !waitrequest in the SAME cycle. Sampling !busy and pulsing rd one cycle
// later silently loses the request whenever DDR3 goes busy in between (refresh,
// the HPS scaler fetching this very framebuffer), and FB_READ_WAIT then waits
// forever - which stalls every later CPU access because mem_valid is gated on
// !vga_busy. Drive rd combinationally from the state, exactly like fb_ddram_we.
assign fb_ddram_rd       = (state == FB_READ);
assign fb_ddram_burstcnt = 8'd1;
// P2i Lab (svpl): the selected plane of the two groups that the DDR3 gives
wire [15:0] fb_plane_bytes = (vga_read_plane == 2'd0) ? {fb_ddram_dout[39:32], fb_ddram_dout[7:0]} :
                             (vga_read_plane == 2'd1) ? {fb_ddram_dout[47:40], fb_ddram_dout[15:8]} :
                             (vga_read_plane == 2'd2) ? {fb_ddram_dout[55:48], fb_ddram_dout[23:16]} :
                                                        {fb_ddram_dout[63:56], fb_ddram_dout[31:24]};
// SVGA framebuffer base in DDR3 = byte 0x3F80_0000 = {4'h3,6'b111110,22'h0},
// matching FB_BASE = {4'h3,6'b111110,vga_start_addr,2'b00} in z486_mister.sv.
// Chain-4 exposes packed bytes. In planar mode each aperture byte addresses a
// four-pixel group; the request byte enable selects the aligned dword lane.
function automatic [31:0] framebuffer_byte_address(input [5:0] bank);
    framebuffer_byte_address = 32'h3F80_0000 |
        (vga_chain4 ? {10'b0, bank, cpu_addr[15:0]} :
         {8'b0, bank, cpu_addr[15:2],
          cpu_be[0] ? 2'd0 : cpu_be[1] ? 2'd1 : cpu_be[2] ? 2'd2 : 2'd3, 2'b00});
endfunction

reg   [3:0] vga_be;
reg   [2:0] vga_bcnt;
reg   [31:0] vga_data;
reg   [1:0] vga_bank;

always @(posedge clk) begin
    if (reset) begin
        shared_enabled <= 0;
        fb_shared <= 0;
        shared_read_left <= 0;
        state <= IDLE;
        vga_busy <= 0;
        vga_dout_ready <= 0;
        vga_dout <= 0;
        vga_accepted <= 0;
        fb_ddram_addr <= 0;
        fb_ddram_din <= 0;
        fb_ddram_be <= 0;
        fb_read_high_dword <= 0;
        fb_linear <= 0;
        fb_more <= 0;
        fb_second <= 0;
    end else begin
        vga_read <= 0;
        vga_write <= 0;
        vga_write_dword <= 0;
        vga_dout_ready <= 0;
        vga_wr_done <= 0;
        vga_accepted <= 0;
        case (state)
            IDLE: begin
                // set up vga access to point to 1st enabled byte
                if (!vga_fb_en) begin
                    vga_address[16:2] <= cpu_addr[16:2];
                    if (cpu_be[0]) begin
                        vga_address[1:0] <= 0;
                        vga_writedata <= cpu_din[7:0];
                        vga_be <= cpu_be[3:1];      // 3 bytes remaining
                        vga_bcnt <= 3;
                        vga_data <= cpu_din[31:8];  // remaining data
                    end else if (cpu_be[1]) begin
                        vga_address[1:0] <= 1;
                        vga_writedata <= cpu_din[15:8];
                        vga_be <= cpu_be[3:2];    // 2 bytes remaining
                        vga_bcnt <= 2;
                        vga_data <= cpu_din[31:16];
                    end else if (cpu_be[2]) begin
                        vga_address[1:0] <= 2;
                        vga_writedata <= cpu_din[23:16];
                        vga_be <= cpu_be[3:3];
                        vga_bcnt <= 1;
                        vga_data <= cpu_din[31:24];
                    end else begin
                        vga_address[1:0] <= 3;
                        vga_writedata <= cpu_din[31:24];
                        vga_be <= 0;
                        vga_bcnt <= 0;
                        vga_data <= 0;
                    end
                end

                // P2i Lab (fbdin, space only, 2026-12-31): the data word follows the request all the time, a packed one on both halves; the byte
                // enables say which bytes count
                fb_ddram_din <= (shared_rgn || lfb_rgn || vga_chain4) ? {2{cpu_din}} : (vga_write_mode == 2'd1) ? {2{vga_data}} :
                                {{4{fb_pl_d[15:8]}}, {4{fb_pl_d[7:0]}}};

                fb_shared <= 0;
                fb_more <= 0;
                fb_second <= 0;
                if (cpu_valid && shared_rgn) begin
                    vga_accepted <= 1;
                    vga_busy <= 1;
                    fb_linear <= 1; // Mailbox bytes are packed, never VGA planes.
                    if (!shared_enabled && !shared_unlock) begin
                        // Keep the reserved UMA hole read-only until the stock
                        // driver's activation write, as on ao486.
                        if (cpu_write) state <= SHARED_DROP;
                        else begin
                            vga_bcnt <= cpu_burstcount == 0 ? 3'd1 : cpu_burstcount[2:0];
                            state <= UNMAPPED_READ;
                        end
                    end else begin
                        shared_enabled <= 1;
                        fb_shared <= 1;
                        fb_ddram_addr <= (32'h3000_0000 | cpu_addr) >> 3;
                        if (cpu_write) begin
                            state <= FB_WRITE;
                            fb_ddram_be <= cpu_addr[2] ? {cpu_be, 4'd0} : {4'd0, cpu_be};
                        end else begin
                            state <= FB_READ;
                            fb_read_high_dword <= cpu_addr[2];
                            shared_read_left <= cpu_burstcount == 0 ? 8'd1 : cpu_burstcount;
                        end
                    end
                end else if (cpu_valid && !cpu_write && !vga_rgn && !lfb_rgn &&
                    !cpu_in_ram) begin
                    vga_busy <= 1;
                    vga_bcnt <= cpu_burstcount == 0 ? 3'd1 : cpu_burstcount[2:0];
                    state <= UNMAPPED_READ;
                end else if (cpu_valid && (vga_rgn || lfb_rgn) && !cpu_write &&
                             cpu_burstcount > 8'd1) begin
                    // A burst into the VGA window is an instruction-cache line
                    // fill (data accesses there are single direct cycles),
                    // usually a wrong-path prefetch. Complete it with all ones
                    // like an unmapped read: one VGA_READ beat would leave the
                    // fill waiting forever, and real VGA reads would load the
                    // plane latches.
                    vga_accepted <= 1;
                    vga_busy <= 1;
                    vga_bcnt <= cpu_burstcount[2:0];
                    state <= UNMAPPED_READ;
                end else if (cpu_valid && lfb_rgn) begin
                    // Linear framebuffer: one dword of the packed DDR3 image.
                    vga_accepted <= 1;
                    vga_busy <= 1;
                    fb_linear <= 1;
                    fb_ddram_addr <= (32'h3F80_0000 | {10'b0, cpu_addr[21:0]}) >> 3;
                    if (cpu_write) begin
                        state <= FB_WRITE;
                        fb_ddram_be  <= cpu_addr[2] ? {cpu_be, 4'b0}   : {4'b0,  cpu_be};
                    end else begin
                        state <= FB_READ;
                        fb_read_high_dword <= cpu_addr[2];
                    end
                end else if (post_now) begin                                    // P2i Lab (vpost): taken, and ready for the next one
                    vga_wr_done <= 1;
                    vga_write_dword <= post_dw;
                    vga_write <= !post_dw;
                    if (post_dw) vga_writedata_dword <= cpu_din;
                end else if (cpu_valid && vga_rgn) begin
                    vga_accepted <= 1;
                    vga_busy <= 1;
                    fb_linear <= 0;
                    if (!cpu_write) begin
                        if (vga_fb_en) begin
                            // SVGA: read back from the DDR3 framebuffer (banked by vga_rd_seg)
                            state <= FB_READ;
                            if (vga_chain4) begin
                                fb_ddram_addr <= framebuffer_byte_address(vga_rd_seg) >> 3;
                                fb_read_high_dword <= cpu_addr[2];
                            end else begin
                                fb_ddram_addr <= framebuffer_byte_address(vga_rd_seg) >> 3;
                                fb_read_high_dword <= fb_pl_en[1];
                                fb_more <= fb_pl_two;                       // P2i Lab (svpl)
                                fb_hi_odd <= cpu_be[3];
                            end
                        end else begin
                            state <= VGA_READ;
                            vga_read <= 1;
                        end
                    end else if (vga_fb_en) begin
                        // SVGA: write into the DDR3 linear framebuffer (banked by vga_wr_seg)
                        state <= FB_WRITE;
                        if (vga_chain4) begin
                            fb_ddram_addr <= framebuffer_byte_address(vga_wr_seg) >> 3;
                            fb_ddram_be   <= cpu_addr[2] ? {cpu_be, 4'b0}   : {4'b0,  cpu_be};
                        end else begin
                            fb_ddram_addr <= framebuffer_byte_address(vga_wr_seg) >> 3;
                            // P2i Lab (svpl): each byte its group of pixels, through the map mask
                            fb_ddram_be  <= {{4{fb_pl_en[1]}} & vga_map_mask, {4{fb_pl_en[0]}} & vga_map_mask};
                            fb_more      <= fb_pl_two;
                            fb_hi_be     <= {{4{cpu_be[3]}} & vga_map_mask, {4{cpu_be[2]}} & vga_map_mask};
                            fb_hi_din    <= cpu_din[31:16];
                            fb_hi_latch  <= (vga_write_mode == 2'd1);
                        end
                    end else if (vga_dword_write_ok && (cpu_be == 4'hF)) begin
                        // All four bytes at once; VGA_WRITE then completes
                        // with no byte left.
                        state <= VGA_WRITE;
                        vga_write_dword <= 1;
                        vga_writedata_dword <= cpu_din;
                        vga_be <= 4'd0;
                    end else begin
                        state <= VGA_WRITE;
                        vga_write <= 1;
                    end
                end
            end
            FB_WRITE:
                if (!fb_ddram_busy && fb_more) begin        // P2i Lab (svpl): the upper half
                    fb_more <= 0;
                    fb_ddram_addr[0] <= 1'b1;
                    fb_ddram_be <= fb_hi_be;
                    if (!fb_hi_latch) fb_ddram_din <= {{4{fb_hi_din[15:8]}}, {4{fb_hi_din[7:0]}}};
                end else if (!fb_ddram_busy) begin   // DDR3 accepted the write
                    vga_wr_done <= 1;
                    state <= IDLE;
                    vga_busy <= 0;
                end
            FB_READ:
                // fb_ddram_rd is held for the whole of this state; DDR3 has
                // accepted the read in the first cycle it reports !busy.
                if (!fb_ddram_busy) state <= FB_READ_WAIT;
            FB_READ_WAIT:
                if (fb_ddram_dout_ready) begin
                    if (!vga_chain4 && !fb_linear) begin
                        // VGA reads load all four plane latches and return the
                        // selected plane of each byte (svpl: a lane its own byte).
                        vga_data <= fb_read_high_dword ?
                                      fb_ddram_dout[63:32] : fb_ddram_dout[31:0];
                        vga_dout[31:16] <= fb_plane_bytes;
                        if (!fb_second) vga_dout[15:0] <= fb_plane_bytes;
                    end else begin
                        // CPU dword = high/low half of the 64-bit DDR3 word it addressed
                        vga_dout <= fb_read_high_dword ?
                                      fb_ddram_dout[63:32] : fb_ddram_dout[31:0];
                    end
                    vga_dout_ready <= !fb_more;
                    if (fb_more) begin                                      // P2i Lab (svpl): the upper half
                        fb_more <= 0;
                        fb_second <= 1;
                        fb_ddram_addr[0] <= 1'b1;
                        fb_read_high_dword <= fb_hi_odd;
                        state <= FB_READ;
                    end else if (fb_shared && shared_read_left > 1) begin
                        // I-cache line reads still need every dword response,
                        // even though the shared line is never installed.
                        shared_read_left <= shared_read_left - 1'b1;
                        fb_ddram_addr <= fb_ddram_addr + {28'd0, fb_read_high_dword};
                        fb_read_high_dword <= !fb_read_high_dword;
                        state <= FB_READ;
                    end else begin
                        state <= IDLE;
                        vga_busy <= 0;
                    end
                end
            UNMAPPED_READ: begin
                vga_dout <= 32'hFFFF_FFFF;
                vga_dout_ready <= 1;
                if (vga_bcnt <= 1) begin
                    vga_bcnt <= 0;
                    state <= IDLE;
                    vga_busy <= 0;
                end else begin
                    vga_bcnt <= vga_bcnt - 1'd1;
                end
            end
            SHARED_DROP: begin
                state <= IDLE;
                vga_busy <= 0;
            end
            VGA_READ:
                if (!vga_read) begin
                    vga_read <= vga_be[0];
                    vga_be <= vga_be[3:1];
                    vga_bcnt <= vga_bcnt - 1;
                    vga_address[1:0] <= vga_address[1:0] + 2'd1;
                    vga_dout <= {vga_readdata, vga_dout[31:8]};
                    if (vga_bcnt == 0) begin    // read vga_bcnt times so cpu_dout is shifted correctly
                        vga_dout_ready <= 1;
                        state <= IDLE;
                        vga_busy <= 0;
                    end
                end
            VGA_WRITE: begin
                // P2i Lab (vgabyte): a byte a clock with VGA_BYTE_A_CLOCK (the Fast core).
                if (VGA_BYTE_A_CLOCK || !vga_write) begin
                    vga_write <= vga_be[0];
                    vga_be <= vga_be[3:1];
                    vga_address[1:0] <= vga_address[1:0] + 2'd1;
                    vga_writedata <= vga_data[7:0];
                    vga_data <= {8'h00, vga_data[31:8]};
                    if (VGA_BYTE_A_CLOCK ? (vga_be[3:1] == 3'd0) : !vga_be) begin       // (vpost) with its last byte, not a clock behind it
                        state <= IDLE;
                        vga_busy <= 0;
                        vga_wr_done <= 1;
                    end
                end
            end
            default: ;
        endcase
    end
end

always @(posedge clk) begin
	case (vga_memmode)
		3'b100:		// 128K
			begin
				vga_mask <= 2'b00;
				vga_cmp  <= 2'b00;
			end

		3'b101:		// lower 64K
			begin
				vga_mask <= 2'b10;
				vga_cmp  <= 2'b00;
			end

		3'b110:		// 3rd 32K
			begin
				vga_mask <= 2'b11;
				vga_cmp  <= 2'b10;
			end

		3'b111:		// top 32K
			begin
				vga_mask <= 2'b11;
				vga_cmp  <= 2'b11;
			end

		default :	// disable VGA RAM
			begin
				vga_mask <= 2'b00;
				vga_cmp  <= 2'b11;
			end
	endcase
end

endmodule
