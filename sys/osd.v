// A simple OSD implementation. Can be hooked up between a cores
// VGA output and the physical VGA pins

module osd
(
	input         clk_sys,
	input         io_osd,
	input         io_strobe,
	input  [15:0] io_din,

	input         clk_video,
	input  [23:0] din,
	input         de_in,
	input         vs_in,
	input         hs_in,
	output [23:0] dout,
	output reg    de_out,
	output reg    vs_out,
	output reg    hs_out,

	output reg    osd_status
);

parameter  OSD_COLOR    =  3'd4;

localparam OSD_WIDTH    = 12'd256;
localparam OSD_HEIGHT   = 12'd64;

`ifdef OSD_HEADER
localparam OSD_HDR      = 12'd24;
`else
localparam OSD_HDR      = 12'd0;
`endif

reg        osd_enable;
(* ramstyle="no_rw_check" *) reg  [7:0] osd_buffer[OSD_HDR ? (4096+1024) : 4096];

reg        info = 0;
reg  [8:0] infoh;
reg  [8:0] infow;
reg [21:0] infox;
reg [21:0] infoy;
reg [21:0] osd_h;
reg [21:0] osd_t;
reg [21:0] osd_w;

reg  [1:0] rot = 0;

always@(posedge clk_sys) begin
	reg [12:0] bcnt;
	reg  [7:0] cmd;
	reg        has_cmd;
	reg        old_strobe;
	reg        highres = 0;

	osd_t <= rot[0] ? OSD_WIDTH : (OSD_HEIGHT<<1);
	osd_h <= rot[0] ? (info ? infow : OSD_WIDTH) : info ? infoh : (OSD_HEIGHT<<highres);
	osd_w <= rot[0] ? (info ? infoh : (OSD_HEIGHT<<highres)) : (info ? infow : OSD_WIDTH);

	old_strobe <= io_strobe;

	if(~io_osd) begin
		bcnt <= 0;
		has_cmd <= 0;
		cmd <= 0;
		if(cmd[7:4] == 4) osd_enable <= cmd[0];
	end else begin
		if(~old_strobe & io_strobe) begin
			if(!has_cmd) begin
				has_cmd <= 1;
				cmd <= io_din[7:0];
				// command 0x40: OSDCMDENABLE, OSDCMDDISABLE
				if(io_din[7:4] == 4) begin
					if(!io_din[0]) {osd_status,highres} <= 0;
					else {osd_status,info} <= {~io_din[2] & ~io_din[3],io_din[2]};
					bcnt  <= 0;
				end
				// command 0x20: OSDCMDWRITE
				if(io_din[7:5] == 'b001) begin
					if(io_din[3]) highres <= 1;
					bcnt <= {io_din[4:0], 8'h00};
				end
			end else begin
				// command 0x40: OSDCMDENABLE, OSDCMDDISABLE
				if(cmd[7:4] == 4) begin
					if(bcnt == 0) infox <= io_din[11:0];
					if(bcnt == 1) infoy <= io_din[11:0];
					if(bcnt == 2) infow <= {io_din[5:0], 3'b000};
					if(bcnt == 3) infoh <= {io_din[5:0], 3'b000};
					if(bcnt == 4) rot   <= io_din[1:0];
				end

				// command 0x20: OSDCMDWRITE
				if(cmd[7:5] == 'b001) osd_buffer[bcnt] <= io_din[7:0];

				bcnt <= bcnt + 1'd1;
			end
		end
	end
end

// P2i Lab (osdsum, space only, 2026-12-23): THE SAME MENU WITH ONE ADDER. The first line of the menu came from six subtractions of 22 bits and as
// many shifts of the box's place, side by side, and the counters had 22 to 24 bits. One adder of 16 bits now makes the sum of the one case
// in use, a step a pixel, again and again; the last whole one is taken at the start of the next picture. The counters hold what a picture can
// need and stop where they could run over. All outputs are the same in every clock (compared in simulation, menu and box, all rotations,
// commands anywhere in the picture and in the blanking), but for a command of the ARM in the last few pixels before a picture: as if some pixels later.
// pixel enable: the picture's width in clocks / 512 (/ 256 turned): 13 bits hold 8191 clocks
(* direct_enable *) reg ce_pix;
always @(posedge clk_video) begin
	reg [12:0] cnt = 0;
	reg  [4:0] pixsz, pixcnt;
	reg deD;
	reg [12:0] w;

	cnt <= cnt + 1'd1;
	deD <= de_in;

	pixcnt <= pixcnt + 1'd1;
	if(pixcnt == pixsz) pixcnt <= 0;
	ce_pix <= !pixcnt;

	if(~deD && de_in) cnt <= 0;

	if(deD && ~de_in) begin
		w = cnt + 1'b1;
		pixsz  <= rot[0] ? ((|w[12:9]) ? w[12:8] - 5'd1 : 5'd0) : ((|w[12:10]) ? {1'b0, w[12:9]} - 5'd1 : 5'd0);
		pixcnt <= 0;
	end
end

reg  [2:0] osd_de;
reg        osd_pixel;
reg [11:0] v_cnt;
reg        v_cnt_h, v_cnt_1, v_cnt_2, v_cnt_3, v_cnt_4;

wire [8:0] osd_h_hdr = (info || rot) ? osd_h[8:0] : (osd_h[8:0] + OSD_HDR[8:0]);

// which of the six cases: h (half), 1, 2, 3, 4, 5 lines of the picture for one of the menu
wire c_h = v_cnt_h;
wire c_1 = v_cnt_1 | (rot[0] & v_cnt_2);
wire c_2 = rot[0] ? v_cnt_3 : v_cnt_2;
wire c_3 = rot[0] ? v_cnt_4 : v_cnt_3;
wire c_4 = rot[0] | v_cnt_4;
wire [2:0] m = c_h ? 3'd0 : c_1 ? 3'd1 : c_2 ? 3'd2 : c_3 ? 3'd3 : c_4 ? 3'd4 : 3'd5;

// the first line of the menu, one addition per pixel, again and again (a command of the ARM can come in the blanking between two pictures too);
// v_top holds the last whole sum: the picture's lines less 2m times half the menu's height, or m times the box's place
reg [15:0] v_sum, v_top;
reg  [3:0] v_n;
always @(posedge clk_video) if(ce_pix) begin
	v_cnt_h <= v_cnt <= osd_t[11:0];
	v_cnt_1 <= v_cnt < 320;
	v_cnt_2 <= v_cnt < 640;
	v_cnt_3 <= v_cnt < 960;
	v_cnt_4 <= v_cnt < 1280;
	if(|v_n) begin
		v_sum <= info ? v_sum + {4'd0, rot[0] ? infox[11:0] : infoy[11:0]} : v_sum - {8'd0, osd_h_hdr[8:1]};
		v_n   <= v_n - 1'd1;
	end
	else begin
		v_top <= v_sum;
		v_sum <= info ? 16'd0 : {4'd0, v_cnt};
		v_n   <= info ? ((m == 0) ? 4'd1 : {1'b0, m}) : ((m == 0) ? 4'd1 : {m, 1'b0});
	end
end

always @(posedge clk_video) begin
	reg        deD;
	reg  [2:0] osd_div;
	reg  [2:0] multiscan;
	reg  [7:0] osd_byte; 
	reg [14:0] h_cnt;
	reg [11:0] dsp_width;
	reg [11:0] osd_vcnt;
	reg [15:0] h_osd_start;
	reg [15:0] v_osd_start;
	reg [10:0] osd_hcnt;          // bit 10 stays set: beyond every width
	reg  [9:0] osd_hcnt2;
	reg        osd_de1,osd_de2;
	reg  [1:0] osd_en;
	reg        f1;
	reg        half;
	reg        new_frame;
	reg [12:0] diff;

	if(ce_pix) begin

		// P2i Lab (timing): h_cnt > 4 * dsp_width, the blanking between two pictures, worked out a pixel ahead: the
		// comparison stood before f1, multiscan and osd_en at the rising edge of de. Same value there: h_cnt has only
		// counted since the edge before, and dsp_width was set at the falling edge.
		new_frame <= (h_cnt >= {1'b0, dsp_width, 2'b00});

		deD <= de_in;
		if(~&h_cnt) h_cnt <= h_cnt + 1'd1;

		osd_hcnt  <= {osd_hcnt[10] | (&osd_hcnt[9:0]), osd_hcnt[9:0] + 1'd1};
		if(~&osd_hcnt2) osd_hcnt2 <= osd_hcnt2 + 1'd1;

		if ({1'b0, h_cnt} == h_osd_start) begin
			osd_de[0] <= osd_en[1] && osd_h[8:0] && (
		                  osd_vcnt[11] ? (osd_vcnt[7] && (osd_vcnt[6:0] >= 4) && (osd_vcnt[6:0] < 19)) :
								(info && (rot == 3)) ? !osd_vcnt[11:8] :
			               (osd_vcnt < {3'd0, osd_h[8:0]})
								);
			osd_hcnt <= 0;
			osd_hcnt2 <= 0;
			if(info && rot == 1) osd_hcnt2 <= 10'd128 - {1'b0, infoh};
		end
		if ({1'b0, osd_hcnt[9:0]} + 11'd1 == {2'b00, osd_w[8:0]} && !osd_hcnt[10]) osd_de[0] <= 0;

		// falling edge of de
		if(!de_in && deD) dsp_width <= h_cnt[11:0];

		// rising edge of de
		if(de_in && !deD) begin
			h_cnt <= 0;
			v_cnt <= v_cnt + 1'd1;
			diff = {1'b0, dsp_width} - {4'd0, osd_w[8:0]};
			h_osd_start <= info ? {4'd0, rot[0] ? infoy[11:0] : infox[11:0]} : ({diff[12], 3'b000, diff[12:1]} - 16'd2);

			if(new_frame) begin
				v_cnt <= 1;
				f1 <= ~f1; // skip every other frame for interlace compatibility.
				if(~f1) begin

					osd_en <= (osd_en << 1) | osd_enable;
					if(~osd_enable) osd_en <= 0;

					half <= (m == 0);
					multiscan <= (m == 0) ? 3'd0 : m - 3'd1;
					v_osd_start <= info ? v_top : {v_top[15], v_top[15:1]};
				end
			end

			osd_div <= osd_div + 1'd1;
			if(osd_div == multiscan) begin
				osd_div <= 0;
				if(~osd_vcnt[10]) osd_vcnt <= osd_vcnt + 1'd1 + half;
				if(osd_vcnt == 'b100010011111 && ~info) osd_vcnt <= 0;
			end
			if(v_osd_start == {4'd0, v_cnt}) begin
				{osd_div,osd_vcnt} <= 0;
				if(info && rot == 3) osd_vcnt <= 12'd256 - {3'd0, infow};
				else if(OSD_HDR && !rot) osd_vcnt <= {~info, 3'b000, ~info, 7'b0000000};
			end
		end

		osd_byte  <= osd_buffer[rot[0] ? ({osd_hcnt2[6:3], osd_vcnt[7:0]} ^ { {4{~rot[1]}}, {8{rot[1]}} }) : {osd_vcnt[7:3], osd_hcnt[7:0]}];
		osd_pixel <= osd_byte[rot[0] ? ((osd_hcnt2[2:0]-1'd1) ^ {3{~rot[1]}}) : osd_vcnt[2:0]];
		osd_de[2:1] <= osd_de[1:0];
	end
end

// P2i Lab (timing): the delay line stays in registers: Quartus put it in a memory block, whose output is 2 ns late at the
// HDMI clock (148.5 MHz), whatever reads it.
(* altera_attribute = "-name AUTO_SHIFT_REGISTER_RECOGNITION OFF" *) reg [23:0] rdout;
assign dout = rdout;

always @(posedge clk_video) begin
	reg [23:0] ordout1, nrdout1;
	(* altera_attribute = "-name AUTO_SHIFT_REGISTER_RECOGNITION OFF" *) reg [23:0] rdout2, rdout3;
	(* altera_attribute = "-name AUTO_SHIFT_REGISTER_RECOGNITION OFF" *) reg de1,de2,de3;
	reg osd_mux;
	(* altera_attribute = "-name AUTO_SHIFT_REGISTER_RECOGNITION OFF" *) reg vs1,vs2,vs3;
	(* altera_attribute = "-name AUTO_SHIFT_REGISTER_RECOGNITION OFF" *) reg hs1,hs2,hs3;

	nrdout1 <= din;
	ordout1 <= {{osd_pixel, osd_pixel, OSD_COLOR[2], din[23:19]},// 23:16
	            {osd_pixel, osd_pixel, OSD_COLOR[1], din[15:11]},// 15:8
	            {osd_pixel, osd_pixel, OSD_COLOR[0], din[7:3]}}; //  7:0

	osd_mux <= ~osd_de[2];
	rdout2  <= osd_mux ? nrdout1 : ordout1;
	rdout3  <= rdout2;

	de1 <= de_in; de2 <= de1; de3 <= de2;
	hs1 <= hs_in; hs2 <= hs1; hs3 <= hs2;
	vs1 <= vs_in; vs2 <= vs1; vs3 <= vs2;

	rdout   <= rdout3;
	de_out  <= de3;
	hs_out  <= hs3;
	vs_out  <= vs3;
end

endmodule
