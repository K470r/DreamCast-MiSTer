//============================================================================
//
//  Sega Dreamcast for MiSTer -- work in progress (docs/ESTADO.md, docs/dreamcast.md).
//
//  The machine is the NAOMI core's (rtl/aw_sys.sv, decoryah's, derived from his Atomiswave core) built with the
//  DREAMCAST macro (Dreamcast.qsf): the SH-4 (on HS3), Holly, the PowerVR2 as the lean renderer, the AICA, with the
//  Dreamcast's memories (16 MB main RAM, 8 MB video memory, 2 MB sound RAM in the SDRAM module), the 2 MB BIOS and the
//  128 KB flash, the Atomiswave core's Maple with a Dreamcast pad, and a GD-ROM that answers "no disc" for now. The
//  BIOS (boot0.rom) and the flash (boot1.rom, or boot1.vhd to keep what the BIOS writes) load from games/Dreamcast;
//  no BIOS or flash is in the repository. Video at 480i or 240p for a 15 kHz CRT.
//
//  This program is free software; you can redistribute it and/or modify it
//  under the terms of the GNU General Public License as published by the Free
//  Software Foundation; either version 3 of the License, or (at your option)
//  any later version.
//
//  This program is distributed in the hope that it will be useful, but WITHOUT
//  ANY WARRANTY; without even the implied warranty of MERCHANTABILITY or
//  FITNESS FOR A PARTICULAR PURPOSE.  See the GNU General Public License for
//  more details.
//
//============================================================================

// (the SDRAM module's pins are driven with main RAM there, AW_MAIN_SDRAM, or sound RAM, AW_SND_SDRAM: one of the two)
`ifdef AW_MAIN_SDRAM
`define AW_SDRAM_PINS
`endif
`ifdef AW_SND_SDRAM
`define AW_SDRAM_PINS
`endif
module emu
(
	`include "sys/emu_ports.vh"
);

///////// Default values for ports not used in this core /////////
assign ADC_BUS  = 'Z;
assign USER_OUT = '1;
assign {UART_RTS, UART_TXD, UART_DTR} = 0;
assign {SD_SCK, SD_MOSI, SD_CS} = 'Z;
`ifdef AW_SDRAM_PINS
// main RAM (rtl/sdram_main.sv) or sound RAM (rtl/aica_sdram.sv) in the SDRAM module, on the machine's clock: the chip's clock is that clock inverted, its
// byte masks follow A12:A11 (the MiSTer boards' convention)
wire [12:0] sd_a;
wire [1:0]  sd_ba;
wire [3:0]  sd_cmd;
wire [15:0] sd_dq_o;
wire        sd_dq_oe;
assign SDRAM_DQ = sd_dq_oe ? sd_dq_o : 16'hZZZZ;
assign SDRAM_A = sd_a;
assign SDRAM_BA = sd_ba;
assign {SDRAM_nCS, SDRAM_nRAS, SDRAM_nCAS, SDRAM_nWE} = sd_cmd;
assign SDRAM_CKE = 1'b1;
assign {SDRAM_DQMH, SDRAM_DQML} = sd_a[12:11];
altddio_out #(.extend_oe_disable("OFF"), .intended_device_family("Cyclone V"), .invert_output("OFF"), .lpm_hint("UNUSED"),
	.lpm_type("altddio_out"), .oe_reg("UNREGISTERED"), .power_up_high("OFF"), .width(1)) u_sdclk (
	.datain_h(1'b0), .datain_l(1'b1), .outclock(clk_sys), .dataout(SDRAM_CLK),
	.aclr(1'b0), .aset(1'b0), .oe(1'b1), .outclocken(1'b1), .sclr(1'b0), .sset(1'b0));
`else
assign {SDRAM_DQ, SDRAM_A, SDRAM_BA, SDRAM_CLK, SDRAM_CKE, SDRAM_DQML, SDRAM_DQMH, SDRAM_nWE, SDRAM_nCAS, SDRAM_nRAS, SDRAM_nCS} = 'Z;
`endif
assign VGA_SCALER  = 0;
assign VGA_DISABLE = 0;
assign HDMI_FREEZE = 0;
assign HDMI_BLACKOUT = 0;
assign AUDIO_S   = 1;
assign AUDIO_MIX = 0;
assign LED_DISK  = 0;
assign LED_POWER = 0;
assign BUTTONS   = 0;

//////////////////////////////////////////////////////////////////

wire [127:0] status;
wire   [1:0] buttons;
wire         forced_scandoubler;
wire         direct_video;
wire  [21:0] gamma_bus;
wire  [1:0] ar = status[122:121];
reg   [2:0] scale_sel;
always @* case (status[34:32])
	3'd1:    scale_sel = 3'd1;
	3'd2:    scale_sel = 3'd4;
	3'd3:    scale_sel = 3'd2;
	3'd4:    scale_sel = 3'd3;
	default: scale_sel = 3'd0;
endcase
wire        fs_int = (ar == 2'd1) && (scale_sel != 3'd0) && (HDMI_WIDTH != 12'd0) && (HDMI_HEIGHT != 12'd0);

`include "build_id.v"
// No file line yet: the BIOS (boot0.rom) and the flash (boot1.rom) load from games/Dreamcast when the core starts;
// discs come in phase 2. The DV1 / CRT build (MISTER_DEBUG_NOHDMI: no HDMI scaler) leaves out what only the scaler uses, as the
// Atomiswave core's: the HDMI deinterlace, Aspect ratio and Scale lines, video_freak, and the scandoubler (31 kHz VGA).
localparam CONF_STR = {
	"Dreamcast;;",
	"S0,GDICHD,Load disc;",                  // (Main_MiSTer's Dreamcast support reads it: docs/fase2-gdrom.md)
	"-;",
	"O[2],Video,480i,240p;",
	"D1O[3],480i fields,Normal,Swapped;",
	"D1O[6],480i flicker filter,On,Off;",
	"O[16],Flip screen,Off,On;",
`ifndef MISTER_DEBUG_NOHDMI
	"O[4],HDMI deinterlace,Weave,Bob;",
`endif
	"P1,CPU clock (overclock);",
	"P1O[9:8],Clock,73.6 MHz: No OC (Safe),90 MHz: Min OC,101 MHz: Avg OC,115.7 MHz: Max OC;",
	"P1R0,Reset to apply;",
	"P1-;",
	"P1-,Above 73.6 MHz the CPU runs;",
	"P1-,faster than the FPGA design;",
	"P1-,is verified for. Games may;",
	"P1-,then hang or restart or show;",
	"P1-,glitches: if one does lower;",
	"P1-,the clock for that game.;",
	"P1-,Overclocking is generally;",
	"P1-,safe to try: only the clock;",
	"P1-,is raised (no voltage) so it;",
	"P1-,should not harm the MiSTer.;",
	"P1-,Use it at your own risk.;",
	"-;",
	"O[15:14],Audio level,0 dB,-6 dB,-12 dB,-18 dB;",
	"O[18:17],Video cable,RGB,Composite,VGA;",
`ifdef DC_MEDIR
	"O[19],Medir velocidad,Off,On;",         // the speed-measuring build (docs/medir.md)
`endif
	"-;",
`ifndef MISTER_DEBUG_NOHDMI
	"O[122:121],Aspect ratio,Original,Full Screen,[ARC1],[ARC2];",
	"O[34:32],Scale,Normal,V-Integer,HV-Integer,Narrower HV-Integer,HV-Integer+;",
	"-;",
`endif
	"R0,Reset;",
	"J1,A,B,X,Y,L,R,Start;",
	"jn,A,B,X,Y,L,R,Start;",
	"V,v",`BUILD_DATE
};

////////////////////   CLOCKS   ///////////////////

wire clk_sys;           // 81 MHz: the machine (pixels 81 / 6 = 13.5 MHz)
wire clk_cpu;           // the SH-4: 73.6, 90, 101.25 or 115.7 MHz by the OSD (cpu_clk.sv), set while the machine is held
wire pll_locked;

pll pll
(
	.refclk(CLK_50M),
	.rst(0),
	.outclk_0(clk_sys),
	.locked(pll_locked)
);

wire       cpu_clk_busy;
wire [8:0] cpu_pclk;    // the timers' tick: cpu_pclk / 405 of the CPU's clocks
reg        hold = 1'b1;
cpu_clk u_cpuclk (.clk_50(CLK_50M), .sel(status[9:8]), .hold(hold), .clk_cpu(clk_cpu), .busy(cpu_clk_busy),
	.pclk_num(cpu_pclk));

///////////////////////////////////////////////////

wire         ioctl_download;
wire         ioctl_wr;
wire  [15:0] ioctl_index;
wire  [26:0] ioctl_addr;
wire   [7:0] ioctl_dout;
wire  [31:0] joystick_0, joystick_1, joystick_2, joystick_3;

wire         ioctl_upload;
wire  [64:0] rtc_hps;
wire   [2:0] img_mounted, sd_ack;
wire         img_readonly, sd_buff_wr;
wire  [63:0] img_size;
wire  [13:0] sd_buff_addr;
wire   [7:0] sd_buff_dout;
wire  [31:0] fsd_lba;
wire         fsd_rd, fsd_wr;
wire   [7:0] fsd_buff_din;
wire  [31:0] vsd_lba;
wire         vsd_rd, vsd_wr;
wire   [7:0] vsd_buff_din;
wire  [15:0] joystick_l_analog_0, joystick_l_analog_1, joystick_l_analog_2, joystick_l_analog_3;

hps_io #(.CONF_STR(CONF_STR), .CONF_STR_BRAM(1), .VDNUM(3)) hps_io   // (the menu text in a block RAM: room)
(
	.clk_sys(clk_sys),
	.HPS_BUS(HPS_BUS),
	.EXT_BUS(),

	.buttons(buttons),
	.status(status),
	.status_menumask({14'd0, status[2], direct_video}),   // 1: 240p chosen, the 480i lines greyed out
	.forced_scandoubler(forced_scandoubler),
	.direct_video(direct_video),
	.gamma_bus(gamma_bus),

	.joystick_0(joystick_0),
	.joystick_1(joystick_1),
	.joystick_2(joystick_2),
	.joystick_3(joystick_3),
	.RTC(rtc_hps),
	// image 1: games/Dreamcast/boot1.vhd, the flash kept on the SD card (dc_flash_sd.sv); image 0: the disc, read by
	// Main_MiSTer's Dreamcast support (hps/dc_disc.cpp) 2048 bytes at a time: block FAD * 4 of 512 bytes; image 2:
	// games/Dreamcast/boot2.vhd, pad A's VMU (dc_vmu_sd.sv)
	.img_mounted(img_mounted),
	.img_readonly(img_readonly),
	.img_size(img_size),
	.sd_lba('{disc_lba, fsd_lba, vsd_lba}),
	.sd_blk_cnt('{disc_cnt, 6'd0, 6'd0}),
	.sd_rd({vsd_rd, fsd_rd, disc_rd}),
	.sd_wr({vsd_wr, fsd_wr, 1'b0}),
	.sd_ack(sd_ack),
	.sd_buff_addr(sd_buff_addr),
	.sd_buff_dout(sd_buff_dout),
	.sd_buff_din('{8'd0, fsd_buff_din, vsd_buff_din}),
	.sd_buff_wr(sd_buff_wr),
	.joystick_l_analog_0(joystick_l_analog_0),
	.joystick_l_analog_1(joystick_l_analog_1),
	.joystick_l_analog_2(joystick_l_analog_2),
	.joystick_l_analog_3(joystick_l_analog_3),

	.ioctl_download(ioctl_download),
	.ioctl_index(ioctl_index),
	.ioctl_wr(ioctl_wr),
	.ioctl_addr(ioctl_addr),
	.ioctl_dout(ioctl_dout),
	.ioctl_upload(ioctl_upload),
	.ioctl_upload_req(1'b0),
	.ioctl_upload_index(NV_INDEX),
	.ioctl_din(nv_rdata),
	.ioctl_rd(),
	.ioctl_wait(ld_wait)
);

///////////////////////   LOAD   ///////////////////////

// the console's clock from MiSTer's (dc_rtc.sv): the first time Main_MiSTer sends after power-up
wire        rtc_ld;
wire [31:0] rtc_secs;
dc_rtc u_rtc (.clk(clk_sys), .rtc(rtc_hps), .ld(rtc_ld), .secs(rtc_secs));

// The BIOS and the flash come from the core's folder (games/Dreamcast) as Main_MiSTer loads boot0.rom (index 0x00) and
// boot1.rom (index 0x40) when the core starts: each byte into DDR3 through the machine's loader port (aw_pkg.sv:
// BIOS_BASE, SRAM_BASE), the machine held meanwhile. It starts once boot0.rom (the BIOS, 2 MB) has come; boot1.rom
// (the flash, 128 KB) is optional to the loader, though the BIOS wants one (each owner's own dump, never in this
// repository). The flash's writes are not saved to the SD card yet.
wire        bios_dl  = ioctl_download && (ioctl_index[7:0] == 8'h00);
// the disc's information block (hps/dc_disc.h), sent by Main_MiSTer's Dreamcast support when it mounts a disc; a disc
// is in from its byte 0x343 = 1 (so a Main_MiSTer without that support leaves the drive empty) until it is taken out
wire        disc_info_we = ioctl_download && (ioctl_index[7:0] == 8'h80) && ioctl_wr;
reg         disc_in = 1'b0;
always @(posedge clk_sys)
begin
	if (disc_info_we && ioctl_addr[9:0] == 10'h343) disc_in <= ioctl_dout[0];
	if (img_mounted[0] && img_size == 64'd0) disc_in <= 1'b0;
end
wire [31:0] disc_lba;
wire  [5:0] disc_cnt;
wire        disc_rd;
wire        flash_dl = ioctl_download && (ioctl_index[7:0] == 8'h40);
wire        ld_dl    = bios_dl | flash_dl;
reg         loaded = 1'b0;
reg         bios_dl_d = 1'b0;
reg         ld_we = 1'b0;
reg  [25:0] ld_addr;
reg  [63:0] ld_data;
reg   [7:0] ld_be;
wire        ld_busy;
// (the OSD's "MiSTer time to flash", dc_flash_time.sv, taken out on 2026-12-30 for room, the owner's choice: the date
// is set once in the BIOS and kept with the flash on the SD card. Its bit, status[19], stays unused; the module, its
// test and tools/flash/dc_flash_time.py stay in the repository, out of the build: docs/recortes.md)
// the flash on the SD card (dc_flash_sd.sv): boot1.vhd's load replaces boot1.rom's and goes through aw_nvram.sv
wire        fsd_hold, fsd_ld_on, fsd_ld_wr, fsd_nv_dl, fsd_nv_wr, fsd_nv_ul;
wire [16:0] fsd_ld_addr, fsd_nv_addr;
wire  [7:0] fsd_ld_din, fsd_nv_wdata;
wire [13:0] sram_wa;
wire  [7:0] nv_rdata;
wire        nv_stall;
wire        sram_wr;
dc_flash_sd u_fsd (.clk(clk_sys), .flash_dl(flash_dl), .osd(OSD_STATUS), .img_mounted(img_mounted[1]),
	.img_readonly(img_readonly), .img_size(img_size), .sd_lba(fsd_lba), .sd_rd(fsd_rd), .sd_wr(fsd_wr), .sd_ack(sd_ack[1]),
	.sd_buff_addr(sd_buff_addr), .sd_buff_dout(sd_buff_dout), .sd_buff_din(fsd_buff_din), .sd_buff_wr(sd_buff_wr),
	.nv_dl(fsd_nv_dl), .nv_wr(fsd_nv_wr), .nv_ul(fsd_nv_ul), .nv_addr(fsd_nv_addr), .nv_wdata(fsd_nv_wdata),
	.nv_rdata(nv_rdata), .nv_stall(nv_stall), .sram_wr(sram_wr), .sram_wa(sram_wa),
	.ld_on(fsd_ld_on), .ld_wr(fsd_ld_wr), .ld_addr(fsd_ld_addr), .ld_din(fsd_ld_din), .hold(fsd_hold));
// pad A's VMU on the SD card (dc_vmu_sd.sv): boot2.vhd into its memory in DDR3, through Maple's port (aw_sys.sv)
wire        vsd_req, vsd_own, vsd_mrd, vsd_mwe, vsd_busy, vsd_rvalid, vsd_mark, vsd_present;
wire [13:0] vsd_word;
wire [63:0] vsd_wdata, vsd_rdata;
wire  [7:0] vsd_mark_sec;
`ifdef DC_NO_VMU
// the speed-measuring build goes without the VMU, for room (docs/medir.md): boot2.vhd is never read, written or erased
// (image 2 asks nothing of the SD), and pad A has no VMU
assign vsd_lba = 32'd0;
assign vsd_rd = 1'b0;
assign vsd_wr = 1'b0;
assign vsd_buff_din = 8'd0;
assign vsd_req = 1'b0;   // (vsd_own sale de aw_sys, que la deja en 0 sin pedido: no se maneja aquí)
assign vsd_mrd = 1'b0;
assign vsd_mwe = 1'b0;
assign vsd_word = 14'd0;
assign vsd_wdata = 64'd0;
assign vsd_present = 1'b0;
`else
dc_vmu_sd u_vsd (.clk(clk_sys), .osd(OSD_STATUS), .img_mounted(img_mounted[2]), .img_readonly(img_readonly),
	.img_size(img_size), .sd_lba(vsd_lba), .sd_rd(vsd_rd), .sd_wr(vsd_wr), .sd_ack(sd_ack[2]), .sd_buff_addr(sd_buff_addr),
	.sd_buff_dout(sd_buff_dout), .sd_buff_din(vsd_buff_din), .sd_buff_wr(sd_buff_wr),
	.m_req(vsd_req), .own(vsd_own), .m_rd(vsd_mrd), .m_we(vsd_mwe), .m_word(vsd_word), .m_wdata(vsd_wdata),
	.m_busy(vsd_busy), .m_rvalid(vsd_rvalid), .m_rdata(vsd_rdata), .mark(vsd_mark), .mark_sec(vsd_mark_sec),
	.present(vsd_present));
`endif
always @(posedge clk_sys)
begin
	bios_dl_d <= bios_dl;
	if (bios_dl && !bios_dl_d) loaded <= 1'b0;
	if (bios_dl_d && !bios_dl) loaded <= 1'b1;
	if (ld_we && !ld_busy) ld_we <= 1'b0;
	if (ioctl_wr && ld_dl)
	begin
		ld_we   <= 1'b1;
		ld_addr <= (flash_dl ? aw_pkg::SRAM_BASE + {9'd0, ioctl_addr[16:3]} : aw_pkg::BIOS_BASE + {5'd0, ioctl_addr[20:3]});
		ld_data <= {8{ioctl_dout}};
		ld_be   <= 8'd1 << ioctl_addr[2:0];
	end
end
wire        ld_wait = ld_we;              // hps_io waits while a byte is still on its way into DDR3

// (the NAOMI's backup SRAM path, unused here: the flash's saving comes later)
reg          nv_req = 1'b0;
localparam [7:0] NV_INDEX = 8'd4;

wire        reset_sw = RESET | status[0] | buttons[1];
// the machine is held at least 4,096 clocks after its last reason (time for cpu_clk.sv to see it) and while the CPU's
// clock is being set; a new clock is set only then, so it never changes under a running CPU
(* altera_attribute = "-name SYNCHRONIZER_IDENTIFICATION FORCED_IF_ASYNCHRONOUS" *) reg [1:0] ccb_s;
reg  [11:0] hold_n;
wire        hold_why = reset_sw | ld_dl | ~loaded | ~pll_locked | fsd_hold;
always @(posedge clk_sys)
begin
	ccb_s <= {ccb_s[0], cpu_clk_busy};
	hold_n <= hold_why ? 12'hFFF : (hold_n != 12'd0) ? hold_n - 12'd1 : 12'd0;
	hold <= hold_why | (hold_n != 12'd0) | ccb_s[1];
end

///////////////////////   INPUT   ///////////////////////

// MiSTer joystick bits: 0 right, 1 left, 2 down, 3 up, then J1's buttons: 4 A, 5 B, 6 X, 7 Y, 8 L, 9 R, 10 Start.
// The Dreamcast pad's button bits (holly_maple.sv, 1 = pressed): 1 B, 2 A, 3 Start, 4 up, 5 down, 6 left, 7 right,
// 9 Y, 10 X. L and R are its analogue triggers: full when held. The left stick (signed, 0 centred) is the pad's stick.
function automatic [15:0] dcpad(input [31:0] j);
	dcpad = {5'd0, j[6], j[7], 1'b0, j[0], j[1], j[2], j[3], j[10], j[4], j[5], 1'b0};
endfunction
function automatic [15:0] dctrig(input [31:0] j);
	dctrig = {j[8] ? 8'hFF : 8'h00, j[9] ? 8'hFF : 8'h00};
endfunction
function automatic [31:0] dcaxis(input [15:0] a);
	dcaxis = {16'h8080, a[15:8] ^ 8'h80, a[7:0] ^ 8'h80};
endfunction
reg  [31:0] joy_q [0:3];
reg  [15:0] ana_q [0:3];
always @(posedge clk_sys)
begin
	joy_q[0] <= joystick_0; joy_q[1] <= joystick_1; joy_q[2] <= joystick_2; joy_q[3] <= joystick_3;
	ana_q[0] <= joystick_l_analog_0; ana_q[1] <= joystick_l_analog_1;
	ana_q[2] <= joystick_l_analog_2; ana_q[3] <= joystick_l_analog_3;
end
wire [15:0] pad [0:3];
wire [15:0] pad_trig [0:3];
wire [31:0] pad_axis [0:3];
genvar gp;
generate for (gp = 0; gp < 4; gp = gp + 1) begin : g_pad
	assign pad[gp] = dcpad(joy_q[gp]);
	assign pad_trig[gp] = dctrig(joy_q[gp]);
	assign pad_axis[gp] = dcaxis(ana_q[gp]);
end endgenerate
// the cable port A reports: the OSD's RGB, composite or VGA (the core puts out 15 kHz either way for now)
wire  [1:0] cable = (status[18:17] == 2'd1) ? 2'd3 : (status[18:17] == 2'd2) ? 2'd0 : 2'd2;


///////////////////////   THE MACHINE   ///////////////////////

wire        ce_pix, hblank, vblank, hsync, vsync, field;
wire [23:0] rgb;
wire [59:0] med;                     // the speed-measuring build's numbers (DC_MEDIR; 0 otherwise)
wire [255:0] dbg;
wire [191:0] dbg2;
wire [31:0] dbg3;
wire        hdr_ok;
wire signed [15:0] audio_l, audio_r;
// the timers' 50 MHz against the CPU's clock: 25 x divider / 405 of it (cpu_clk.sv)
// the end-of-list interrupts from the list builder as before 2026-12-10 (ta_late) and the DDR3 arbiter's writes over
// reads (ddr_wovr): status bits in an Atomiswave debug build (AW_DBGTAW), off here as in its releases
aw_sys #(.PCLK_NUM(275), .PCLK_DEN(405), .PCLK_RT(1), .CLK_HZ(81_000_000)) u_sys
(
	.clk_cpu(clk_cpu), .clk(clk_sys), .rst_mem(~pll_locked), .rst(hold), .hdr_ok(hdr_ok), .pclk_num(cpu_pclk),
	.pad(pad), .pad_present(4'b1111), .coin(4'd0), .pad_trig(pad_trig), .pad_axis(pad_axis), .cable(cable),
	.vmu({3'd0, vsd_present}),       // pad A's VMU, when boot2.vhd is on the SD (docs/fase3-vmu.md)
	.vsd_req(vsd_req), .vsd_own(vsd_own), .vsd_rd(vsd_mrd), .vsd_we(vsd_mwe), .vsd_word(vsd_word), .vsd_wdata(vsd_wdata),
	.vsd_busy(vsd_busy), .vsd_rvalid(vsd_rvalid), .vsd_rdata(vsd_rdata), .vsd_mark(vsd_mark), .vsd_mark_sec(vsd_mark_sec),
	.rtc_ld(rtc_ld), .rtc_ld_val(rtc_secs),
	.disc_in(disc_in), .disc_info_we(disc_info_we), .disc_info_addr(ioctl_addr[9:0]), .disc_info_data(ioctl_dout),
	.disc_lba(disc_lba), .disc_cnt(disc_cnt), .disc_rd(disc_rd), .disc_ack(sd_ack[0]), .disc_baddr(sd_buff_addr[11:0]),
	.disc_bdata(sd_buff_dout), .disc_bwr(sd_buff_wr && sd_ack[0]),
	.p240(status[2]), .swap(status[3]), .filt(~status[6]), .flip(status[16]), .elastic(1'b1), .ta_late(1'b0), .ddr_wovr(3'b000), .spg_fast(1'b0), .l2_dis(1'b0),
	.ce_pix, .hblank, .vblank, .hsync, .vsync, .field, .rgb,
	.audio_l, .audio_r, .audio_att(status[15:14]),
	.ld_we(ld_we), .ld_addr(ld_addr), .ld_data(ld_data), .ld_be(ld_be), .ld_busy(ld_busy),
	.nv_clr(1'b0), .nv_dl(fsd_nv_dl), .nv_wr(fsd_nv_wr), .nv_ul(fsd_nv_ul), .nv_addr(fsd_nv_addr), .nv_wdata(fsd_nv_wdata),
	.nv_rdata, .nv_stall, .sram_wr, .sram_wa,
	.ddr_busy(DDRAM_BUSY), .ddr_burst(DDRAM_BURSTCNT), .ddr_addr(DDRAM_ADDR), .ddr_dout(DDRAM_DOUT),
	.ddr_dout_ready(DDRAM_DOUT_READY), .ddr_rd(DDRAM_RD), .ddr_din(DDRAM_DIN), .ddr_be(DDRAM_BE), .ddr_we(DDRAM_WE),
`ifdef AW_SDRAM_PINS
	.sd_a, .sd_ba, .sd_cmd, .sd_dq_o, .sd_dq_oe, .sd_dq_i(SDRAM_DQ),
`endif
	.dbg, .dbg2, .dbg3, .dbg_reg(), .dbg_reg_we(), .dbg_reg_addr(), .dbg_reg_wdata(), .dbg_ta(), .med(med)
);
assign DDRAM_CLK = clk_sys;

assign AUDIO_L = audio_l;
assign AUDIO_R = audio_r;

///////////////////////   VIDEO   ///////////////////////

// (status bits 5 and 7 were the diagnostic overlay and the second-level cache's switch, taken out 2026-11-29 for the
// room they took, as on the Atomiswave core: the debug builds' register log, AW_DBGLOG, shows what the overlay did)
`ifdef DC_MEDIR
// the speed-measuring build's line of numbers (dc_medir_ovl.sv, OSD "Medir velocidad")
wire [23:0] med_rgb;
dc_medir_ovl u_medovl (.clk(clk_sys), .on(status[19]), .ce_pix(ce_pix), .hblank(hblank), .vblank(vblank),
	.img(med[59:48]), .dib(med[47:36]), .mem(med[35:24]), .ta(med[23:12]), .ipc(med[11:0]), .rgb_in(rgb), .rgb_out(med_rgb));
wire [23:0] ovl_rgb = hold ? 24'd0 : med_rgb;
`else
wire [23:0] ovl_rgb = hold ? 24'd0 : rgb;
`endif

wire        vga_de_mix;
assign CLK_VIDEO = clk_sys;
assign VGA_F1 = field;
assign VGA_SL = 2'd0;
assign HDMI_BOB_DEINT = status[4];
video_mixer #(.LINE_LENGTH(640), .HALF_DEPTH(0), .GAMMA(1)) video_mixer
(
	.CLK_VIDEO(clk_sys),
	.CE_PIXEL(CE_PIXEL),
	.ce_pix(ce_pix),
`ifdef MISTER_DEBUG_NOHDMI
	.scandoubler(1'b0),
`else
	.scandoubler(forced_scandoubler),
`endif
	.hq2x(1'b0),
	.gamma_bus(gamma_bus),
	.R(ovl_rgb[23:16]),
	.G(ovl_rgb[15:8]),
	.B(ovl_rgb[7:0]),
	.HSync(hsync),
	.VSync(vsync),
	.HBlank(hblank),
	.VBlank(vblank),
	.HDMI_FREEZE(1'b0),
	.freeze_sync(),
	.VGA_R(VGA_R),
	.VGA_G(VGA_G),
	.VGA_B(VGA_B),
	.VGA_VS(VGA_VS),
	.VGA_HS(VGA_HS),
	.VGA_DE(vga_de_mix)
);

`ifdef MISTER_DEBUG_NOHDMI
assign VGA_DE    = vga_de_mix;
assign VIDEO_ARX = 13'd4;
assign VIDEO_ARY = 13'd3;
`else
video_freak video_freak
(
	.CLK_VIDEO(CLK_VIDEO),
	.CE_PIXEL(CE_PIXEL),
	.VGA_VS(VGA_VS),
	.HDMI_WIDTH(HDMI_WIDTH),
	.HDMI_HEIGHT(HDMI_HEIGHT),
	.VGA_DE(VGA_DE),
	.VIDEO_ARX(VIDEO_ARX),
	.VIDEO_ARY(VIDEO_ARY),
	.VGA_DE_IN(vga_de_mix),
	.ARX(fs_int ? HDMI_WIDTH  : (ar == 2'd0) ? 12'd4 : {10'd0, ar - 2'd1}),
	.ARY(fs_int ? HDMI_HEIGHT : (ar == 2'd0) ? 12'd3 : 12'd0),
	.CROP_SIZE(12'd0),
	.CROP_OFF(5'd0),
	.SCALE(scale_sel)
);
`endif

///////////////////////   LED   ///////////////////////

// on while loading or held, then blinking with the fields the renderer draws
assign LED_USER = hold ? 1'b1 : dbg[124];

endmodule
