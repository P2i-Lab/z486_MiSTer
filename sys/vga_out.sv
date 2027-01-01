
(* multstyle = "dsp" *) module vga_out
(
	input         clk,
	input         ypbpr_en,

	input         hsync,
	input         vsync,
	input         csync,
	input         de,

	input  [23:0] din,
	output [23:0] dout,

	output reg    hsync_o,
	output reg    vsync_o,
	output reg    csync_o,
	output reg    de_o
);

// http://marsee101.blog19.fc2.com/blog-entry-2311.html
// Y  =       0.301*R + 0.586*G + 0.113*B (Y  =  0.299*R + 0.587*G + 0.114*B)
// Pb = 128 - 0.168*R - 0.332*G + 0.500*B (Pb = -0.169*R - 0.331*G + 0.500*B)
// Pr = 128 + 0.500*R - 0.418*G - 0.082*B (Pr =  0.500*R - 0.419*G - 0.081*B)

// P2i Lab (vgodsp, space only, 2026-12-31): the same sums in four DSP blocks instead of 160 gates and 140 registers:
//   y = 77R + 150G + 29B, pb = 32768 - 42R - 85G + 128B, pr = 32768 + 128R - 106G - 21B
// (0..65280, 383..65408 and 383..65408: the former limits at 0 and 255 never acted). One pair of products a block and a clock: the inputs go
// straight into the blocks' own registers (the scaler's picture comes from across the chip, on 148.5 MHz), the third term follows a clock
// later. As many clocks as before, for the colours and the syncs alike.
// (registers, not a shift register in a memory block: see osd.v)
reg [23:0] dout_r;
assign     dout = dout_r;
always @(posedge clk) begin
	reg signed [17:0] y_1, pb_1, pr_1;
	reg        [12:0] y_1b;
	reg        [15:0] y_2, pb_2, pr_2;
	(* altera_attribute = "-name AUTO_SHIFT_REGISTER_RECOGNITION OFF" *) reg [23:0] din0, din1, din2;
	(* altera_attribute = "-name AUTO_SHIFT_REGISTER_RECOGNITION OFF" *) reg hsync2, vsync2, csync2, de2;
	(* altera_attribute = "-name AUTO_SHIFT_REGISTER_RECOGNITION OFF" *) reg hsync1, vsync1, csync1, de1;
	(* altera_attribute = "-name AUTO_SHIFT_REGISTER_RECOGNITION OFF" *) reg hsync0, vsync0, csync0, de0;

	y_1  <= $signed({1'b0, din0[23:16]}) * 9'sd77 + $signed({1'b0, din0[15:8]}) * 10'sd150;
	y_1b <= din0[7:0] * 5'd29;
	pb_1 <= $signed({1'b0, din0[23:16]}) * -9'sd42 + $signed({1'b0, din0[15:8]}) * -9'sd85;
	pr_1 <= $signed({1'b0, din0[15:8]}) * -9'sd106 + $signed({1'b0, din0[7:0]}) * -9'sd21;

	y_2  <= y_1[15:0]  + {3'd0, y_1b};
	pb_2 <= pb_1[15:0] + {1'b1, din1[7:0], 7'd0};
	pr_2 <= pr_1[15:0] + {1'b1, din1[23:16], 7'd0};

	dout_r <= ypbpr_en ? {pr_2[15:8], y_2[15:8], pb_2[15:8]} : din2;

	hsync_o <= hsync2; hsync2 <= hsync1; hsync1 <= hsync0; hsync0 <= hsync;
	vsync_o <= vsync2; vsync2 <= vsync1; vsync1 <= vsync0; vsync0 <= vsync;
	csync_o <= csync2; csync2 <= csync1; csync1 <= csync0; csync0 <= csync;
	de_o    <= de2;    de2    <= de1;    de1    <= de0;    de0    <= de;

	din2 <= din1; din1 <= din0; din0 <= din;
end

endmodule
