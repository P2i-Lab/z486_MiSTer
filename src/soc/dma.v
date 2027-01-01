/*
 * Copyright (c) 2014, Aleksander Osman
 * Copyright (C) 2017-2020 Alexey Melnikov
 * All rights reserved.
 * 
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

module dma
(
	input               clk,
	input               rst_n,


	input       [4:0]   io_address,
	input               io_read,
	output      [7:0]   io_readdata,
	input               io_write,
	input       [7:0]   io_writedata,

	input               io_master_cs, //0C0h - 0DFh for master DMA 
	input               io_slave_cs,  //000h - 00Fh for slave DMA
	input               io_page_cs,   //080h - 08Fh for DMA page    

	//master
	output reg  [23:0]  mem_address,
	output reg          mem_16bit,
	input               mem_waitrequest,
	output reg          mem_read,
	input               mem_readdatavalid,
	input      [15:0]   mem_readdata,
	output reg          mem_write,
	output reg [15:0]   mem_writedata,

	/// 8 bit channels
	
	input               dma_0_req,
	output              dma_0_ack,
	output              dma_0_tc,
	output      [7:0]   dma_0_readdata,
	input       [7:0]   dma_0_writedata,

	input               dma_1_req,
	output              dma_1_ack,
	output              dma_1_tc,
	output      [7:0]   dma_1_readdata,
	input       [7:0]   dma_1_writedata,

	input               dma_2_req,
	output              dma_2_ack,
	output              dma_2_tc,
	output      [7:0]   dma_2_readdata,
	input       [7:0]   dma_2_writedata,

	input               dma_3_req,
	output              dma_3_ack,
	output              dma_3_tc,
	output      [7:0]   dma_3_readdata,
	input       [7:0]   dma_3_writedata,

	/// 16 bit channels

	input               dma_5_req,
	output              dma_5_ack,
	output              dma_5_tc,
	output     [15:0]   dma_5_readdata,
	input      [15:0]   dma_5_writedata,

	input               dma_6_req,
	output              dma_6_ack,
	output              dma_6_tc,
	output     [15:0]   dma_6_readdata,
	input      [15:0]   dma_6_writedata,

	input               dma_7_req,
	output              dma_7_ack,
	output              dma_7_tc,
	output     [15:0]   dma_7_readdata,
	input      [15:0]   dma_7_writedata
);

// P2i Lab (dma1, space only, 2026-12-31): one transfer engine for both 8237s (they never worked at the same time: the grant below looked at
// both), and the channels' registers in four memory blocks instead of 700 registers with their choices:
//   cur : 16 words {controller, channel, 0 = address / 1 = count}: the current ones
//   bas : the same places: the base ones; and 16 words {page register 80h..8Fh}: the page, and beside a channel's page its mode
// Port a: the program. Port b: the engine, five clocks a transfer from its grant on:
//   0 the address and the page with the mode are read, 1 they stand at the outputs; the count is read, 2 the count goes back, counted or
//   reloaded, 3 the address is read again, 4 it goes back, counted or reloaded
// The bus sees the same clocks as before. A reset leaves the memories as they are (as in the real chips, only the masks are set).

wire       reg_cs    = io_master_cs | io_slave_cs;
wire [3:0] ra        = io_master_cs ? io_address[4:1] : io_address[3:0];
wire       reg_write = io_write & reg_cs;
wire       page_write= io_write & io_page_cs & ~reg_cs;
wire [1:0] ctl       = {io_master_cs, io_slave_cs & ~io_master_cs};      // which of the two
wire       clear     = reg_write && ra == 4'hD;                          // master clear

function [2:0] page_code(input [1:0] ch);                                // the page register of a channel: 7, 3, 1, 2 (+ 8: the master's)
	page_code = (ch == 2'd0) ? 3'd7 : (ch == 2'd1) ? 3'd3 : (ch == 2'd2) ? 3'd1 : 3'd2;
endfunction

//------------------------------------------------------------------------------ the memories

reg   [2:0] st;             // 0 idle, 1 granted, 2 a read waits to be taken, 3 for its data, 4 done, 5 -, 6 a write waits to be taken, 7 verify
reg   [2:0] rs;             // the engine's clocks 1..4 with its registers
reg   [2:0] act;            // the granted channel
reg   [1:0] flip_flop;
reg         md_auto, md_dec;
reg         tc_r;           // this transfer is the last one
wire        gnt_v;
wire  [2:0] gnt;

wire        a_reg    = reg_write & ~ra[3];
wire  [3:0] a_word   = {io_master_cs, ra[2:0]};
wire        a_ff     = |(flip_flop & ctl);
wire        a_mode   = reg_write && ra == 4'hB;
wire  [4:0] a_bas    = io_page_cs & ~reg_cs ? {1'b1, io_address[3:0]} : ra[3] ? {1'b1, io_master_cs, page_code(io_writedata[1:0])} : {1'b0, a_word};
wire [15:0] cur_qa, bas_qa, cur_qb, bas_qb;

wire  [3:0] b_cur    = (rs == 3'd0) ? {gnt, 1'b0} : {act, rs == 3'd1 || rs == 3'd2};
wire  [4:0] b_bas    = (rs == 3'd0) ? {1'b1, gnt[2], page_code(gnt[1:0])} : {1'b0, b_cur};
wire        b_hit    = a_reg && a_word == b_cur;                         // the program writes the same word: its value stays
reg         b_hit_r;
always @(posedge clk) b_hit_r <= b_hit;

wire        b_cnt    = rs == 3'd2;
wire [16:0] b_next   = {1'b0, cur_qb} + {1'b0, {15{b_cnt | md_dec}}, 1'b1};      // + 1 or - 1
wire        b_zero   = b_cnt & ~b_next[16];                              // the count was 0
wire [15:0] b_data   = ((b_cnt ? b_zero : tc_r) & md_auto) ? bas_qb : b_next[15:0];
wire        b_write  = (rs == 3'd2 || rs == 3'd4) && !b_hit && !b_hit_r;

dpram #(4, 8) cur_lo (.clock(clk), .address_a(a_word), .wren_a(a_reg & ~a_ff), .data_a(io_writedata), .q_a(cur_qa[7:0]),  .address_b(b_cur), .wren_b(b_write), .data_b(b_data[7:0]),  .q_b(cur_qb[7:0]));
dpram #(4, 8) cur_hi (.clock(clk), .address_a(a_word), .wren_a(a_reg &  a_ff), .data_a(io_writedata), .q_a(cur_qa[15:8]), .address_b(b_cur), .wren_b(b_write), .data_b(b_data[15:8]), .q_b(cur_qb[15:8]));
dpram #(5, 8) bas_lo (.clock(clk), .address_a(a_bas), .wren_a((a_reg & ~a_ff) | page_write), .data_a(io_writedata), .q_a(bas_qa[7:0]),  .address_b(b_bas), .wren_b(1'b0), .data_b(8'd0), .q_b(bas_qb[7:0]));
dpram #(5, 8) bas_hi (.clock(clk), .address_a(a_bas), .wren_a((a_reg &  a_ff) | a_mode),     .data_a(io_writedata), .q_a(bas_qa[15:8]), .address_b(b_bas), .wren_b(1'b0), .data_b(8'd0), .q_b(bas_qb[15:8]));

//------------------------------------------------------------------------------ the program's reads

reg        read_last;
wire       read_valid = io_read & reg_cs & ~read_last;
always @(posedge clk) begin
	if(~rst_n | read_last) read_last <= 0;
	else                   read_last <= io_read & reg_cs;
end

reg  [7:0] pending, mask, terminated;
reg  [1:0] disabled;
reg        rd_hi, rd_reg;
reg  [7:0] rd_status;
always @(posedge clk) begin
	if(read_valid) begin
		rd_hi     <= a_ff;
		rd_reg    <= ~ra[3];
		rd_status <= (ra == 4'h8) ? (io_master_cs ? {pending[7:4], terminated[7:4]} : {pending[3:0], terminated[3:0]}) :
		             (ra == 4'hF) ? {4'hF, io_master_cs ? mask[7:4] : mask[3:0]} : 8'd0;     // (temp reg: 0)
	end
end
assign io_readdata = ~reg_cs ? bas_qa[7:0] : ~rd_reg ? rd_status : rd_hi ? cur_qa[15:8] : cur_qa[7:0];

//------------------------------------------------------------------------------ the commands

wire [7:0] cmd_ch   = {{4{ctl[1]}}, {4{ctl[0]}}};                        // the controller's four channels
wire [7:0] cmd_bit  = cmd_ch & {2{4'b0001 << io_writedata[1:0]}};        //   the one of the command
wire [7:0] tc       = (st == 3'd4 && tc_r) ? (8'd1 << act) : 8'd0;
wire [7:0] dev_req  = {dma_7_req, dma_6_req, dma_5_req, 1'b0, dma_3_req, dma_2_req, dma_1_req, dma_0_req};

always @(posedge clk) begin
	if(~rst_n) begin
		flip_flop  <= 0;
		disabled   <= 0;
		pending    <= 0;
		mask       <= 8'hFF;
		terminated <= 0;
	end else begin
		if(reg_write && (ra == 4'hC || ra == 4'hD))   flip_flop <= flip_flop & ~ctl;
		else if((read_valid | reg_write) && ~ra[3])   flip_flop <= flip_flop ^ ctl;

		if(clear)                                     disabled <= disabled & ~ctl;
		else if(reg_write && ra == 4'h8)              disabled <= (disabled & ~ctl) | (ctl & {2{io_writedata[2]}});

		pending <= dev_req;                                                  // (a software request lasts one clock: one transfer)
		if(reg_write && ra == 4'h9)                   pending <= (dev_req & ~cmd_ch) | (io_writedata[2] ? (pending & cmd_ch) | cmd_bit : pending & cmd_ch & ~cmd_bit);
		if(clear)                                     pending <= dev_req & ~cmd_ch;

		mask <= mask | (tc & ~{8{md_auto}});
		if(reg_write && (ra == 4'hA || ra >= 4'hD))
			mask <= ((ra == 4'hD) ? mask | cmd_ch : (ra == 4'hE) ? mask & ~cmd_ch : (ra == 4'hF) ? (mask & ~cmd_ch) | (cmd_ch & {2{io_writedata[3:0]}}) :
			         io_writedata[2] ? mask | cmd_bit : mask & ~cmd_bit) | (tc & ~{8{md_auto}} & ~cmd_ch);

		terminated <= terminated | tc;
		if(clear || (read_valid && ra == 4'h8))       terminated <= (terminated | tc) & ~cmd_ch;
	end
end

//------------------------------------------------------------------------------ the grant and the engine

wire       mas_mute = disabled[1];
wire       sla_mute = disabled[0] | disabled[1] | mask[4];
wire [7:0] elig     = pending & ~mask & {{3{~mas_mute}}, 1'b0, {4{~sla_mute}}};
assign     gnt      = elig[0] ? 3'd0 : elig[1] ? 3'd1 : elig[2] ? 3'd2 : elig[3] ? 3'd3 : elig[5] ? 3'd5 : elig[6] ? 3'd6 : 3'd7;
assign     gnt_v    = |elig && st == 3'd0 && rs == 3'd0 && !(clear && ctl[gnt[2]]);
wire [1:0] md_xfer  = bas_qb[11:10];                                     // the mode's transfer type, in clock 1

always @(posedge clk) begin
	if(~rst_n)            rs <= 0;
	else if(rs == 3'd0)   rs <= {2'd0, gnt_v};
	else if(rs == 3'd4)   rs <= 0;
	else                  rs <= rs + 3'd1;

	if(~rst_n | (clear && ctl[act[2]] && st != 3'd0)) st <= 0;
	else case(st)
		3'd0: if(gnt_v)              st <= 3'd1;
		3'd1:                        st <= (md_xfer == 2'd2) ? 3'd2 : (md_xfer == 2'd1) ? 3'd6 : 3'd7;
		3'd2: if(~mem_waitrequest)   st <= 3'd3;
		3'd3: if(mem_readdatavalid)  st <= 3'd4;
		3'd6: if(~mem_waitrequest)   st <= 3'd4;
		3'd7:                        st <= 3'd4;
		3'd4:                        st <= 3'd5;
		default:                     st <= 3'd0;
	endcase

	if(st == 3'd0) act <= gnt;

	if(rs == 3'd1) begin
		md_auto       <= bas_qb[12];
		md_dec        <= bas_qb[13];
		mem_address   <= act[2] ? {bas_qb[7:1], cur_qb, 1'b0} : {bas_qb[7:0], cur_qb};
		mem_16bit     <= act[2];
		mem_writedata <= (act == 3'd0) ? {8'd0, dma_0_writedata} : (act == 3'd1) ? {8'd0, dma_1_writedata} : (act == 3'd2) ? {8'd0, dma_2_writedata} :
		                 (act == 3'd3) ? {8'd0, dma_3_writedata} : (act == 3'd5) ? dma_5_writedata : (act == 3'd6) ? dma_6_writedata : dma_7_writedata;
	end
	if(rs == 3'd2) tc_r <= b_zero;

	mem_read  <= st == 3'd2;
	mem_write <= st == 3'd6;
end

//------------------------------------------------------------------------------ the devices

reg [15:0] ack_data;
always @(posedge clk) if(st == 3'd3 && mem_readdatavalid) ack_data <= mem_readdata;

wire [7:0] ack = (st == 3'd4) ? (8'd1 << act) : 8'd0;
reg  [7:0] tc_o;
always @(posedge clk) tc_o <= tc;

assign {dma_7_ack, dma_6_ack, dma_5_ack} = ack[7:5];
assign {dma_3_ack, dma_2_ack, dma_1_ack, dma_0_ack} = ack[3:0];
assign {dma_7_tc, dma_6_tc, dma_5_tc} = tc_o[7:5];
assign {dma_3_tc, dma_2_tc, dma_1_tc, dma_0_tc} = tc_o[3:0];
assign dma_0_readdata = ack_data[7:0];
assign dma_1_readdata = ack_data[7:0];
assign dma_2_readdata = ack_data[7:0];
assign dma_3_readdata = ack_data[7:0];
assign dma_5_readdata = ack_data;
assign dma_6_readdata = ack_data;
assign dma_7_readdata = ack_data;

endmodule

