`timescale 1ns / 1ns

module emu
(
	input         CLK_50M,
	input         RESET,
	inout  [48:0] HPS_BUS,

	output        CLK_VIDEO,
	output        CE_PIXEL,
	output [12:0] VIDEO_ARX,
	output [12:0] VIDEO_ARY,

	output  [7:0] VGA_R,
	output  [7:0] VGA_G,
	output  [7:0] VGA_B,
	output        VGA_HS,
	output        VGA_VS,
	output        VGA_DE,
	output        VGA_F1,
	output  [1:0] VGA_SL,
	output        VGA_SCALER,
	output        VGA_DISABLE,

	input  [11:0] HDMI_WIDTH,
	input  [11:0] HDMI_HEIGHT,
	output        HDMI_FREEZE,
	output        HDMI_BLACKOUT,
	output        HDMI_BOB_DEINT,

`ifdef MISTER_FB
	output        FB_EN,
	output  [4:0] FB_FORMAT,
	output [11:0] FB_WIDTH,
	output [11:0] FB_HEIGHT,
	output [31:0] FB_BASE,
	output [13:0] FB_STRIDE,
	input         FB_VBL,
	input         FB_LL,
	output        FB_FORCE_BLANK,
`ifdef MISTER_FB_PALETTE
	output        FB_PAL_CLK,
	output  [7:0] FB_PAL_ADDR,
	output [23:0] FB_PAL_DOUT,
	input  [23:0] FB_PAL_DIN,
	output        FB_PAL_WR,
`endif
`endif

	output        LED_USER,
	output  [1:0] LED_POWER,
	output  [1:0] LED_DISK,
	output  [1:0] BUTTONS,

	input         CLK_AUDIO,
	output [15:0] AUDIO_L,
	output [15:0] AUDIO_R,
	output        AUDIO_S,
	output  [1:0] AUDIO_MIX,

	inout   [3:0] ADC_BUS,

	output        SD_SCK,
	output        SD_MOSI,
	input         SD_MISO,
	output        SD_CS,
	input         SD_CD,

	output        DDRAM_CLK,
	input         DDRAM_BUSY,
	output  [7:0] DDRAM_BURSTCNT,
	output [28:0] DDRAM_ADDR,
	input  [63:0] DDRAM_DOUT,
	input         DDRAM_DOUT_READY,
	output        DDRAM_RD,
	output [63:0] DDRAM_DIN,
	output  [7:0] DDRAM_BE,
	output        DDRAM_WE,

	output        SDRAM_CLK,
	output        SDRAM_CKE,
	output [12:0] SDRAM_A,
	output  [1:0] SDRAM_BA,
	inout  [15:0] SDRAM_DQ,
	output        SDRAM_DQML,
	output        SDRAM_DQMH,
	output        SDRAM_nCS,
	output        SDRAM_nCAS,
	output        SDRAM_nRAS,
	output        SDRAM_nWE,

	input         UART_CTS,
	output        UART_RTS,
	input         UART_RXD,
	output        UART_TXD,
	output        UART_DTR,
	input         UART_DSR,

	input   [6:0] USER_IN,
	output  [6:0] USER_OUT,

	input         OSD_STATUS
);

`ifdef P2I_CLK100
// P2i Lab: the clock of the Fast core, 105 MHz (the macro keeps the name of 2026-12-17, when it was 100 MHz).
// Every device takes its rate from this number; the PLL (rtl/pll/pll_0002.v) follows the same macro.
localparam CLOCK_RATE_HZ = 105_000_000;
`else
localparam CLOCK_RATE_HZ = 85_000_000;
`endif
`ifdef P2I_CORE_FAST
// P2i Lab, 2026-12-04: the Fast core's caches are 16 KB each (a 486DX4's cache is 16 KB): fewer
// misses, for speed. The 486 core keeps 8 KB: its 486 durations do not depend on them (pace486
// models the 486's cache itself), so it keeps the room.
localparam DCACHE_SET_BITS = 8;
localparam ICACHE_SET_BITS = 8;
`else
localparam DCACHE_SET_BITS = 7;   // dcache size: 8 = 16KB, 7 = 8KB (4 ways x 16B/line)
localparam ICACHE_SET_BITS = 7;   // icache size: 8 = 16KB, 7 = 8KB
`endif
localparam DCACHE_LINE_WRAP = 1'b1; // the SDRAM backend begins a line read with the missing dword (its order: system.sv)
localparam ENABLE_X87 = 1'b1;     // Experimental x87 sidecar build
localparam ENABLE_CMS = 1'b0;     // Save about 1K ALMs; OPL2/3 remains available.

`include "build_id.v"
// P2i Lab, 2026-12-22: the settings that nand2mario's z486 (since 20261211) and ao486 also have are on their status bits:
// the cores share Z486.CFG, and the 0MHz collection brings ao486 presets. 102:101 are the NE2000 card's, as in the request that offers
// it to nand2mario's z486 (130). Ours alone are from 104 up: 104 Turbo (486 core), 106:105 CPU Timing (neither core), 109:107 the
// NE2000's address (shown while the card is on: menu mask bit 2).
localparam CONF_STR = {
	"Z486;UART115200:4000000 (Turbo 115200),MIDI;",
	"S0,IMGIMAVFD,Floppy A:;",
	"S1,IMGIMAVFD,Floppy B:;",
	"O12,Write Protect,None,A:,B:,A: & B:;",
	"-;",
	"S2,VHD,IDE 0-0;",
	"S3,VHD,IDE 0-1;",
	"-;",
	"S4,VHDISOCUECHD,IDE 1-0;",
	"S5,VHDISOCUECHD,IDE 1-1;",
	"-;",
	"P1,Audio & Video;",
	"P1-;",
	"P1OMN,Aspect ratio,Original,Full Screen,[ARC1],[ARC2];",
	"P1O4,VSync,60Hz,Variable;",
	"P1O8,16/24bit mode,BGR,RGB;",
	"P1O9,16bit format,1555,565;",
	"P1oDE,Scale,Normal,V-Integer,Narrower HV-Integer,Wider HV-Integer;",
	"P1oN,Border,No,Yes;",
	"P1-;",
	"P1oS,FM mode,OPL3,OPL2 compatibility;",
	"P1OIJ,PC Speaker Volume,1,2,3,4;",
	"P1OKL,Audio Boost,No,2x,4x;",
	"P1oBC,Stereo Mix,none,25%,50%,100%;",
	"P1oO,SB Swap L/R,Off,On;",
	"P1OP,MT32 Volume Ctl,MIDI,Line-In;",
	"-;",
	"P2,Hardware;",
	"P2o01,Boot 1st,Floppy/Hard Disk,Floppy,Hard Disk,CD-ROM;",
	"P2o23,Boot 2nd,NONE,Floppy,Hard Disk,CD-ROM;",
	"P2o45,Boot 3rd,NONE,Floppy,Hard Disk,CD-ROM;",
	"P2-;",
	"P2o6,IDE 1-0 CD Hot-Swap,Yes,No;",
	"P2o7,IDE 1-1 CD Hot-Swap,No,Yes;",
	"P2-;",
	"P2oTU,RAM Size (at reset),64MB,128MB,16MB,32MB;", // Lowercase 'o' maps T/U to status[62:61]. P2i Lab (ramheld): at a reset.
	"P2-;",
	"P2O[102:101],NE2000 Network,Off,300h IRQ 3,300h IRQ 9;",
	"h2P2O[109:107],NE2000 Address,Auto,1,2,3,4,5,6,7;", // P2i Lab, 2026-12-26: Auto: the one that netbridge on the ARM side gives
	"P2-;",
`ifdef P2I_CORE_486
	// P2i Lab, 2026-12-04: the 486 core (P2I_CORE_486): Intel486 durations always, at the DX2-66 rate or
	// at the DX-33 one (a DX2-66 with its Turbo button off, hence the line Turbo On / Off); no Fast setting,
	// no CPU Speed throttle.
	"P2O[104],Turbo,On (486DX2-66),Off (486DX-33);",
`elsif P2I_CORE_FAST
	// P2i Lab, 2026-12-04: the Fast core (P2I_CORE_FAST): no Intel486 durations, so no CPU Timing line.
	"P2O[100:98],CPU Speed,Full,56 MHz,30 MHz,15 MHz,6 MHz,5 MHz,4 MHz,3 MHz;",
`else
	"P2O[100:98],CPU Speed,Full,56 MHz,30 MHz,15 MHz,6 MHz,5 MHz,4 MHz,3 MHz;",
	"P2O[106:105],CPU Timing,Fast,486DX-33,486DX2-66;", // P2i Lab: Intel486 durations (CPU Speed is then unused)
`endif
	"P2O[96],L1 Cache,On,Off;",
	"P2O[97],x87 FPU,On,Off (at reset);",
	"P2O[95],CPU Pipeline,Fast,Compatible;",
	"P2-;",
  "P2OCE,Joystick Type,2 Buttons,4 Buttons,Gravis Pro,None,CH Flightst., Thrustmaster;",
	"P2oFG,Joystick Mode,2 Joysticks,2 Sticks,2 Wheels,4-axes Wheel;",
	"P2oQR,Joystick Axes,Timed,Count 8+141,Count 0+256,Count 6+256;",
	"P2oH,Joystick 1,Enabled,Disabled;",
	"P2oI,Joystick 2,Enabled,Disabled;",
	"h0P3,MT32-pi;",
	"h0P3-;",
	"h0P3O[85],Use MT32-pi,Yes,No;",
	"h0P3O[94:93],Show Info,No,Yes,LCD-On(non-FB),LCD-Auto(non-FB);",
	"h0P3-;",
	"h0P3-,Default Config:;",
	"h0P3O[86],Synth,FluidSynth,Munt;",
	"h0P3O[88:87],Munt ROM,MT-32 v1,MT-32 v2,CM-32L;",
	"h0P3O[92:89],SoundFont,0,1,2,3,4,5,6,7;",
	"h0P3-;",
	"h0P3R[84],Reset Hanging Notes;",
`ifdef P2I_CORE_486
	"-,z486dx2    66 MHz;",                                            // P2i Lab, 2027-01-01: which core this is (the MiSTer knows it only as Z486)
`elsif P2I_CORE_FAST
	"-,z586    105 MHz;",
`else
	"-;",
`endif
	"R0,Reset and apply HDD;",
	"I,",
	"MT32-pi: SoundFont #0,",
	"MT32-pi: SoundFont #1,",
	"MT32-pi: SoundFont #2,",
	"MT32-pi: SoundFont #3,",
	"MT32-pi: SoundFont #4,",
	"MT32-pi: SoundFont #5,",
	"MT32-pi: SoundFont #6,",
	"MT32-pi: SoundFont #7,",
	"MT32-pi: MT-32 v1,",
	"MT32-pi: MT-32 v2,",
	"MT32-pi: CM-32L,",
	"MT32-pi: Unknown mode;",
	"V,v",`BUILD_DATE
};

wire        clk_sys;
wire        clk_sdram;
wire        pll_locked;
wire        reset_async = RESET | ~pll_locked;
wire        core_soft_reset_req;
wire        reset_req = buttons[1] | status[0];
reg  [2:0]  reset_sync_r = 3'b111;

wire [127:0] status;
`ifdef P2I_CORE_486
wire  [2:0] cpu_speed_osd = 3'd0;         // P2i Lab: the 486 core times every instruction (the throttle unused)
`else
wire  [2:0] cpu_speed_osd = status[100:98]; // status[9:8]: the video flags, as in ao486
`endif
wire  [1:0] buttons;
wire [10:0] ps2_key;
wire [24:0] ps2_mouse;
wire [15:0] ps2_mouse_ext;
wire        ps2_kbd_clk_out;
wire        ps2_kbd_data_out;
wire        ps2_kbd_clk_in;
wire        ps2_kbd_data_in;
wire        ps2_mouse_clk_out;
wire        ps2_mouse_data_out;
wire        ps2_mouse_clk_in;
wire        ps2_mouse_data_in;

wire        core_ce_pixel;
wire  [7:0] core_r;
wire  [7:0] core_g;
wire  [7:0] core_b;
wire        core_hs;
wire        core_vs;
wire        core_de;
wire        video_f60;
// SVGA framebuffer descriptor from vga.v (via system) -> MiSTer HPS framebuffer
wire [19:0] vga_start_addr;
wire  [8:0] vga_width;
wire [10:0] vga_height;
wire  [8:0] vga_stride;
wire  [3:0] vga_flags;
wire        vga_off;
wire  [7:0] vga_pal_a;
wire [17:0] vga_pal_d;
wire        vga_pal_we;
wire  [7:0] clean_r;
wire  [7:0] clean_g;
wire  [7:0] clean_b;
wire        clean_hs;
wire        clean_vs;
wire        clean_de;
wire  [7:0] gamma_r;
wire  [7:0] gamma_g;
wire  [7:0] gamma_b;
wire        gamma_hs;
wire        gamma_vs;
wire        gamma_de;
wire [15:0] core_audio_l;
wire [15:0] core_audio_r;
wire        core_active;
wire        core_bios_loaded;
wire        core_first_instruction;
wire  [7:0] core_dbg_uart_byte;
wire        core_dbg_uart_we;
wire  [8:0] sample_cms_l;
wire  [8:0] sample_cms_r;
wire [15:0] sample_sb_l;
wire [15:0] sample_sb_r;
wire [15:0] sample_opl_l;
wire [15:0] sample_opl_r;
wire        speaker_out;
wire        speaker_out_audio;
wire        sbp;
wire  [4:0] vol_master_l;
wire  [4:0] vol_master_r;
wire  [4:0] vol_voice_l;
wire  [4:0] vol_voice_r;
wire  [4:0] vol_cd_l;
wire  [4:0] vol_cd_r;
wire  [4:0] vol_midi_l;
wire  [4:0] vol_midi_r;
wire  [4:0] vol_line_l;
wire  [4:0] vol_line_r;
wire  [1:0] vol_spk;
wire  [4:0] vol_en;
reg  [16:0] spk_out;
wire        dummy_sd_clk;
wire        dummy_sd_cmd;
wire  [3:0] dummy_sd_dat;
wire  [8:0] unused_mouse_host_cmd;
wire [35:0] ext_bus;
wire [21:0] gamma_bus;
wire [12:0] arx;
wire [12:0] ary;
wire        mt32_available;
wire        mt32_newmode;
wire [15:0] status_menumask = {13'd0, status[102:101] != 2'd0, mt32_newmode, mt32_available};
wire [127:0] status_in = 128'd0;
wire        status_set = 1'b0;
wire        info_req;
wire [7:0]  info;
wire [2:0]  ps2_kbd_led_status = 3'b000;
wire [2:0]  ps2_kbd_led_use = 3'b000;
wire        video_rotated = 1'b0;
wire        new_vmode = status[4];
wire [31:0] joystick_0;
wire [31:0] joystick_1;
wire [31:0] joystick_2;
wire [31:0] joystick_3;
wire [31:0] joystick_4;
wire [31:0] joystick_5;
wire [15:0] joystick_l_analog_0;
wire [15:0] joystick_l_analog_1;
wire [15:0] joystick_l_analog_2;
wire [15:0] joystick_l_analog_3;
wire [15:0] joystick_l_analog_4;
wire [15:0] joystick_l_analog_5;
wire [15:0] joystick_r_analog_0;
wire [15:0] joystick_r_analog_1;
wire [15:0] joystick_r_analog_2;
wire [15:0] joystick_r_analog_3;
wire [15:0] joystick_r_analog_4;
wire [15:0] joystick_r_analog_5;
wire [7:0]  paddle_0;
wire [7:0]  paddle_1;
wire [7:0]  paddle_2;
wire [7:0]  paddle_3;
wire [7:0]  paddle_4;
wire [7:0]  paddle_5;
wire [8:0]  spinner_0;
wire [8:0]  spinner_1;
wire [8:0]  spinner_2;
wire [8:0]  spinner_3;
wire [8:0]  spinner_4;
wire [8:0]  spinner_5;

// PC gameport joystick mapping, based on ao486.
reg  [1:0]  joystick_dis;
wire [13:0] joystick_dig_1;
wire [13:0] joystick_dig_2;
wire [15:0] joystick_ana_1;
wire [15:0] joystick_ana_2;
wire [2:0]  joystick_mode;
wire [1:0]  joystick_timed;

reg  [7:0]  ja_1x;
reg  [7:0]  ja_1y;
reg  [7:0]  ja_2x;
reg  [7:0]  ja_2y;
reg  [13:0] dig_mask;

always @(*) begin
    ja_1x = joystick_l_analog_0[7:0];
    ja_1y = joystick_l_analog_0[15:8];
    ja_2x = joystick_l_analog_1[7:0];
    ja_2y = joystick_l_analog_1[15:8];

    dig_mask = 14'h3FFF;
    joystick_dis = status[50:49];

    case (status[48:47])
        2'd1: begin
            // 2 Sticks: use player 1 right stick as joystick 2 axes.
            ja_2x = joystick_r_analog_0[7:0];
            ja_2y = joystick_r_analog_0[15:8];
            joystick_dis[1] = status[49];
        end

        2'd2: begin
            // 2 Wheels: combine left/right pedal axes and mask digital directions.
            ja_1y = 8'd0;
            if (joystick_l_analog_0[15]) ja_1y = joystick_l_analog_0[15:8];
            if (joystick_r_analog_0[15]) ja_1y = ja_1y - joystick_r_analog_0[15:8];

            ja_2y = 8'd0;
            if (joystick_l_analog_1[15]) ja_2y = joystick_l_analog_1[15:8];
            if (joystick_r_analog_1[15]) ja_2y = ja_2y - joystick_r_analog_1[15:8];

            dig_mask[3:0] = 4'd0;
        end

        2'd3: begin
            // 4-axes Wheel: use right stick for extra axes and mask digital directions.
            ja_1y = joystick_l_analog_0[15] ? {joystick_l_analog_0[14:8] + 7'd63, 1'b0} : 8'd127;
            ja_2y = joystick_r_analog_0[15] ? {joystick_r_analog_0[14:8] + 7'd63, 1'b0} : 8'd127;
            ja_2x = joystick_r_analog_0[7]  ? {joystick_r_analog_0[6:0]  + 7'd63, 1'b0} : 8'd127;

            dig_mask[3:0] = 4'd0;
            joystick_dis[1] = status[49];
        end

        default: begin
            // 2 Joysticks.
        end
    endcase
end

assign joystick_dig_1  = joystick_0[13:0] & dig_mask;
assign joystick_dig_2  = status[47] ? 14'd0 : (joystick_1[13:0] & dig_mask);
assign joystick_ana_1  = {ja_1y, ja_1x};
assign joystick_ana_2  = {ja_2y, ja_2x};
assign joystick_mode   = status[14:12];
assign joystick_timed  = status[59:58];

wire        forced_scandoubler;
wire        direct_video;
wire        ioctl_download;
wire [15:0] ioctl_index;
wire        ioctl_wr;
wire [26:0] ioctl_addr;
wire [15:0] ioctl_dout;
wire        ioctl_wait;
wire        ioctl_upload;
wire        ioctl_rd;
wire [31:0] ioctl_file_ext;
wire [15:0] sdram_sz;
wire [1:0] detected_ram_size = |sdram_sz[1:0] ? sdram_sz[1:0] : 2'd1;
// RAM Size lists 64MB first so a cleared status (no saved config) gives
// 64MB; the option index is the 0-3 = 16/32/64/128MB size code plus 2.
wire [1:0] selected_ram_size = status[62:61] + 2'd2;
wire [1:0] configured_ram_size = selected_ram_size > detected_ram_size
                               ? detected_ram_size : selected_ram_size;
wire [64:0] rtc;
wire [32:0] timestamp;
wire [7:0]  uart_mode;
wire [31:0] uart_speed;
wire        debug_uart_tx;
wire        debug_uart_busy;
wire        mpu_uart_tx;

// The MiSTer's serial line by the UART mode of the MiSTer menu (the core gets 0 none, 1 PPP /
// modem / UDP, 2 console, 3 MIDI, 6 SNI): COM1 for 1 and 2, the MPU-401's MIDI output from 3 up
// (as ao486), z486's debug stream when no mode is set. P2i Lab, 2026-11-30.
wire        uart_midi_mode = (uart_mode >= 8'd3);
wire        uart_com1_mode = (uart_mode == 8'd1) || (uart_mode == 8'd2);
wire        com1_tx, com1_rts_n, com1_dtr_n;
reg         com1_turbo;
always @(posedge clk_sys) com1_turbo <= (uart_speed > 32'd115200);
reg   [7:0] debug_uart_data;
reg         debug_uart_wr;
reg   [7:0] debug_uart_fifo [0:255];
reg   [7:0] debug_uart_fifo_wr;
reg   [7:0] debug_uart_fifo_rd;
reg   [8:0] debug_uart_fifo_count;
reg         debug_uart_enqueue;
reg         debug_uart_dequeue;
reg         debug_uart_banner_active;
reg   [4:0] debug_uart_banner_index;
reg         debug_uart_reset_d;
wire [15:0] mgmt_din;
wire [15:0] mgmt_dout;
wire [15:0] mgmt_addr;
wire        mgmt_rd;
wire        mgmt_wr;
wire  [7:0] mgmt_req;

function [7:0] debug_banner_char;
	input [4:0] index;
	begin
		case(index)
			5'd0:  debug_banner_char = "Z";
			5'd1:  debug_banner_char = "3";
			5'd2:  debug_banner_char = "8";
			5'd3:  debug_banner_char = "6";
			5'd4:  debug_banner_char = " ";
			5'd5:  debug_banner_char = "s";
			5'd6:  debug_banner_char = "t";
			5'd7:  debug_banner_char = "a";
			5'd8:  debug_banner_char = "r";
			5'd9:  debug_banner_char = "t";
			5'd10: debug_banner_char = 8'h0D;
			default: debug_banner_char = 8'h0A;
		endcase
	end
endfunction

assign gamma_bus = 'z;
pll pll
(
	.refclk   (CLK_50M),
	.rst      (1'b0),
	.outclk_0 (clk_sys),
	.outclk_1 (clk_sdram),
	.locked   (pll_locked)
);

always @(posedge clk_sys or posedge reset_async) begin
	if (reset_async)
		reset_sync_r <= 3'b111;
	else if (reset_req)
		reset_sync_r <= 3'b111;
	else
		reset_sync_r <= {reset_sync_r[1:0], 1'b0};
end

hps_io #(
	.CONF_STR(CONF_STR),
	.CONF_STR_BRAM(1),		// P2i Lab (cfgrom, space only, 2026-12-23): the menu's text in a memory block, not in logic (keep it below 2,048 bytes)
	.PS2DIV(2000),
	.PS2WE(1),
	.WIDE(1)
) hps_io
(
	.clk_sys           (clk_sys),
	.HPS_BUS           (HPS_BUS),
	.joystick_0        (joystick_0),
	.joystick_1        (joystick_1),
	.joystick_2        (joystick_2),
	.joystick_3        (joystick_3),
	.joystick_4        (joystick_4),
	.joystick_5        (joystick_5),
	.joystick_l_analog_0(joystick_l_analog_0),
	.joystick_l_analog_1(joystick_l_analog_1),
	.joystick_l_analog_2(joystick_l_analog_2),
	.joystick_l_analog_3(joystick_l_analog_3),
	.joystick_l_analog_4(joystick_l_analog_4),
	.joystick_l_analog_5(joystick_l_analog_5),
	.joystick_r_analog_0(joystick_r_analog_0),
	.joystick_r_analog_1(joystick_r_analog_1),
	.joystick_r_analog_2(joystick_r_analog_2),
	.joystick_r_analog_3(joystick_r_analog_3),
	.joystick_r_analog_4(joystick_r_analog_4),
	.joystick_r_analog_5(joystick_r_analog_5),
	.joystick_0_rumble (16'd0),
	.joystick_1_rumble (16'd0),
	.joystick_2_rumble (16'd0),
	.joystick_3_rumble (16'd0),
	.joystick_4_rumble (16'd0),
	.joystick_5_rumble (16'd0),
	.paddle_0          (paddle_0),
	.paddle_1          (paddle_1),
	.paddle_2          (paddle_2),
	.paddle_3          (paddle_3),
	.paddle_4          (paddle_4),
	.paddle_5          (paddle_5),
	.spinner_0         (spinner_0),
	.spinner_1         (spinner_1),
	.spinner_2         (spinner_2),
	.spinner_3         (spinner_3),
	.spinner_4         (spinner_4),
	.spinner_5         (spinner_5),
	.status            (status),
	.buttons           (buttons),
	.ps2_key           (ps2_key),
	.ps2_kbd_clk_out   (ps2_kbd_clk_out),
	.ps2_kbd_data_out  (ps2_kbd_data_out),
	.ps2_kbd_clk_in    (ps2_kbd_clk_in),
	.ps2_kbd_data_in   (ps2_kbd_data_in),
	.ps2_kbd_led_status(ps2_kbd_led_status),
	.ps2_kbd_led_use   (ps2_kbd_led_use),
	.ps2_mouse_clk_out (ps2_mouse_clk_out),
	.ps2_mouse_data_out(ps2_mouse_data_out),
	.ps2_mouse_clk_in  (ps2_mouse_clk_in),
	.ps2_mouse_data_in (ps2_mouse_data_in),
	.ps2_mouse         (ps2_mouse),
	.ps2_mouse_ext     (ps2_mouse_ext),
	.forced_scandoubler(forced_scandoubler),
	.direct_video      (direct_video),
	.video_rotated     (video_rotated),
	.new_vmode         (new_vmode),
	.gamma_bus         (gamma_bus),
	.status_in         (status_in),
	.status_set        (status_set),
	.status_menumask   (status_menumask),
	.info_req          (info_req),
	.info              (info),
	.ioctl_download    (ioctl_download),
	.ioctl_index       (ioctl_index),
	.ioctl_wr          (ioctl_wr),
	.ioctl_addr        (ioctl_addr),
	.ioctl_dout        (ioctl_dout),
	.ioctl_upload      (ioctl_upload),
	.ioctl_upload_req  (1'b0),
	.ioctl_upload_index(8'd0),
	.ioctl_din         (16'd0),
	.ioctl_rd          (ioctl_rd),
	.ioctl_file_ext    (ioctl_file_ext),
	.ioctl_wait        (ioctl_wait),
	.sdram_sz          (sdram_sz),
	.RTC               (rtc),
	.TIMESTAMP         (timestamp),
	.uart_mode         (uart_mode),
	.uart_speed        (uart_speed),
	.EXT_BUS           (ext_bus)
);

hps_ext hps_ext
(
    .clk_sys           (clk_sys),
    .EXT_BUS           (ext_bus),

    .ext_din           (mgmt_din),
    .ext_dout          (mgmt_dout),
    .ext_addr          (mgmt_addr),
    .ext_rd            (mgmt_rd),
    .ext_wr            (mgmt_wr),

    .cdda_req          (cdda_req),
    .cdda_wr           (cdda_wr),
    .cdda_dout         (cdda_dout),

    .ext_midi          (),
    .ext_req           (mgmt_req),
    .ext_hotswap       (status[39:38])
);

wire guest_mem_busy;
wire [31:0] guest_mem0_addr;
wire [31:0] guest_mem0_din;
wire [31:0] guest_mem0_dout;
wire        guest_mem0_resp_valid;
wire  [3:0] guest_mem0_be;
wire  [7:0] guest_mem0_burstcount;
wire        guest_mem0_line_read;
wire        guest_mem0_ready;
wire        guest_mem0_valid;
wire        guest_mem0_write;
wire  [3:0] guest_mem0_src_v, guest_mem0_src_s;       // P2i Lab (bisel)
wire [67:0] guest_mem0_src_a;
wire [31:0] guest_mem1_addr;
wire [31:0] guest_mem1_din;
wire [31:0] guest_mem1_dout;
wire        guest_mem1_resp_valid;
wire  [3:0] guest_mem1_be;
wire  [7:0] guest_mem1_burstcount;
wire        guest_mem1_ready;
wire        guest_mem1_valid;
wire        guest_mem1_write;

split_sdram_backend #(
	.FREQ(CLOCK_RATE_HZ),
	.HAS_DQM(1'b0),
	.FAST_GRADE(1'b1),
	.SRC_BANK(1'b1)                 // P2i Lab (bisel)
) de10_guest_memory (
	.clk(clk_sys),
	.reset(reset_sync_r[2]),
	.refresh_allowed(1'b1),
	.sdram_size(sdram_sz[1:0]),
	.busy(guest_mem_busy),
	.mem0_valid(guest_mem0_valid),
	.mem0_ready(guest_mem0_ready),
	.mem0_write(guest_mem0_write),
	.mem0_addr(guest_mem0_addr),
	.mem0_din(guest_mem0_din),
	.mem0_dout(guest_mem0_dout),
	.mem0_resp_valid(guest_mem0_resp_valid),
	.mem0_be(guest_mem0_be),
	.mem0_burstcount(guest_mem0_burstcount),
	.mem0_wrap(guest_mem0_line_read),
	.mem0_src_v(guest_mem0_src_v),
	.mem0_src_s(guest_mem0_src_s),
	.mem0_src_a(guest_mem0_src_a),
	.mem1_valid(guest_mem1_valid),
	.mem1_ready(guest_mem1_ready),
	.mem1_write(guest_mem1_write),
	.mem1_addr(guest_mem1_addr),
	.mem1_din(guest_mem1_din),
	.mem1_dout(guest_mem1_dout),
	.mem1_resp_valid(guest_mem1_resp_valid),
	.mem1_be(guest_mem1_be),
	.mem1_burstcount(guest_mem1_burstcount),
	.sdram_dq(SDRAM_DQ),
	.sdram_a(SDRAM_A),
	.sdram_ba(SDRAM_BA),
	.sdram_dqm({SDRAM_DQMH, SDRAM_DQML}),
	.sdram_nwe(SDRAM_nWE),
	.sdram_nras(SDRAM_nRAS),
	.sdram_ncas(SDRAM_nCAS),
	.sdram_ncs(SDRAM_nCS),
	.sdram_cke(SDRAM_CKE)
);

system #(
	.SYS_FREQ(CLOCK_RATE_HZ),
	.DCACHE_SET_BITS(DCACHE_SET_BITS),
	.DCACHE_LINE_WRAP(DCACHE_LINE_WRAP),
	.ICACHE_SET_BITS(ICACHE_SET_BITS),
	.ENABLE_X87(ENABLE_X87),
	.ENABLE_CMS(ENABLE_CMS),
	.ENABLE_SHARED_MAILBOX(1'b1),
	// DE10-Nano deliberately remains the PC-only build.
	.ENABLE_VOODOO(1'b0)
) core (
	.clk_sys             (clk_sys),
	.reset               (reset_sync_r[2]),
	.hps_apply_reset     (status[0]),
	.software_reset      (core_soft_reset_req),
	.clock_rate          (CLOCK_RATE_HZ),

	.fdd_request         (mgmt_req[7:6]),
	.ide0_request        (mgmt_req[2:0]),
	.ide1_request        (mgmt_req[5:3]),
	.floppy_wp           (status[2:1]),
	.joystick_dis        (joystick_dis),
	.joystick_dig_1      (joystick_dig_1),
	.joystick_dig_2      (joystick_dig_2),
	.joystick_ana_1      (joystick_ana_1),
	.joystick_ana_2      (joystick_ana_2),
	.joystick_mode       (joystick_mode),
	.joystick_timed      (joystick_timed),

	.mgmt_address        (mgmt_addr),
	.mgmt_read           (mgmt_rd),
	.mgmt_readdata       (mgmt_din),
	.mgmt_write          (mgmt_wr),
	.mgmt_writedata      (mgmt_dout),

	.ext_mem_busy        (guest_mem_busy),
	.ext_mem0_addr       (guest_mem0_addr),
	.ext_mem0_din        (guest_mem0_din),
	.ext_mem0_dout       (guest_mem0_dout),
	.ext_mem0_resp_valid (guest_mem0_resp_valid),
	.ext_mem0_line_dout  (128'd0),
	.ext_mem0_line_resp_valid(1'b0),
	.ext_mem0_be         (guest_mem0_be),
	.ext_mem0_burstcount (guest_mem0_burstcount),
	.ext_mem0_line_read  (guest_mem0_line_read),
	.ext_mem0_ready      (guest_mem0_ready),
	.ext_mem0_valid      (guest_mem0_valid),
	.ext_mem0_write      (guest_mem0_write),
	.ext_mem0_src_v      (guest_mem0_src_v),
	.ext_mem0_src_s      (guest_mem0_src_s),
	.ext_mem0_src_a      (guest_mem0_src_a),
	.ext_mem1_addr       (guest_mem1_addr),
	.ext_mem1_din        (guest_mem1_din),
	.ext_mem1_dout       (guest_mem1_dout),
	.ext_mem1_resp_valid (guest_mem1_resp_valid),
	.ext_mem1_be         (guest_mem1_be),
	.ext_mem1_burstcount (guest_mem1_burstcount),
	.ext_mem1_ready      (guest_mem1_ready),
	.ext_mem1_valid      (guest_mem1_valid),
	.ext_mem1_write      (guest_mem1_write),

	.ddram_busy          (DDRAM_BUSY),
	.ddram_burstcnt      (DDRAM_BURSTCNT),
	.ddram_addr          (DDRAM_ADDR),
	.ddram_dout          (DDRAM_DOUT),
	.ddram_dout_ready    (DDRAM_DOUT_READY),
	.ddram_rd            (DDRAM_RD),
	.ddram_din           (DDRAM_DIN),
	.ddram_be            (DDRAM_BE),
	.ddram_we            (DDRAM_WE),

	.sd_clk              (dummy_sd_clk),
	.sd_cmd              (dummy_sd_cmd),
	.sd_dat              (dummy_sd_dat),

	.ioctl_download      (ioctl_download),
	.ioctl_index         (ioctl_index),
	.ioctl_wr            (ioctl_wr),
	.ioctl_addr          (ioctl_addr),
	.ioctl_dout          (ioctl_dout),
	.ioctl_wait          (ioctl_wait),
	.img_mounted         (1'b0),
	.img_readonly        (1'b0),
	.img_size            (64'd0),
	.img_lba             (),
	.img_blk_cnt         (),
	.img_rd              (),
	.img_wr              (),
	.img_ack             (1'b0),
	.img_buff_addr       (),
	.img_buff_din        (16'd0),
	.img_buff_dout       (),
	.img_buff_wr         (),

	.ps2_mouseclk_in     (ps2_mouse_clk_out),
	.ps2_mousedat_in     (ps2_mouse_data_out),
	.ps2_mouseclk_out    (ps2_mouse_clk_in),
	.ps2_mousedat_out    (ps2_mouse_data_in),
	.ps2_kbclk_in        (ps2_kbd_clk_out),
	.ps2_kbdat_in        (ps2_kbd_data_out),
	.ps2_kbclk_out       (ps2_kbd_clk_in),
	.ps2_kbdat_out       (ps2_kbd_data_in),
	.mouse_data          (8'd0),
	.mouse_data_valid    (1'b0),
	.mouse_host_cmd      (unused_mouse_host_cmd),
	.mouse_host_cmd_clear(1'b0),
	.zsst_host_req_valid (),
	.zsst_host_req_ready (1'b0),
	.zsst_host_address   (),
	.zsst_host_writedata (),
	.zsst_host_byteenable(),
	.zsst_host_write     (),
	.zsst_host_rsp_valid (1'b0),
	.zsst_host_rsp_ready (),
	.zsst_host_readdata  (32'd0),
	.zsst_host_error     (1'b0),
	.zsst_memory_enable  (),
	.zsst_init_enable    (),

	.dbg_uart_byte       (core_dbg_uart_byte),
	.dbg_uart_we         (core_dbg_uart_we),
   .mpu_uart_tx         (mpu_uart_tx),
	.com1_rx             (uart_com1_mode ? UART_RXD : 1'b1),
	.com1_tx             (com1_tx),
	.com1_cts_n          (uart_com1_mode ? UART_CTS : 1'b1),
	.com1_dsr_n          (uart_com1_mode ? UART_DSR : 1'b1),
	.com1_dcd_n          (uart_com1_mode ? UART_DSR : 1'b1),
	.com1_rts_n          (com1_rts_n),
	.com1_dtr_n          (com1_dtr_n),
	.com1_turbo          (com1_turbo),
	.ne2000_mode         (status[102:101]),
	.ne2000_addr         (status[109:107]),
	.dbg_sd_avm_address  (),
	.dbg_sd_avm_writedata(),
	.dbg_sd_avm_write    (),
	.dbg_sd_avm_wait     (),
	.dbg_sd_avm_accept   (),
	.dbg_mm_addr         (),
	.dbg_mm_din          (),
	.dbg_mm_dout         (),
	.dbg_mm_valid        (),
	.dbg_mm_write        (),
	.dbg_mm_ready        (),
	.dbg_mm_resp_valid   (),
	.dbg_mem_address     (),
	.dbg_mem_din         (),
	.dbg_mem_dout        (),
	.dbg_mem_valid       (),
	.dbg_mem_we          (),
	.dbg_mem_ready       (),
	.dbg_mem_resp_valid  (),
	.dbg_avm_address     (),
	.dbg_avm_readdata    (),
	.dbg_avm_ready       (),
	.dbg_avm_resp_valid  (),
	.dbg_cpu_din_z       (),

	.bootcfg             (status[37:32]),
	.ram_size            (configured_ram_size),
	.uma_ram             (1'b0),
	.cpu_speed_osd      (cpu_speed_osd),
`ifdef P2I_CORE_486
	.pace_sel           (status[104] ? 2'd1 : 2'd2),                  // Turbo Off: 486DX-33 (1); On: 486DX2-66 (2)
`elsif P2I_CORE_FAST
	.pace_sel           (2'd0),                                      // Fast: no Intel486 durations
`else
	.pace_sel           ((status[106:105] == 2'd3) ? 2'd0 : status[106:105]),
`endif
	.fast_off           (status[95]),
	.cache_off          (status[96]),
	.x87_off            (status[97]),
	.syscfg              (),

	.video_ce            (core_ce_pixel),
	.video_blank_n       (core_de),
	.video_hsync         (core_hs),
	.video_vsync         (core_vs),
	.video_r             (core_r),
	.video_g             (core_g),
	.video_b             (core_b),
	.video_f60           (video_f60),
	.video_border        (status[55]),   // OSD "Border" (oN), on ao486's bit; hidden by default as there
	.video_scanline_req  (1'b0),
	.video_scanline_ready(),
	.video_scanline_frame_start(1'b0),
	.video_scanline_y    (11'd0),
	.video_scanline_width(),
	.video_scanline_height(),
	.video_native_frames(),
	.video_scanline_done (),

	// SVGA framebuffer descriptor (vga.v) -> MiSTer HPS framebuffer (below)
	.video_start_addr    (vga_start_addr),
	.video_width         (vga_width),
	.video_height        (vga_height),
	.video_stride        (vga_stride),
	.video_flags         (vga_flags),
	.video_off           (vga_off),
	.video_pal_a         (vga_pal_a),
	.video_pal_d         (vga_pal_d),
	.video_pal_we        (vga_pal_we),

	.clk_audio           (CLK_AUDIO),
	.sample_cms_l        (sample_cms_l),
	.sample_cms_r        (sample_cms_r),
	.sample_sb_l         (sample_sb_l),
	.sample_sb_r         (sample_sb_r),
	.sample_opl_l        (sample_opl_l),
	.sample_opl_r        (sample_opl_r),
	.sound_fm_mode       (~status[60]),
	.sound_cms_en        (1'b0),
	.speaker_out         (speaker_out),
	.sbp                 (sbp),
	.vol_master_l        (vol_master_l),
	.vol_master_r        (vol_master_r),
	.vol_voice_l         (vol_voice_l),
	.vol_voice_r         (vol_voice_r),
	.vol_cd_l            (vol_cd_l),
	.vol_cd_r            (vol_cd_r),
	.vol_midi_l          (vol_midi_l),
	.vol_midi_r          (vol_midi_r),
	.vol_line_l          (vol_line_l),
	.vol_line_r          (vol_line_r),
	.vol_spk             (vol_spk),
	.vol_en              (vol_en),

	.debug_boot_stage    (),
	.debug_sd_error      (),
	.debug_bios_loaded   (core_bios_loaded),
	.debug_vga_bios_sig_bad(),
	.debug_vga_bios_sig_checked(),
	.debug_first_instruction(core_first_instruction),
	.debug_post_code     (),
	.debug_post_write    (),

	.cpu_pe              (),
	.cpu_vm              (),
	.cpu_cs              (),
	.cpu_eip             (),
	.cpu_cs_base         ()
	);

synchronizer speaker_out_sync (
	.clk(CLK_AUDIO),
	.in(speaker_out),
	.out(speaker_out_audio)
);

always @(posedge CLK_AUDIO) begin
	reg [16:0] spk;
	spk <= {2'b00, {3'b000, speaker_out_audio} << status[19:18], 11'd0};
	spk_out <= spk >> ~vol_spk;
end

// CD-DA (Redbook CD audio): the HPS streams audio sectors via hps_ext when
// cdda_req is asserted; cdda buffers them and resamples to 44.1 kHz. Real CD
// volume (vol_cd) is applied in sb_volume below, so the module's own VOLUME is
// left at full scale (matches ao486).
wire        cdda_req;
wire        cdda_wr;
wire [31:0] cdda_dout;
wire [15:0] cdda_l;
wire [15:0] cdda_r;

cdda #(24576000) cdda_inst
(
	.CLK       (clk_sys),
	.CDDA_REQ  (cdda_req),
	.CDDA_WR   (cdda_wr),
	.CDDA_DATA (cdda_dout),
	.VOLUME_L  (4'b1111),
	.VOLUME_R  (4'b1111),
	.CLK_AUDIO (CLK_AUDIO),
	.AUDIO_L   (cdda_l),
	.AUDIO_R   (cdda_r)
);

wire  [4:0] vol_mt32_l = ~status[25] ? vol_midi_l : vol_en[4] ? vol_line_l : 5'd0;
wire  [4:0] vol_mt32_r = ~status[25] ? vol_midi_r : vol_en[3] ? vol_line_r : 5'd0;

core_mix core_mix_inst
(
	.clk        (CLK_AUDIO),
	.sbp        (sbp),
	.volumes_in ({vol_master_l, vol_master_r,
	              vol_voice_l,  vol_voice_r,
	              vol_midi_l,   vol_midi_r,
	              vol_cd_l,     vol_cd_r,
	              vol_mt32_l,   vol_mt32_r}),
	.sb_l       (sample_sb_l),
	.sb_r       (sample_sb_r),
	.opl_l      (sample_opl_l),
	.opl_r      (sample_opl_r),
	.cd_l       (cdda_l),
	.cd_r       (cdda_r),
	.mt32_l     (mt32_i2s_l),
	.mt32_r     (mt32_i2s_r),
	.base_l     ({2'b00, spk_out} + {5'b00000, sample_cms_l, sample_cms_l[8:4]}),
	.base_r     ({2'b00, spk_out} + {5'b00000, sample_cms_r, sample_cms_r[8:4]}),
	.swap       (status[56]),
	.cd_en_l    (vol_en[2]),
	.cd_en_r    (vol_en[1]),
	.mt32_mute  (mt32_mute),
	.comp       (status[21:20]),
	.out_l      (core_audio_l),
	.out_r      (core_audio_r)
);

always @(*) begin
	debug_uart_enqueue = 1'b0;
	debug_uart_dequeue = 1'b0;

	if (debug_uart_banner_active && debug_uart_fifo_count != 9'd256)
		debug_uart_enqueue = 1'b1;
	else if (core_dbg_uart_we && debug_uart_fifo_count != 9'd256)
		debug_uart_enqueue = 1'b1;

	if (!debug_uart_busy && !debug_uart_wr && debug_uart_fifo_count != 9'd0)
		debug_uart_dequeue = 1'b1;
end

always @(posedge clk_sys) begin
	if (reset_sync_r[2]) begin
		debug_uart_data <= 8'd0;
		debug_uart_wr <= 1'b0;
		debug_uart_fifo_wr <= 8'd0;
		debug_uart_fifo_rd <= 8'd0;
		debug_uart_fifo_count <= 9'd0;
		debug_uart_banner_active <= 1'b0;
		debug_uart_banner_index <= 5'd0;
		debug_uart_reset_d <= 1'b1;
	end else begin
		debug_uart_wr <= 1'b0;
		debug_uart_reset_d <= 1'b0;

		if (debug_uart_reset_d) begin
			debug_uart_banner_active <= 1'b1;
			debug_uart_banner_index <= 5'd0;
		end

		if (debug_uart_dequeue) begin
			debug_uart_data <= debug_uart_fifo[debug_uart_fifo_rd];
			debug_uart_fifo_rd <= debug_uart_fifo_rd + 8'd1;
			debug_uart_wr <= 1'b1;
		end

		if (debug_uart_enqueue) begin
			debug_uart_fifo[debug_uart_fifo_wr] <= debug_uart_banner_active ? debug_banner_char(debug_uart_banner_index) : core_dbg_uart_byte;
			debug_uart_fifo_wr <= debug_uart_fifo_wr + 8'd1;
			if (debug_uart_banner_active) begin
				if (debug_uart_banner_index == 5'd11)
					debug_uart_banner_active <= 1'b0;
				debug_uart_banner_index <= debug_uart_banner_index + 5'd1;
			end
		end

		case ({debug_uart_enqueue, debug_uart_dequeue})
			2'b10: debug_uart_fifo_count <= debug_uart_fifo_count + 9'd1;
			2'b01: debug_uart_fifo_count <= debug_uart_fifo_count - 9'd1;
			default: debug_uart_fifo_count <= debug_uart_fifo_count;
		endcase
	end
end

uart_tx_V2 debug_uart_tx_i
(
	.clk                (clk_sys),
	.din                (debug_uart_data),
	.wr_en              (debug_uart_wr),
	.tx_busy            (debug_uart_busy),
	.tx_p               (debug_uart_tx)
);
defparam debug_uart_tx_i.clk_freq = CLOCK_RATE_HZ;
defparam debug_uart_tx_i.uart_freq = 115200;

// ao486 runs the raw VGA stream through the MiSTer helper blocks before handing
// it to sys_top. Do the same here instead of feeding raw sync/DE directly.
video_cleaner video_cleaner
(
	.clk_vid            (clk_sys),
	.ce_pix             (core_ce_pixel),

	.R                  (core_r),
	.G                  (core_g),
	.B                  (core_b),

	.HSync              (core_hs),
	.VSync              (core_vs),
	.DE_in              (core_de),

	.VGA_R              (clean_r),
	.VGA_G              (clean_g),
	.VGA_B              (clean_b),
	.VGA_VS             (clean_vs),
	.VGA_HS             (clean_hs),
	.DE_out             (clean_de)
);

gamma_fast gamma
(
	.clk_vid            (clk_sys),
	.ce_pix             (core_ce_pixel),

	.gamma_bus          (gamma_bus),

	.HSync              (clean_hs),
	.VSync              (clean_vs),
	.DE                 (clean_de),
	.RGB_in             ({clean_r, clean_g, clean_b}),

	.HSync_out          (gamma_hs),
	.VSync_out          (gamma_vs),
	.DE_out             (gamma_de),
	.RGB_out            ({gamma_r, gamma_g, gamma_b})
);

reg  [2:0] ar;
reg [11:0] arx_i;
reg [11:0] ary_i;
always @(posedge clk_sys) begin
	ar    <= status[23:22];
	arx_i <= (!ar) ? 12'd4 : (ar - 1'd1);
	ary_i <= (!ar) ? 12'd3 : 12'd0;
end

video_freak video_freak
(
	.CLK_VIDEO          (clk_sys),
	.CE_PIXEL           (core_ce_pixel),
	.VGA_VS             (gamma_vs),
	.HDMI_WIDTH         (HDMI_WIDTH),
	.HDMI_HEIGHT        (HDMI_HEIGHT),
	.VGA_DE             (),
	.VIDEO_ARX          (arx),
	.VIDEO_ARY          (ary),
	.VGA_DE_IN          (gamma_de),
	.ARX                (arx_i),
	.ARY                (ary_i),
	.CROP_SIZE          (12'd0),
	.CROP_OFF           (5'd0),
	.SCALE              ({1'b0, status[46:45]})
);

assign CLK_VIDEO     = clk_sys;
assign CE_PIXEL      = core_ce_pixel;
assign VIDEO_ARX     = arx;
assign VIDEO_ARY     = ary;
assign VGA_R         = mt32_lcd ? {{2{mt32_lcd_pix}}, gamma_r[7:2]} : gamma_r;
assign VGA_G         = mt32_lcd ? {{2{mt32_lcd_pix}}, gamma_g[7:2]} : gamma_g;
assign VGA_B         = mt32_lcd ? {{2{mt32_lcd_pix}}, gamma_b[7:2]} : gamma_b;
assign VGA_HS        = gamma_hs;
assign VGA_VS        = gamma_vs;
assign VGA_DE        = gamma_de;
assign VGA_F1        = 1'b0;
assign VGA_SL        = 2'b00;
assign VGA_SCALER    = 1'b1;
assign VGA_DISABLE   = 1'b0;
assign HDMI_FREEZE   = 1'b0;
assign HDMI_BLACKOUT = 1'b0;
assign HDMI_BOB_DEINT = 1'b0;
`ifdef MISTER_FB
// SVGA framebuffer: ET4000 linear hi-depth modes (8/16/24/32bpp, incl. mode 0x101
// 640x480x256) set vga_flags[1:0]!=0 with PELWIDTH(=vga_flags[2])=0, so fb_en=1 and
// pixels are read from DDR3 by the HPS scaler. Mapping mirrors ao486.sv. The CPU's
// DDR3 framebuffer WRITE path (the 0xA0000 banked window) is step 1; until then the
// descriptor is wired but the FB region is unwritten.
reg         fb_en;
reg  [31:0] fb_base;
reg  [11:0] fb_width;
reg  [11:0] fb_height;
reg  [13:0] fb_stride;
reg   [4:0] fb_fmt;
reg         fb_off;
reg         fb_force_60;
assign video_f60 = ~status[4] | fb_force_60;
always @(posedge clk_sys) begin
	fb_force_60 <= fb_en || (fb_width > 12'd760);
	fb_en       <= ~vga_flags[2] && |vga_flags[1:0];
	fb_base     <= {4'h3, 6'b111110, vga_start_addr, 2'b00};
	fb_width    <= (vga_flags[1:0] == 2'd3) ? 12'd640 : vga_flags[2] ? {vga_width, 2'b00} : {vga_width, 3'b000};
	fb_stride   <= {vga_stride, 3'b000};
	fb_height   <= vga_flags[3] ? {2'b0, vga_height[10:1]} : {1'b0, vga_height};   // undo vertical doublescan
	fb_fmt[2:0] <= (vga_flags[1:0] == 2'd3) ? 3'b101 : (vga_flags[1:0] == 2'd2) ? 3'b100 : 3'b011; // 011=8bpp 100=16bpp 101=24bpp
	fb_fmt[4:3] <= {~status[8], ~status[9]}; // ao486's BGR/RGB and 1555/565 controls, on its bits
	fb_off      <= vga_off;
end
assign FB_EN          = fb_en;
assign FB_FORMAT      = fb_fmt;
assign FB_WIDTH       = fb_width;
assign FB_HEIGHT      = fb_height;
assign FB_BASE        = fb_base;
assign FB_STRIDE      = fb_stride;
assign FB_FORCE_BLANK = fb_off;
`ifdef MISTER_FB_PALETTE
assign FB_PAL_CLK    = clk_sys;
assign FB_PAL_ADDR   = vga_pal_a;
assign FB_PAL_DOUT   = {vga_pal_d[17:12], vga_pal_d[17:16], vga_pal_d[11:6], vga_pal_d[11:10], vga_pal_d[5:0], vga_pal_d[5:4]};
assign FB_PAL_WR     = vga_pal_we;
`endif
`else
assign video_f60 = ~status[4];
`endif

assign LED_USER      = pll_locked;
assign LED_POWER     = {1'b1, core_bios_loaded};
assign LED_DISK      = {1'b1, core_first_instruction};
assign BUTTONS       = {core_soft_reset_req, 1'b0};

assign AUDIO_L       = core_audio_l;
assign AUDIO_R       = core_audio_r;
assign AUDIO_S       = 1'b1;
assign AUDIO_MIX     = status[44:43];

assign ADC_BUS       = 4'bzzzz;

assign SD_SCK        = 1'bz;
assign SD_MOSI       = 1'bz;
assign SD_CS         = 1'bz;

assign DDRAM_CLK     = clk_sys;
assign SDRAM_CLK     = clk_sdram;

assign UART_RTS      = uart_com1_mode & com1_rts_n;
// P2i Lab, 2026-12-04: P2I_NO_DEBUG_UART (set by the qsf of the MiSTer builds): z486's debug stream
// (the reset banner, the BIOS debug port and system.sv's stall watchdog) is not sent and the line
// idles when no UART mode is set; synthesis then drops that logic, which serves developers only
// (room for the x87). Simulation does not define the macro.
`ifdef P2I_NO_DEBUG_UART
assign UART_TXD      = uart_midi_mode ? mpu_uart_tx : uart_com1_mode ? com1_tx : 1'b1;
`else
assign UART_TXD      = uart_midi_mode ? mpu_uart_tx : uart_com1_mode ? com1_tx : debug_uart_tx;
`endif
assign UART_DTR      = uart_com1_mode & com1_dtr_n;

wire        mt32_reset    = status[84] | reset_sync_r[2] | core_soft_reset_req;
wire        mt32_disable  = status[85];
wire        mt32_mode_req = ~status[86];
wire  [1:0] mt32_rom_req  = status[88:87];
wire  [7:0] mt32_sf_req   = {4'd0, status[92:89]};
wire  [1:0] mt32_info     = status[94:93];
wire [15:0] mt32_i2s_r;
wire [15:0] mt32_i2s_l;
wire  [7:0] mt32_mode;
wire  [7:0] mt32_rom;
wire  [7:0] mt32_sf;
wire        mt32_lcd_en;
wire        mt32_lcd_pix;
wire        mt32_lcd_update;
wire        mt32_mute = mt32_available & mt32_disable;

mt32pi mt32pi_inst
(
	.CLK_AUDIO       (CLK_AUDIO),
	.CLK_VIDEO       (clk_sys),
	.CE_PIXEL        (core_ce_pixel),
	.VGA_VS          (gamma_vs),
	.VGA_DE          (gamma_de),
	.USER_IN         (USER_IN),
	.USER_OUT        (USER_OUT),
	.reset           (mt32_reset),
	.midi_tx         (mpu_uart_tx | mt32_mute),
	.midi_rx         (),
	.mt32_i2s_r      (mt32_i2s_r),
	.mt32_i2s_l      (mt32_i2s_l),
	.mt32_available  (mt32_available),
	.mt32_mode_req   (mt32_mode_req),
	.mt32_rom_req    (mt32_rom_req),
	.mt32_sf_req     (mt32_sf_req),
	.mt32_mode       (mt32_mode),
	.mt32_rom        (mt32_rom),
	.mt32_sf         (mt32_sf),
	.mt32_newmode    (mt32_newmode),
	.mt32_lcd_en     (mt32_lcd_en),
	.mt32_lcd_pix    (mt32_lcd_pix),
	.mt32_lcd_update (mt32_lcd_update)
);

reg       mt32_newmode_d = 1'b0;
reg       mt32_info_req = 1'b0;
reg [3:0] mt32_info_disp = 4'd0;
always @(posedge clk_sys) begin
	mt32_newmode_d <= mt32_newmode;
	mt32_info_req <= (mt32_newmode_d ^ mt32_newmode) && (mt32_info == 2'd1);

	mt32_info_disp <= (mt32_mode == 8'hA2) ? (4'd1 + mt32_sf[2:0]) :
	                  (mt32_mode == 8'hA1 && mt32_rom == 0) ? 4'd9 :
	                  (mt32_mode == 8'hA1 && mt32_rom == 1) ? 4'd10 :
	                  (mt32_mode == 8'hA1 && mt32_rom == 2) ? 4'd11 : 4'd12;

	if (mt32_reset) begin
		mt32_newmode_d <= mt32_newmode;
		mt32_info_req <= 1'b0;
	end
end
assign info_req = mt32_info_req;
assign info = {4'd0, mt32_info_disp};

reg [31:0] mt32_lcd_timeout = 32'd0;
reg        mt32_lcd_update_d = 1'b0;
reg        mt32_lcd_on = 1'b0;
always @(posedge clk_sys) begin
	mt32_lcd_update_d <= mt32_lcd_update;

	if (mt32_reset) begin
		mt32_lcd_timeout <= 32'd0;
		mt32_lcd_update_d <= mt32_lcd_update;
		mt32_lcd_on <= 1'b0;
	end
	else begin
		if (mt32_lcd_timeout != 0) mt32_lcd_timeout <= mt32_lcd_timeout - 1'd1;

		if (mt32_info == 2'd2) mt32_lcd_on <= 1'b1;
		else if (mt32_info != 2'd3) mt32_lcd_on <= 1'b0;
		else begin
			if (mt32_lcd_timeout == 0) mt32_lcd_on <= 1'b0;
			if (mt32_lcd_update_d ^ mt32_lcd_update) begin
				mt32_lcd_on <= 1'b1;
				mt32_lcd_timeout <= CLOCK_RATE_HZ * 2;
			end
		end
	end
end

wire mt32_lcd = mt32_lcd_on & mt32_lcd_en;

endmodule

// P2i Lab (audpost, space only, 2026-12-31): the volumes, the sum of the sources, the DC blocker, the compressor and the master volume, one channel
// a clock through one multiplier and one adder (before: all ten products kept, two sums of five terms, two blockers, two compressors). The same
// values; they stand one round of ten clocks (0.4 us) earlier.
//   slot      0       1       2     3     4      5      6     7     8         9
//   sample    mt32_r  mt32_l  cd_r  cd_l  opl_r  opl_l  sb_r  sb_l  master_r  master_l
// The product of a slot stands in the next clock. So the right sum is complete in the clock of slot 8 and the left one in that of slot 9, just when
// the master volume takes them, through the blocker and the compressor (five additions in the 40 ns of this clock).
module core_mix
(
	input             clk,
	input             sbp,             // SBPro: 1, SB16: 0
	input      [49:0] volumes_in,      // 5 bits a slot, slot 9 first
	input      [15:0] sb_l,   sb_r,
	input      [15:0] opl_l,  opl_r,
	input      [15:0] cd_l,   cd_r,
	input      [15:0] mt32_l, mt32_r,
	input      [18:0] base_l, base_r,  // the sources without a volume here
	input             swap,            // left and right of the Sound Blaster exchanged
	input             cd_en_l, cd_en_r, mt32_mute,
	input       [1:0] comp,            // 0 - no compressor, 1 - x2, 2 or 3 - x4
	output reg [15:0] out_l = 0,
	output reg [15:0] out_r = 0
);

// SB16 gains: volume = 0 to 31 (5-bit) => -62 dB to 0 dB, in 2 dB steps; SBPro: 0 to 7 (3-bit) => -46 dB to 0 dB, in approximate 4 dB steps
localparam [127:0] sbp_gain_lut = {
	16'hFFFF, 16'hB53C, 16'h725A, 16'h4827, 16'h2893, 16'h1456, 16'h0A31, 16'h0148 };
localparam [511:0] sb16_gain_lut = {
	16'hFFFF, 16'hCB59, 16'hA186, 16'h804E, 16'h65EA, 16'h50F4, 16'h404E, 16'h3314, 16'h2893, 16'h203A, 16'h199A, 16'h1456, 16'h1027, 16'h0CD5, 16'h0A31, 16'h0818,
	16'h066E, 16'h051C, 16'h040F, 16'h0339, 16'h028F, 16'h0209, 16'h019E, 16'h0148, 16'h0105, 16'h00CF, 16'h00A5, 16'h0083, 16'h0068, 16'h0053, 16'h0042, 16'h0034 };

reg   [3:0] ch = 0;
always @(posedge clk) ch <= (ch == 4'd9) ? 4'd0 : ch + 1'd1;

wire  [3:0] cs  = {ch[3:1], ch[0] ^ (swap & ch[2] & ch[1])};
wire  [4:0] vol = volumes_in[5*cs +: 5];
wire [15:0] pre;
wire [159:0] smp = {pre, pre, sb_l, sb_r, opl_l, opl_r, cd_l, cd_r, mt32_l, mt32_r};
reg        [16:0] gain;
reg signed [15:0] sample;
reg               en;
always @(posedge clk) begin
	gain   <= (vol == 5'd31) ? 17'h10000 : sbp ? {1'b0, sbp_gain_lut[vol[3:1]*16 +: 16]} : {1'b0, sb16_gain_lut[vol*16 +: 16]};
	sample <= smp[16*cs +: 16];
	en     <= ~((ch[3:1] == 0) & mt32_mute) & ~((ch == 4'd2) & ~cd_en_r) & ~((ch == 4'd3) & ~cd_en_l);
end
wire signed [33:0] prod = $signed({1'b0, gain}) * sample;
wire        [15:0] p = prod[31:16];

// the two sums in turn (19 bits: the sum of all sources cannot wrap)
reg  [18:0] s0, s1;
wire [18:0] st = (ch == 4'd1) ? base_r : (ch == 4'd2) ? base_l : s1;
always @(posedge clk) {s1, s0} <= {s0, st + (en ? {{3{p[15]}}, p} : 19'd0)};

// Removes a constant offset from the mix, like the coupling capacitors of a real sound card, and saturates to 16 bits.
// A Sound Blaster DSP holds its last sample: Monkey Island leaves it at full scale. Inaudible by itself, but it takes
// the headroom on one side and lifts everything above the knee of Audio Boost, which then attenuates.
// First-order high-pass; followed at CLK_AUDIO / 512 = 48 kHz, its corner is at 48000 / (2 pi 2^11) = 3.7 Hz. (19.11 bits a side)
reg   [8:0] dc_div = 0;
reg         pend = 0, upd = 0;
reg  [29:0] acc0 = 0, acc1 = 0;
wire [19:0] ac  = {s0[18], s0} - {acc1[29], acc1[29:11]};
wire [15:0] dry = (&ac[19:15] | ~|ac[19:15]) ? ac[15:0] : {ac[19], {15{~ac[19]}}};
always @(posedge clk) begin
	dc_div <= dc_div + 1'd1;
	pend   <= (&dc_div) | (pend & (ch != 4'd7));
	if(ch == 4'd7) upd <= pend;
	if(ch[3]) {acc1, acc0} <= {acc0, acc1 + (upd ? {{10{ac[19]}}, ac} : 30'd0)};
end

// the compressor: x2 up to 14044 and then 1/4, or x4 up to 7400 and then 1/8
localparam [15:0] X1 = 16'd14044, B1 = 16'd28088, X2 = 16'd7400, B2 = 16'd29600;
wire        md  = comp[1];
wire [15:0] v   = dry[15] ? -dry : dry;
wire [16:0] d   = {1'b0, v} - {1'b0, md ? X2 : X1};
wire [15:0] y   = d[16] ? (md ? {v[13:0], 2'b00} : {v[14:0], 1'b0}) : (md ? {3'b000, d[15:3]} : {2'b00, d[15:2]}) + (md ? B2 : B1);
wire [15:0] ys  = y[15] ? 16'h7FFF : y;                        // the curve reaches 32768..32771 at the top of the range
assign      pre = (comp == 0) ? dry : dry[15] ? -ys : ys;

reg  [15:0] hold;
always @(posedge clk) begin
	if(ch == 4'd9) hold <= p;
	if(ch == 4'd0) {out_l, out_r} <= {p, hold};
end

endmodule
