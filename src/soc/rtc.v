/*
 * Copyright (c) 2014, Aleksander Osman
 * All rights reserved.
 * 
 * Redistribution and use in source and binary forms, with or without
 * modification, are permitted provided that the following conditions are met:
 * 
 * * Redistributions of source code must retain the above copyright notice, this
 *   list of conditions and the following disclaimer.
 * 
 * * Redistributions in binary form must reproduce the above copyright notice,
 *   this list of conditions and the following disclaimer in the documentation
 *   and/or other materials provided with the distribution.
 * 
 * THIS SOFTWARE IS PROVIDED BY THE COPYRIGHT HOLDERS AND CONTRIBUTORS "AS IS"
 * AND ANY EXPRESS OR IMPLIED WARRANTIES, INCLUDING, BUT NOT LIMITED TO, THE
 * IMPLIED WARRANTIES OF MERCHANTABILITY AND FITNESS FOR A PARTICULAR PURPOSE ARE
 * DISCLAIMED. IN NO EVENT SHALL THE COPYRIGHT HOLDER OR CONTRIBUTORS BE LIABLE
 * FOR ANY DIRECT, INDIRECT, INCIDENTAL, SPECIAL, EXEMPLARY, OR CONSEQUENTIAL
 * DAMAGES (INCLUDING, BUT NOT LIMITED TO, PROCUREMENT OF SUBSTITUTE GOODS OR
 * SERVICES; LOSS OF USE, DATA, OR PROFITS; OR BUSINESS INTERRUPTION) HOWEVER
 * CAUSED AND ON ANY THEORY OF LIABILITY, WHETHER IN CONTRACT, STRICT LIABILITY,
 * OR TORT (INCLUDING NEGLIGENCE OR OTHERWISE) ARISING IN ANY WAY OUT OF THE USE
 * OF THIS SOFTWARE, EVEN IF ADVISED OF THE POSSIBILITY OF SUCH DAMAGE.
 */

module rtc #(
	parameter [0:0] FPU_PRESENT = 1'b0
) (
	input             clk,
	input             rst_n,

	output reg        irq,

	//io slave
	input             io_address,
	input             io_read,
	output reg  [7:0] io_readdata,
	input             io_write,
	input       [7:0] io_writedata,

	input       [5:0] bootcfg,
	input       [1:0] ram_size,
	input             fpu_off,      // Dev menu: x87 off (a 486SX); CMOS reports no FPU

	//mgmt slave
	/*
	128.[26:0]: cycles in second
	129.[12:0]: cycles in 122.07031 us
	*/
	input       [7:0] mgmt_address,
	input             mgmt_write,
	input       [7:0] mgmt_writedata,

	input      [27:0] clock_rate
);

reg [27:0] clk_rate;
always @(posedge clk) clk_rate <= clock_rate;

// P2i Lab (acc1, space only, 2026-12-31): one adder: the register is the former sum less the rate, before the correction, so its sign is the
// comparison: the same pulses in the same clocks.
reg  [27:0] ce_8192hz_w = 28'h8000000;
wire        ce_8192hz = ~ce_8192hz_w[27];
reg  [27:0] rate_8192;        // (a constant)
always @(posedge clk) begin
	rate_8192 <= 28'd8192 - clock_rate;
	if (rst_n == 1'b0) ce_8192hz_w <= -clock_rate;
	else               ce_8192hz_w <= ce_8192hz_w + (ce_8192hz_w[27] ? 28'd8192 : rate_8192);
end

//------------------------------------------------------------------------------

wire rtc_clock_running = ~(crb_freeze || divider[2:1] == 2'b11);
wire rtc_update_in_progress = rtc_clock_running && (second_major <= 13'd1 || sq_run);
wire rtc_second_update = rtc_clock_running && ce_8192hz && second_major == 13'd0;

// HPS-written CMOS values the synthesized registers below are corrected
// against. Like the CMOS RAM they hold configuration, not core state: a core
// reset after the HPS wrote them must not clear them, or 2Eh/2Fh no longer
// match 10h-2Dh and Windows 95's ESDI_506 falls back to compatibility mode.
reg [7:0] mgmt_ext_mem_lsb = 8'h00;
reg [7:0] mgmt_ext_mem_msb = 8'h3C;
reg [7:0] mgmt_equipment = 8'h00;
reg [15:0] mgmt_checksum = 16'd0;

always @(posedge clk) begin
	if(mgmt_write) begin
		if(mgmt_address == 8'h17) mgmt_ext_mem_lsb <= mgmt_writedata;
		if(mgmt_address == 8'h18) mgmt_ext_mem_msb <= mgmt_writedata;
		if(mgmt_address == 8'h14) mgmt_equipment <= mgmt_writedata;
		if(mgmt_address == 8'h2E) mgmt_checksum[15:8] <= mgmt_writedata;
		if(mgmt_address == 8'h2F) mgmt_checksum[7:0] <= mgmt_writedata;
	end
end

// CMOS 17h/18h and 30h/31h report KiB above 1MB (capped at
// 65535). 34h/35h report 64KB blocks above 16MB.
reg [15:0] configured_ext_mem;
reg [15:0] configured_ext_mem_64k;
always @* begin
	case (ram_size)
	2'd0: begin configured_ext_mem = 16'h3C00; configured_ext_mem_64k = 16'h0000; end
	2'd1: begin configured_ext_mem = 16'h7C00; configured_ext_mem_64k = 16'h0100; end
	2'd2: begin configured_ext_mem = 16'hFC00; configured_ext_mem_64k = 16'h0300; end
	default: begin configured_ext_mem = 16'hFFFF; configured_ext_mem_64k = 16'h0700; end
	endcase
end
// P2i Lab (rtcram, space only, 2026-12-31): the sum is made one term a clock, all the time; it follows a change after sixteen clocks at most
reg   [2:0] ck_n = 0;
reg   [7:0] ck_d;             // the term
reg         ck_m;             //   to be subtracted
reg  [15:0] ck_acc = 0;
reg  [15:0] configured_checksum_with_equipment = 0;
always @(posedge clk) begin
	ck_n <= ck_n + 3'd1;
	case (ck_n)
		3'd0:    begin ck_d <= configured_ext_mem[7:0];         ck_m <= 1'b0; end
		3'd1:    begin ck_d <= configured_ext_mem[15:8];        ck_m <= 1'b0; end
		3'd2:    begin ck_d <= mgmt_ext_mem_lsb;                ck_m <= 1'b1; end
		3'd3:    begin ck_d <= mgmt_ext_mem_msb;                ck_m <= 1'b1; end
		3'd4:    begin ck_d <= {5'd0, 1'b1, fpu_present, 1'b0}; ck_m <= 1'b0; end
		3'd5:    begin ck_d <= {5'd0, mgmt_equipment[2:1], 1'b0}; ck_m <= 1'b1; end
		default: begin ck_d <= 8'd0;                            ck_m <= 1'b0; end
	endcase
	if (ck_n == 3'd0) begin
		ck_acc <= mgmt_checksum;
		configured_checksum_with_equipment <= ck_acc;
	end else
		ck_acc <= ck_acc + {8'd0 ^ {8{ck_m}}, ck_d ^ {8{ck_m}}} + {15'd0, ck_m};
end
// The integrated 8042 always exposes a PS/2 pointing-device port. BIOS INT
// 11h copies CMOS equipment bit 2 into the BDA, and DOS mouse drivers check
// that bit before calling the INT 15h/C2 services. Keep both synthesized
// equipment bits reflected in the checksum when absent from the HPS value.
// The FPU bit (1) follows the core, not the HPS value: with the x87 switched
// off the CPU is a 486SX, and software that trusts INT 11h must not use it.
wire fpu_present = FPU_PRESENT && !fpu_off;
wire [7:0] configured_equipment =
    {mgmt_equipment[7:3], 1'b1, fpu_present, mgmt_equipment[0]};

reg io_read_last;
always @(posedge clk) begin if(rst_n == 1'b0) io_read_last <= 1'b0; else if(io_read_last) io_read_last <= 1'b0; else io_read_last <= io_read; end 
wire io_read_valid = io_read && io_read_last == 1'b0;

//------------------------------------------------------------------------------ io read

wire [7:0] io_readdata_next =
    (io_address == 1'b0)   ? 8'hFF :
    (ram_address == 7'h0A) ? { rtc_update_in_progress, divider, periodic_rate } :
    (ram_address == 7'h0B) ? { crb_freeze, crb_int_periodic_ena, crb_int_alarm_ena, crb_int_update_ena,
                               1'b0, crb_binarymode, crb_24hour, crb_daylightsaving } :
    (ram_address == 7'h0C) ? { irq, periodic_interrupt, alarm_interrupt, update_interrupt, 4'd0 } :
    (ram_address == 7'h0D) ? 8'h80 :
    (ram_address == 7'h38) ? {2'b00, bootcfg[5:4], 4'h1} :
    (ram_address == 7'h3D) ? {2'b00, bootcfg[3:2], 2'b00, bootcfg[1:0]} :
    (ram_address == 7'h14) ? configured_equipment :
    (ram_address == 7'h17) ? configured_ext_mem[7:0] :
    (ram_address == 7'h18) ? configured_ext_mem[15:8] :
    (ram_address == 7'h2E) ? configured_checksum_with_equipment[15:8] :
    (ram_address == 7'h2F) ? configured_checksum_with_equipment[7:0] :
    (ram_address == 7'h30) ? configured_ext_mem[7:0] :
    (ram_address == 7'h31) ? configured_ext_mem[15:8] :
    (ram_address == 7'h34) ? configured_ext_mem_64k[7:0] :
    (ram_address == 7'h35) ? configured_ext_mem_64k[15:8] :
                             ram_q;

always @(posedge clk) begin
    io_readdata <= io_readdata_next;
end

//------------------------------------------------------------------------------ irq

wire interrupt_start = irq == 1'b0 && (
    (crb_int_periodic_ena && periodic_interrupt) ||
    (crb_int_alarm_ena    && alarm_interrupt) ||
    (crb_int_update_ena   && update_interrupt) );

always @(posedge clk) begin
    if(rst_n == 1'b0)                                                       irq <= 1'b0;
    else if(io_read_valid && io_address == 1'b1 && ram_address == 7'h0C)    irq <= 1'b0;
    else if(interrupt_start)                                                irq <= 1'b1;
end

//------------------------------------------------------------------------------ once per second state machine

// UIP should be high for about 244us before the RTC registers update.
// Count 8192Hz ticks so the second cadence and UIP window are independent.
reg [12:0] second_major;
always @(posedge clk) begin
    if(rst_n == 1'b0)             second_major <= 13'd8191;
    else if(~rtc_clock_running)   second_major <= 13'd8191;
    else if(ce_8192hz) begin
        if(second_major == 13'd0) second_major <= 13'd8191;
        else                      second_major <= second_major - 13'd1;
    end
end

reg update_interrupt;
always @(posedge clk) begin
    if(rst_n == 1'b0)                                                       update_interrupt <= 1'b0;
    else if(io_read_valid && io_address == 1'b1 && ram_address == 7'h0C)    update_interrupt <= 1'b0;
    else if(sq_end)                                                         update_interrupt <= 1'b1;
end

//------------------------------------------------------------------------------

// P2i Lab (rtcram, space only, 2026-12-31): the seconds ... century and the alarm times are kept in the CMOS memory (they were registers beside
// it, each with its own adder and limits). At the end of a second this sequence reads and counts them on, one after the other, through the
// memory's second port: 15 steps of two clocks. Until it is through the update-in-progress bit stays set, as in the real chip; the update and
// alarm flags come behind it.
//   step   0      1     2     3     4       5        6       7        8     9        10    11    12     13    14
//   place  month  year  week  day   second  alarm s  minute  alarm m  hour  alarm h  week  day   month  year  century
reg  [3:0] sq = 4'd0;
reg        sq_run = 1'b0;
reg        sq_ph = 1'b0;     // 0: the place is at the memory, 1: its byte stands at the output, the new one is written
reg        sq_cy;            // the field in front rolled over
reg        sq_hit;           // the alarm times so far
reg  [7:0] sq_t;             // the time behind the last count
reg        sq_feb, sq_30, sq_nolim, sq_leap, sq_apr, sq_oct, sq_sun, sq_dst3, sq_dst1;
wire [7:0] sq_v;             // the memory's output
wire       sq_stop = !rtc_clock_running || mgmt_write;       // a program or the ARM sets the clock
wire       sq_end  = sq_run && sq_ph && sq == 4'd14 && !sq_stop;

reg  [6:0] sq_a;
always @(*) case (sq)
	4'd0, 4'd12: sq_a = 7'h08;
	4'd1, 4'd13: sq_a = 7'h09;
	4'd2, 4'd10: sq_a = 7'h06;
	4'd3, 4'd11: sq_a = 7'h07;
	4'd4:        sq_a = 7'h00;
	4'd5:        sq_a = 7'h01;
	4'd6:        sq_a = 7'h02;
	4'd7:        sq_a = 7'h03;
	4'd8:        sq_a = 7'h04;
	4'd9:        sq_a = 7'h05;
	default:     sq_a = 7'h32;
endcase

wire sq_bin  = crb_binarymode;
wire sq_h12  = (sq == 4'd8) && !crb_24hour;
reg  [7:0] sq_lim;           // the field's last value
always @(*) case (sq)
	4'd4, 4'd6:   sq_lim = sq_bin ? 8'd59 : 8'h59;
	4'd8:         sq_lim = crb_24hour ? (sq_bin ? 8'd23 : 8'h23) : (sq_bin ? 8'h8C : 8'h92);
	4'd10:        sq_lim = 8'd7;
	4'd11:        sq_lim = sq_feb ? (sq_bin ? {7'd14, sq_leap} : {7'h14, sq_leap}) : sq_30 ? (sq_bin ? 8'd30 : 8'h30) : (sq_bin ? 8'd31 : 8'h31);
	4'd12:        sq_lim = sq_bin ? 8'd12 : 8'h12;
	default:      sq_lim = sq_bin ? 8'd99 : 8'h99;
endcase
wire       sq_max  = sq_v >= sq_lim && !(sq == 4'd11 && sq_nolim);
wire       sq_one  = sq == 4'd10 || sq == 4'd11 || sq == 4'd12 || sq_h12;                        // begins with 1
wire       sq_pm   = sq_h12 && (sq_bin ? sq_v[6:0] >= 7'd12 : (sq_v[6:4] == 3'd1 && sq_v[3:0] >= 4'd2));
wire       sq_ten  = !sq_bin && sq_v[3:0] >= 4'd9 && !(sq_h12 && sq_v[6:4] != 3'd0);
wire [7:0] sq_inc  = sq_ten ? {sq_v[7:4] + 4'd1, 4'd0} : sq_v + 8'd1;
wire       sq_h1   = sq == 4'd8 && sq_v == 8'd1;
wire [7:0] sq_new  = (sq_h1 && sq_dst3) ? 8'd3 : (sq_h1 && sq_dst1) ? 8'd1 : sq_max ? {7'd0, sq_one} : sq_pm ? 8'h81 : sq_inc;
wire       sq_cnt  = sq == 4'd4 || sq == 4'd6 || sq == 4'd8 || sq >= 4'd10;                      // a step that counts
wire       sq_wr   = sq_run && sq_ph && sq_cnt && sq_cy && !sq_stop;

always @(posedge clk) begin
	if (rst_n == 1'b0 || sq_stop) sq_run <= 1'b0;
	else if (rtc_second_update)   sq_run <= 1'b1;
	else if (sq_end)              sq_run <= 1'b0;
	if (!sq_run) begin
		sq     <= 4'd0;
		sq_ph  <= 1'b0;
		sq_cy  <= 1'b1;
		sq_hit <= 1'b1;
	end else begin
		sq_ph <= !sq_ph;
		if (sq_ph) begin
			sq <= sq + 4'd1;
			if (sq_cnt && sq != 4'd10) begin
				sq_cy <= sq_cy && sq_max;
				sq_t  <= sq_cy ? sq_new : sq_v;
			end
			if (sq == 4'd5 || sq == 4'd7 || sq == 4'd9) sq_hit <= sq_hit && (sq_v[7:6] == 2'b11 || sq_v == sq_t);
			if (sq == 4'd0) begin
				sq_feb   <= sq_v == 8'h02;
				sq_30    <= sq_v == 8'h04 || sq_v == 8'h06 || sq_v == 8'h09 || sq_v == (sq_bin ? 8'd11 : 8'h11);
				sq_nolim <= !sq_bin && sq_v[7:4] == 4'd0 && sq_v[3:0] >= 4'd10;               // (no month)
				sq_apr   <= sq_v == 8'h04;
				sq_oct   <= sq_v == (sq_bin ? 8'd10 : 8'h10);
			end
			if (sq == 4'd1) sq_leap <= sq_v[1:0] == {!sq_bin && sq_v[4], 1'b0};              // simplified leap year condition
			if (sq == 4'd2) sq_sun  <= sq_v == 8'd1;
			if (sq == 4'd3) begin
				sq_dst3 <= crb_daylightsaving && sq_sun && sq_apr && (sq_bin ? sq_v >= 8'd24 : (sq_v[7:4] >= 4'd2 && sq_v[3:0] >= 4'd4));
				sq_dst1 <= crb_daylightsaving && sq_sun && sq_oct && (sq_bin ? sq_v >= 8'd25 : (sq_v[7:4] >= 4'd2 && sq_v[3:0] >= 4'd5));
			end
		end
	end
end

reg alarm_interrupt;
always @(posedge clk) begin
    if(rst_n == 1'b0)                                                   alarm_interrupt <= 1'b0;
    else if(io_read_valid && io_address == 1'b1 && ram_address == 7'h0C)alarm_interrupt <= 1'b0;
    else if(sq_end && sq_hit)                                           alarm_interrupt <= 1'b1;
end

//------------------------------------------------------------------------------

/*
crb_freeze 1: no update, no alarm
*/

reg crb_freeze;
always @(posedge clk) begin
    if(mgmt_write && mgmt_address == 8'h0B)                             crb_freeze <= mgmt_writedata[7];
    else if(io_write && io_address == 1'b1 && ram_address == 7'h0B)     crb_freeze <= io_writedata[7];
end

reg crb_int_periodic_ena;
always @(posedge clk) begin
    if(mgmt_write && mgmt_address == 8'h0B)                             crb_int_periodic_ena <= mgmt_writedata[6];
    else if(io_write && io_address == 1'b1 && ram_address == 7'h0B)     crb_int_periodic_ena <= io_writedata[6];
end

reg crb_int_alarm_ena;
always @(posedge clk) begin
    if(mgmt_write && mgmt_address == 8'h0B)                             crb_int_alarm_ena <= mgmt_writedata[5];
    else if(io_write && io_address == 1'b1 && ram_address == 7'h0B)     crb_int_alarm_ena <= io_writedata[5];
end

reg crb_int_update_ena;
always @(posedge clk) begin
    if(mgmt_write && mgmt_address == 8'h0B)                             crb_int_update_ena <= ~(mgmt_writedata[7]) & mgmt_writedata[4];
    else if(io_write && io_address == 1'b1 && ram_address == 7'h0B)     crb_int_update_ena <= ~(io_writedata[7]) & io_writedata[4];
end

reg crb_binarymode;
always @(posedge clk) begin
    if(mgmt_write && mgmt_address == 8'h0B)                             crb_binarymode <= mgmt_writedata[2];
    else if(io_write && io_address == 1'b1 && ram_address == 7'h0B)     crb_binarymode <= io_writedata[2];
end

reg crb_24hour;
always @(posedge clk) begin
    if(mgmt_write && mgmt_address == 8'h0B)                             crb_24hour <= mgmt_writedata[1];
    else if(io_write && io_address == 1'b1 && ram_address == 7'h0B)     crb_24hour <= io_writedata[1];
end

reg crb_daylightsaving;
always @(posedge clk) begin
    if(mgmt_write && mgmt_address == 8'h0B)                             crb_daylightsaving <= mgmt_writedata[0];
    else if(io_write && io_address == 1'b1 && ram_address == 7'h0B)     crb_daylightsaving <= io_writedata[0]; 
end

//------------------------------------------------------------------------------

/*
divider 00x : no periodic
divider 11x : no update, no alarm
*/

reg [2:0] divider;
always @(posedge clk) begin
    if(mgmt_write && mgmt_address == 8'h0A)                             divider <= mgmt_writedata[6:4];
    else if(io_write && io_address == 1'b1 && ram_address == 7'h0A)     divider <= io_writedata[6:4];
end

reg [3:0] periodic_rate;
always @(posedge clk) begin
    if(mgmt_write && mgmt_address == 8'h0A)                             periodic_rate <= mgmt_writedata[3:0];
    else if(io_write && io_address == 1'b1 && ram_address == 7'h0A)     periodic_rate <= io_writedata[3:0];
end

wire periodic_enabled = divider[2:1] != 2'b00 && periodic_rate != 4'd0;
wire periodic_start   = periodic_enabled && (
                            (ce_8192hz && periodic_major == 13'd0) ||
                            (ce_8192hz && periodic_major == 13'd1));

wire [12:0] periodic_major_initial = {
    periodic_rate == 4'd15, periodic_rate == 4'd14, periodic_rate == 4'd13, periodic_rate == 4'd12,
    periodic_rate == 4'd11, periodic_rate == 4'd10, periodic_rate == 4'd9 || periodic_rate == 4'd2,  periodic_rate == 4'd8 || periodic_rate == 4'd1,  
    periodic_rate == 4'd7,  periodic_rate == 4'd6,  periodic_rate == 4'd5,  periodic_rate == 4'd4,
    periodic_rate == 4'd3 };

reg [12:0] periodic_major;
always @(posedge clk) begin
    if(rst_n == 1'b0)                                         periodic_major <= 13'd0;
    else if(~periodic_enabled)                                periodic_major <= 13'd0;
    else if(periodic_start)                                   periodic_major <= periodic_major_initial;
    else if(periodic_enabled && periodic_major && ce_8192hz) periodic_major <= periodic_major - 13'd1;
end

reg periodic_interrupt;
always @(posedge clk) begin
    if(rst_n == 1'b0)                                                    periodic_interrupt <= 1'b0;
    else if(io_read_valid && io_address == 1'b1 && ram_address == 7'h0C) periodic_interrupt <= 1'b0;
    else if(periodic_enabled && ce_8192hz && periodic_major == 13'd1)    periodic_interrupt <= 1'b1;
end

//------------------------------------------------------------------------------

reg [6:0] ram_address;
always @(posedge clk) begin
    if(rst_n == 1'b0)                       ram_address <= 7'd0;
    else if(io_write && io_address == 1'b0) ram_address <= io_writedata[6:0];
end

//------------------------------------------------------------------------------

wire [7:0] ram_q;

// P2i Lab (rtcram): port a: the ARM and the program, port b: the counting sequence. The century is one byte, seen at 32h and 37h.
wire       cm_arm = mgmt_write && mgmt_address[7] == 1'b0;
wire [6:0] cm_idx = (io_write && io_address == 1'b0) ? io_writedata[6:0] : ram_address;
dpram #(7, 8) rtc_ram_inst
(
	.clock     (clk),
	.address_a (cm_arm ? mgmt_address[6:0] : (cm_idx == 7'h37) ? 7'h32 : cm_idx),
	.data_a    (cm_arm ? mgmt_writedata : io_writedata),
	.wren_a    (cm_arm || (io_write && io_address == 1'b1)),
	.q_a       (ram_q),
	.address_b (sq_a),
	.data_b    (sq_new),
	.wren_b    (sq_wr),
	.q_b       (sq_v)
);


//------------------------------------------------------------------------------

endmodule
