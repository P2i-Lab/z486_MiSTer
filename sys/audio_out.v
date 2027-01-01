
module audio_out
#(
	parameter CLK_RATE = 24576000
)
(
	input        reset,
	input        clk,

	//0 - 48KHz, 1 - 96KHz
	input        sample_rate,

	input  [31:0] flt_rate,
	input  [39:0] cx,
	input   [7:0] cx0,
	input   [7:0] cx1,
	input   [7:0] cx2,
	input  [23:0] cy0,
	input  [23:0] cy1,
	input  [23:0] cy2,

	input  [4:0] att,
	input  [1:0] mix,

	input        is_signed,
	input [15:0] core_l,
	input [15:0] core_r,

	input [15:0] alsa_l,
	input [15:0] alsa_r,

	// I2S
	output       i2s_bclk,
	output       i2s_lrclk,
	output       i2s_data,

	// SPDIF
   output       spdif,

	// Sigma-Delta DAC
	output       dac_l,
	output       dac_r
);

localparam AUDIO_RATE = 48000;
localparam AUDIO_DW = 16;

localparam CE_RATE = AUDIO_RATE*AUDIO_DW*8;
localparam FILTER_DIV = (CE_RATE/(AUDIO_RATE*32))-1;

// P2i Lab (audpost, space only, 2026-12-31): the clock is 4 times CE_RATE, so the former 32-bit accumulator only ever held 0 to 3 times CE_RATE
// and gave a pulse every 4 clocks, or every 2: a counter of two bits and its carry.
generate if(CLK_RATE != 4*CE_RATE) begin : g_rate
	initial $error("audio_out: CLK_RATE is not 4 x CE_RATE");
end endgenerate
reg mclk_ce;
always @(posedge clk) begin
	reg [1:0] cnt = 0;

	{mclk_ce, cnt} <= {1'b0, cnt} + (sample_rate ? 3'd2 : 3'd1);
end

reg i2s_ce;
always @(posedge clk) begin
	reg div;
	i2s_ce <= 0;
	if(mclk_ce) begin
		div <= ~div;
		i2s_ce <= div;
	end
end

i2s i2s
(
	.reset(reset),

	.clk(clk),
	.ce(i2s_ce),

	.sclk(i2s_bclk),
	.lrclk(i2s_lrclk),
	.sdata(i2s_data),

	.left_chan(al),
	.right_chan(ar)
);

spdif toslink
(
	.rst_i(reset),

	.clk_i(clk),
	.bit_out_en_i(mclk_ce),

	.sample_i({ar,al}),
	.spdif_o(spdif)
);

sigma_delta_dac #(15) sd_l
(
	.CLK(clk),
	.RESET(reset),
	.DACin({~al[15], al[14:0]}),
	.DACout(dac_l)
);

sigma_delta_dac #(15) sd_r
(
	.CLK(clk),
	.RESET(reset),
	.DACin({~ar[15], ar[14:0]}),
	.DACout(dac_r)
);

reg sample_ce;
always @(posedge clk) begin
	reg [8:0] div = 0;
	reg [1:0] add = 0;

	div <= div + add;
	if(!div) begin
		div <= 2'd1 << sample_rate;
		add  <= 2'd1 << sample_rate;
	end

	sample_ce <= !div;
end

// (audpost) the former accumulator, less CLK_RATE: one adder; not negative = the pulse
reg  [31:0] fltw = -CLK_RATE;
wire        flt_ce = ~fltw[31];
always @(posedge clk) begin
	fltw <= fltw + {flt_rate[30:0],1'b0} - (fltw[31] ? 32'd0 : CLK_RATE[31:0]);
end

`ifdef MISTER_DISABLE_ALSA
// (audpost) the core's samples come from registers on this same clock
wire [15:0] cl = core_l;
wire [15:0] cr = core_r;
`else
reg [15:0] cl,cr;
always @(posedge clk) begin
	reg [15:0] cl1,cl2;
	reg [15:0] cr1,cr2;

	cl1 <= core_l; cl2 <= cl1;
	if(cl2 == cl1) cl <= cl2;

	cr1 <= core_r; cr2 <= cr1;
	if(cr2 == cr1) cr <= cr2;
end
`endif

reg a_en1 = 0, a_en2 = 0;
always @(posedge clk, posedge reset) begin
	reg  [1:0] dly1 = 0;
	reg [14:0] dly2 = 0;

	if(reset) begin
		dly1 <= 0;
		dly2 <= 0;
		a_en1 <= 0;
		a_en2 <= 0;
	end
	else begin
		if(flt_ce) begin
			if(~&dly1) dly1 <= dly1 + 1'd1;
			else a_en1 <= 1;
		end

		if(sample_ce) begin
			if(!dly2[13+sample_rate]) dly2 <= dly2 + 1'd1;
			else a_en2 <= 1;
		end
	end
end

wire [15:0] acl, acr;
IIR_filter #(.use_params(0)) IIR_filter
(
	.clk(clk),
	.reset(reset),

	.ce(flt_ce & a_en1),
	.sample_ce(sample_ce),

	.cx(cx),
	.cx0(cx0),
	.cx1(cx1),
	.cx2(cx2),
	.cy0(cy0),
	.cy1(cy1),
	.cy2(cy2),

	.input_l({~is_signed ^ cl[15], cl[14:0]}),
	.input_r({~is_signed ^ cr[15], cr[14:0]}),
	.output_l(acl),
	.output_r(acr)
);

`ifdef MISTER_DISABLE_ALSA
wire [15:0] al, ar;
aud_post aud_post
(
	.clk(clk),
	.ce(sample_ce),
	.sample_rate(sample_rate),
	.mute(~a_en2),
	.att(att),
	.mix(mix),
	.din_l(acl),
	.din_r(acr),
	.out_l(al),
	.out_r(ar)
);
`else
wire [15:0] adl;
DC_blocker dcb_l
(
	.clk(clk),
	.ce(sample_ce),
	.sample_rate(sample_rate),
	.mute(~a_en2),
	.din(acl),
	.dout(adl)
);

wire [15:0] adr;
DC_blocker dcb_r
(
	.clk(clk),
	.ce(sample_ce),
	.sample_rate(sample_rate),
	.mute(~a_en2),
	.din(acr),
	.dout(adr)
);

wire [15:0] al, audio_l_pre;
aud_mix_top audmix_l
(
	.clk(clk),
	.ce(sample_ce),
	.att(att),
	.mix(mix),

	.core_audio(adl),
	.pre_in(audio_r_pre),
	.linux_audio(alsa_l),

	.pre_out(audio_l_pre),
	.out(al)
);

wire [15:0] ar, audio_r_pre;
aud_mix_top audmix_r
(
	.clk(clk),
	.ce(sample_ce),
	.att(att),
	.mix(mix),

	.core_audio(adr),
	.pre_in(audio_l_pre),
	.linux_audio(alsa_r),

	.pre_out(audio_r_pre),
	.out(ar)
);
`endif

endmodule

module aud_mix_top
(
	input             clk,
	input             ce,

	input       [4:0] att,
	input       [1:0] mix,

	input      [15:0] core_audio,
	input      [15:0] linux_audio,
	input      [15:0] pre_in,

	output reg [15:0] pre_out = 0,
	output reg [15:0] out = 0
);

reg signed [16:0] a1, a2, a3, a4;
always @(posedge clk) if (ce) begin

	a1 <= {core_audio[15],core_audio};
	a2 <= a1 + {linux_audio[15],linux_audio};

	pre_out <= a2[16:1];

	case(mix)
		0: a3 <= a2;
		1: a3 <= $signed(a2) - $signed(a2[16:3]) + $signed(pre_in[15:2]);
		2: a3 <= $signed(a2) - $signed(a2[16:2]) + $signed(pre_in[15:1]);
		3: a3 <= {a2[16],a2[16:1]} + {pre_in[15],pre_in};
	endcase

	if(att[4]) a4 <= 0;
	else a4 <= a3 >>> att[3:0];

	//clamping
	out <= ^a4[16:15] ? {a4[16],{15{a4[15]}}} : a4[15:0];
end

endmodule

// P2i Lab (audpost, space only, 2026-12-31): the two DC blockers and the two output mixers (below) as one bit-serial unit for both channels, when no
// Linux sound is mixed in (MISTER_DISABLE_ALSA). The same samples to the last bit; they leave six sample periods (0.13 ms) earlier.
// Every number goes through least significant bit first, a channel in 98 clocks, both in 196 of the 256 between two samples at 96 kHz:
//   clocks 0..39   the DC blocker: y = sat(e<<23 - e<<13 (12 at 96 kHz) + y - (y >>> 9 (10))), e = the input's change since the last sample
//                  (din<<23 >>> 10 is din<<13 exactly, so the former x0 - x1 is e<<23 - e<<13)
//   clocks 40..79  y goes round into the other half of its ring, saturated; its bits 38..23 are the sample
//   clocks 66..97  the mix with the other side's last sample (none, 1/8, 1/4, 1/2), and the volume, which leaves out the first bits of the result
module aud_post
(
	input             clk,
	input             ce,             // a new sample stands at din from the next clock on
	input             sample_rate,    // 0 - 48 kHz, 1 - 96 kHz
	input             mute,
	input       [4:0] att,
	input       [1:0] mix,
	input      [15:0] din_l,
	input      [15:0] din_r,
	output reg [15:0] out_l = 0,
	output reg [15:0] out_r = 0
);

reg  [6:0] t = 0;
reg        ch = 0, run = 0;
reg        sr = 0, mu = 1;
reg  [4:0] at = 0;
reg  [1:0] mx = 0;
wire       last = (t == 7'd97);
always @(posedge clk) begin
	if(ce) begin
		{run, ch, t} <= {1'b1, 1'b0, 7'd0};
		{sr, mu, at, mx} <= {sample_rate, mute, att, mix};
	end
	else if(run) begin
		t <= last ? 7'd0 : t + 1'd1;
		if(last) {run, ch} <= {~ch, 1'b1};
	end
end

// the input's change e, bit t-12 in clock t; what the last sample was stands in a ring of 32 bits
(* altera_attribute = "-name AUTO_SHIFT_REGISTER_RECOGNITION OFF" *) reg [31:0] dp = 0;
(* altera_attribute = "-name AUTO_SHIFT_REGISTER_RECOGNITION OFF" *) reg [10:0] ed = 0;
reg        dn_s = 0, dp_s = 0, bw = 0;
wire       pass1 = run && (t < 7'd40);
wire       e_on  = pass1 && (t >= 7'd12);
wire       e_in  = e_on && (t < 7'd28);
wire [3:0] j     = t[3:0] - 4'd12;
wire       dn    = e_in ? (ch ? din_r[j] : din_l[j]) : dn_s;
wire       dl    = e_in ? dp[0] : dp_s;
wire       e     = e_on && (dn ^ dl ^ bw);
always @(posedge clk) if(run) begin
	if(e_in) {dp, dn_s, dp_s} <= {dn, dp[31:1], dn, dp[0]};
	bw <= e_on && ((~dn & (dl | bw)) | (dl & bw));
	ed <= pass1 ? {ed[9:0], e} : 11'd0;
end

// y, the present channel's in p, the other's in q
(* altera_attribute = "-name AUTO_SHIFT_REGISTER_RECOGNITION OFF" *) reg [39:0] p = 0, q = 0;
reg               y_s = 0, ov = 0, s39 = 0;
reg signed  [1:0] c1 = 0;
wire              ys  = (t >= 7'd30) ? y_s : sr ? p[10] : p[9];
wire signed [3:0] s1  = $signed({1'b0, ed[10]}) - $signed({1'b0, sr ? e : ed[0]}) + $signed({1'b0, p[0]}) - $signed({1'b0, ys}) + c1;
wire              turn = run && (t >= 7'd40) && (t < 7'd80);
wire              f   = ov ? ((t >= 7'd78) ? s39 : ~s39) : p[0];
always @(posedge clk) if(run) begin
	if(t == 0) y_s <= p[39];
	if(pass1) begin
		p  <= {s1[0], p[39:1]};
		c1 <= s1[2:1];
		{ov, s39} <= {s1[0] ^ p[39], s1[0]};       // (the last clock's stays)
	end
	else c1 <= 0;
	if(turn) begin
		p <= {q[0], p[39:1]};
		q <= {f,    q[39:1]};
	end
end

// the sample's bits, those of the other side's last sample, the mix
(* altera_attribute = "-name AUTO_SHIFT_REGISTER_RECOGNITION OFF" *) reg [47:0] sp = 0;
(* altera_attribute = "-name AUTO_SHIFT_REGISTER_RECOGNITION OFF" *) reg [31:0] w = 0;
reg         [2:0] st = 0;
reg         [1:0] ot = 0;
reg signed  [1:0] c2 = 0;
reg               wa = 0;
wire              s_in = run && (t >= 7'd63) && (t < 7'd79);
wire              m    = s_in ? (f & ~mu) : st[0];
wire              o    = s_in ? (ch ? sp[0] : sp[32]) : ot[0];
wire              r_on = run && (t >= 7'd66);
wire              ma   = (mx == 2'd3) ? st[1] : st[2];
wire              mb   = (mx == 2'd1) ? m : (mx == 2'd2) & st[0];
wire              mc   = (mx == 2'd1) ? o : (mx == 2'd2) ? ot[0] : (mx == 2'd3) & ot[1];
wire signed [3:0] s2   = $signed({1'b0, ma}) - $signed({1'b0, mb}) + $signed({1'b0, mc}) + c2;
wire        [3:0] b    = t[3:0] - 4'd2;             // the result's bit t-66, modulo 16
wire              we   = r_on && (wa ^ (b == at[3:0]));
always @(posedge clk) if(run) begin
	if(s_in) sp <= {m, sp[47:1]};
	st <= {st[1:0], m};
	ot <= {ot[0], o};
	c2 <= r_on ? s2[2:1] : 2'd0;
	wa <= we;
	if(we) w <= {s2[0], w[31:1]};
end

reg done = 0;
always @(posedge clk) begin
	done <= run && ch && last;
	if(done) {out_r, out_l} <= at[4] ? 32'd0 : w;
end

endmodule
