// tb_dc_top.sv: la máquina entera (rtl/aw_sys.sv con DREAMCAST, o la rama Atomiswave en modo compatibilidad, sin el framework sys/ de MiSTer) con puertos planos para el simulador
// dcsim.cpp. Expone lo que el ARM (HPS) y el framework ven en la placa: el puerto DDR3, el cargador (ioctl), la NVRAM,
// la salida de video tal como sale al conector (rgb, ce_pix, sincronías, blanking, campo) y el audio, más sondas de
// depuración tomadas por jerarquía (instrucción retirada del SH-4, excepciones, serie SCIF, accesos a registros, nivel
// de interrupción). Las sondas no cambian el diseño: Verilator solo las lee.
`ifdef AW_MAIN_SDRAM
`define AW_SDRAM_PINS
`endif
`ifdef AW_SND_SDRAM
`define AW_SDRAM_PINS
`endif
`default_nettype none
module tb_dc_top (
	input  logic        clk_cpu,
	input  logic        clk,
	input  logic        rst_mem,
	input  logic        rst,
	output logic        hdr_ok,
	input  logic [15:0] pad0, pad1, pad2, pad3,
	input  logic [3:0]  pad_present,
	input  logic [3:0]  vmu,
`ifdef DREAMCAST
	input  logic [15:0] trig0, trig1, trig2, trig3,   // gatillos de cada mando (holly_maple.sv)
	input  logic [31:0] axis0, axis1, axis2, axis3,   // palancas (0x80 al centro)
	input  logic [1:0]  cable,                        // lo que el puerto A le dice a la BIOS: 0 VGA, 2 RGB, 3 compuesto
	input  logic        rtc_ld,                       // la hora de MiSTer para el reloj del AICA (dc_rtc.sv): un pulso
	input  logic [31:0] rtc_ld_val,                   //   segundos desde 1950
	input  logic        disc_in,                      // el disco (dc_gdrom.sv): montado, su bloque de información,
	input  logic        disc_info_we,                 //   y sus sectores como los bloques de hps_io
	input  logic [9:0]  disc_info_addr,
	input  logic [7:0]  disc_info_data,
	output logic [31:0] disc_lba,
	output logic [5:0]  disc_cnt,
	output logic        disc_rd,
	input  logic        disc_ack,
	input  logic [11:0] disc_baddr,
	input  logic [7:0]  disc_bdata,
	input  logic        disc_bwr,
`endif
	input  logic [3:0]  coin,
	input  logic        spg_fast,
	input  logic        p240,
	input  logic [1:0]  audio_att,
	// video, como sale hacia el conector
	output logic        ce_pix,
	output logic        hblank,
	output logic        vblank,
	output logic        hsync,
	output logic        vsync,
	output logic        field,
	output logic [23:0] rgb,
	output logic signed [15:0] audio_l, audio_r,
	// cargador (HPS -> DDR3 por ioctl), mientras rst
	input  logic        ld_we,
	input  logic [25:0] ld_addr,
	input  logic [63:0] ld_data,
	input  logic [7:0]  ld_be,
	output logic        ld_busy,
	// NVRAM (guardado en la SD)
	input  logic        nv_clr, nv_dl, nv_wr, nv_ul,
	input  logic [16:0] nv_addr,
	input  logic [7:0]  nv_wdata,
	output logic [7:0]  nv_rdata,
	output logic        nv_stall,
	output logic        sram_wr,
	// DDR3 (puerto Avalon del HPS)
	input  logic        ddr_busy,
	output logic [7:0]  ddr_burst,
	output logic [28:0] ddr_addr,
	input  logic [63:0] ddr_dout,
	input  logic        ddr_dout_ready,
	output logic        ddr_rd,
	output logic [63:0] ddr_din,
	output logic [7:0]  ddr_be,
	output logic        ddr_we,
	// depuración
	output logic [255:0] dbg,
	output logic [191:0] dbg2,
	output logic        dbg_reg, dbg_reg_we,
	output logic [28:0] dbg_reg_addr,
	output logic [31:0] dbg_reg_wdata,
	output logic [39:0] dbg_ta,
	output logic        dbg_ack,
	output logic [31:0] dbg_rdata,
	output logic [3:0]  dbg_irl,
	output logic        dbg_ret_valid,     // en clk_cpu
	output logic [31:0] dbg_ret_pc,
	output logic        dbg_exc_valid,
	output logic [31:0] dbg_exc_pc,
	output logic [31:0] dbg_exc_ev,
	output logic [31:0] dbg_exc_aa,     // the faulting access's address (address errors)
	output logic        dbg_scif_valid,
	output logic [7:0]  dbg_scif_data,
	// the speed-measuring build (DC_MEDIR, rtl/dc_medir.sv): its numbers and probes, for dcsim.cpp's own count
	input  logic        med_on,
	output logic [59:0] med_v,          // {img, dib, mem, ta, ipc}, BCD, as the line on screen shows them
	output logic [2:0]  med_cev,        // en clk_cpu: {ta, mem, ret}
	output logic        med_clast,
	output logic [35:0] med_cl,
	output logic        med_draw,       // en clk
	output logic        med_pic,
	output logic        med_slast,
	output logic        med_ilast
`ifdef AW_SDRAM_PINS
	,
	output logic [12:0] sd_a,
	output logic [1:0]  sd_ba,
	output logic [3:0]  sd_cmd,
	output logic [15:0] sd_dq_o,
	output logic        sd_dq_oe,
	input  logic [15:0] sd_dq_i
`endif
);
	logic [15:0] pads [0:3];
	assign pads[0] = pad0; assign pads[1] = pad1; assign pads[2] = pad2; assign pads[3] = pad3;
`ifdef DREAMCAST
	logic [15:0] trigs [0:3];
	logic [31:0] axes [0:3];
	assign trigs[0] = trig0; assign trigs[1] = trig1; assign trigs[2] = trig2; assign trigs[3] = trig3;
	assign axes[0] = axis0; assign axes[1] = axis1; assign axes[2] = axis2; assign axes[3] = axis3;
`endif
`ifdef DREAMCAST
	// Pad A's VMU on the SD card as in Dreamcast.sv: dc_vmu_sd.sv on aw_sys's lent Maple port, and Main_MiSTer's side of
	// hps_io's image 2 here (+vmusd=f: a hex dump of boot2.vhd, one byte a line, mounted at the start; every sector
	// written back goes to f.out, the whole image, so the run leaves the image as the SD would hold it; 2026-12-30).
	// IDLE_W 24: the save 2^24 clocks (0.2 s) after the last block write instead of 3.3 s, so that a run sees it.
	logic        vsd_req, vsd_own, vsd_mrd, vsd_mwe, vsd_busy, vsd_rvalid, vsd_mark, vsd_present;
	logic [13:0] vsd_word;
	logic [63:0] vsd_wdata, vsd_rdata;
	logic  [7:0] vsd_mark_sec;
	logic [31:0] vsd_lba;
	logic        vsd_rd_sd, vsd_wr_sd, vsd_ack = 1'b0, vsd_bwr = 1'b0, vsd_mnt = 1'b0;
	logic [13:0] vsd_baddr = '0;
	logic  [7:0] vsd_bdout = '0, vsd_bdin;
	logic  [7:0] vsd_img [0:131071];
	string       vsd_file;
	logic        vsd_on = 1'b0;
	initial if ($value$plusargs("vmusd=%s", vsd_file)) begin $readmemh(vsd_file, vsd_img); vsd_on = 1'b1; end
`ifdef DC_NO_VMU
	// the speed-measuring build: no VMU, as Dreamcast.sv with DC_NO_VMU (image 2 is mounted but asked nothing)
	assign vsd_lba = '0; assign vsd_rd_sd = 1'b0; assign vsd_wr_sd = 1'b0; assign vsd_bdin = '0; assign vsd_req = 1'b0;
	assign vsd_mrd = 1'b0; assign vsd_mwe = 1'b0; assign vsd_word = '0; assign vsd_wdata = '0;
	assign vsd_present = 1'b0;   // (vsd_own, vsd_mark y vsd_mark_sec salen de aw_sys: no se manejan aquí)
`else
	dc_vmu_sd #(.IDLE_W(24)) u_vsd (.clk, .osd(1'b0), .img_mounted(vsd_mnt), .img_readonly(1'b0), .img_size(64'd131072),
		.sd_lba(vsd_lba), .sd_rd(vsd_rd_sd), .sd_wr(vsd_wr_sd), .sd_ack(vsd_ack), .sd_buff_addr(vsd_baddr),
		.sd_buff_dout(vsd_bdout), .sd_buff_din(vsd_bdin), .sd_buff_wr(vsd_bwr),
		.m_req(vsd_req), .own(vsd_own), .m_rd(vsd_mrd), .m_we(vsd_mwe), .m_word(vsd_word), .m_wdata(vsd_wdata),
		.m_busy(vsd_busy), .m_rvalid(vsd_rvalid), .m_rdata(vsd_rdata), .mark(vsd_mark), .mark_sec(vsd_mark_sec),
		.present(vsd_present));
`endif
	// hps_io and Main_MiSTer, as tb_vmu_sd.sv's: the mount a while after the reset, then each sector a byte every
	// three clocks with ack up
	logic [23:0] vsd_t = '0;
	logic  [1:0] vsd_ph = '0;
	logic  [9:0] vsd_i = '0;
	logic        vsd_w = 1'b0, vsd_busy_sd = 1'b0;
	logic [31:0] vsd_l;
	logic  [4:0] vsd_dl = '0;
	logic        vsd_saved = 1'b0, vsd_pres_q = 1'b0;
	always_ff @(posedge clk) begin
		vsd_mnt <= 1'b0; vsd_bwr <= 1'b0;
		if (vsd_on && !rst && vsd_t != 24'd200000) begin vsd_t <= vsd_t + 24'd1; if (vsd_t == 24'd199999) vsd_mnt <= 1'b1; end
		if (!vsd_busy_sd) begin
			if (vsd_rd_sd || vsd_wr_sd) begin vsd_busy_sd <= 1'b1; vsd_w <= vsd_wr_sd; vsd_l <= vsd_lba; vsd_dl <= 5'd3; vsd_i <= '0; vsd_ph <= '0; end
		end
		else if (vsd_dl != 5'd0) begin vsd_dl <= vsd_dl - 5'd1; if (vsd_dl == 5'd1) vsd_ack <= 1'b1; end
		else if (vsd_i != 10'd512) begin
			vsd_ph <= vsd_ph + 2'd1;
			if (vsd_ph == 2'd0) begin vsd_baddr <= 14'(vsd_i); if (!vsd_w) begin vsd_bdout <= vsd_img[vsd_l[7:0]*512 + vsd_i]; vsd_bwr <= 1'b1; end end
			if (vsd_ph == 2'd2) begin if (vsd_w) vsd_img[vsd_l[7:0]*512 + vsd_i] <= vsd_bdin; vsd_ph <= '0; vsd_i <= vsd_i + 10'd1; end
		end
		else begin
			vsd_ack <= 1'b0; vsd_busy_sd <= 1'b0;
			if (vsd_w) vsd_saved <= 1'b1;
		end
		if (vsd_saved) begin vsd_saved <= 1'b0; $writememh({vsd_file, ".out"}, vsd_img); $display("vmusd: sector %0d guardado en la imagen", vsd_l); end
		if (vsd_mark) $display("vmusd: Maple escribe el VMU, sector %0d", vsd_mark_sec);
		if (vsd_mnt) $display("vmusd: imagen montada");
		if (vsd_present && !vsd_pres_q) $display("vmusd: VMU puesto (la imagen en la DDR3)");
		vsd_pres_q <= vsd_present;
	end
`endif
	logic [23:0] rgb_m;
`ifdef DC_MEDIR
	dc_medir_ovl u_medovl (.clk, .on(med_on), .ce_pix, .hblank, .vblank, .img(med_v[59:48]), .dib(med_v[47:36]),
		.mem(med_v[35:24]), .ta(med_v[23:12]), .ipc(med_v[11:0]), .rgb_in(rgb_m), .rgb_out(rgb));
	assign med_cev = u_sys.u_med.c_ev; assign med_clast = u_sys.u_med.c_last; assign med_cl = u_sys.u_med.c_l;
	assign med_draw = u_sys.snap_hold; assign med_pic = u_sys.snap_flip; assign med_slast = u_sys.u_med.s_last;
	assign med_ilast = u_sys.u_med.i_last;
`else
	assign rgb = rgb_m;
	assign med_cev = '0; assign med_clast = 1'b0; assign med_cl = '0; assign med_draw = 1'b0; assign med_pic = 1'b0;
	assign med_slast = 1'b0; assign med_ilast = 1'b0;
`endif
	aw_sys u_sys (.clk_cpu, .pclk_num(9'd50), .clk, .rst_mem, .rst, .hdr_ok, .pad(pads), .pad_present,
`ifdef DREAMCAST
		.pad_trig(trigs), .pad_axis(axes), .cable, .vmu(vmu | {3'd0, vsd_present}), .rtc_ld, .rtc_ld_val,
		.vsd_req, .vsd_own, .vsd_rd(vsd_mrd), .vsd_we(vsd_mwe), .vsd_word, .vsd_wdata, .vsd_busy,
		.vsd_rvalid, .vsd_rdata, .vsd_mark, .vsd_mark_sec,
		.disc_in, .disc_info_we, .disc_info_addr, .disc_info_data, .disc_lba, .disc_cnt, .disc_rd, .disc_ack, .disc_baddr,
		.disc_bdata, .disc_bwr,
`endif
		.coin,
		.p240, .swap(1'b0), .filt(1'b0), .flip(1'b0), .elastic(1'b0), .ta_late(1'b0), .ddr_wovr(3'b000), .spg_fast,
		.l2_dis(1'b0), .ce_pix, .hblank, .vblank, .hsync, .vsync, .field, .rgb(rgb_m), .med(med_v),
		.audio_l, .audio_r, .audio_att, .ld_we, .ld_addr, .ld_data, .ld_be, .ld_busy,
		.nv_clr, .nv_dl, .nv_wr, .nv_ul, .nv_addr, .nv_wdata, .nv_rdata, .nv_stall, .sram_wr,
		.ddr_busy, .ddr_burst, .ddr_addr, .ddr_dout, .ddr_dout_ready, .ddr_rd, .ddr_din, .ddr_be, .ddr_we,
		.dbg, .dbg2, .dbg3(), .dbg_reg, .dbg_reg_we, .dbg_reg_addr, .dbg_reg_wdata, .dbg_ta
`ifdef AW_SDRAM_PINS
		, .sd_a, .sd_ba, .sd_cmd, .sd_dq_o, .sd_dq_oe, .sd_dq_i
`endif
		);
	assign dbg_ack = u_sys.r_ack;
	assign dbg_rdata = u_sys.r_rdata;
	assign dbg_irl = u_sys.irl;
	assign dbg_ret_valid = u_sys.ret_valid;
	assign dbg_ret_pc = u_sys.ret_pc;
	assign dbg_exc_valid = u_sys.exc_v;
	assign dbg_exc_pc = u_sys.exc_pc;
	assign dbg_exc_ev = u_sys.exc_ev;
	assign dbg_exc_aa = u_sys.exc_aa;
	assign dbg_scif_valid = u_sys.u_cpu.o_SCIF_TX_VALID;
	assign dbg_scif_data = u_sys.u_cpu.o_SCIF_TX_DATA;
endmodule
`default_nettype wire
