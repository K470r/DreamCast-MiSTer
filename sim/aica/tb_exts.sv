// tb_exts.sv: (DREAMCAST) la entrada externa del AICA, el audio de CD: con muestras fijas en cd_l / cd_r, el nivel y
// paneo de las salidas 16 y 17 (0x2040, 0x2044) y MVOL al máximo, la salida es la de Flycast (VolumePan de EXTS0L con
// el 16 y EXTS0R con el 17). sim/aica/run_exts.sh la corre.
`timescale 1ns/1ps
module tb_exts;
	import aw_pkg::*;
	logic clk = 0, rst = 1;
	always #6 clk = !clk;
	logic r_req = 0, r_we = 0, r_ack, t_ack, sh4_irq, audio_tick, m_rd, m_we;
	logic [14:0] r_addr = 0;
	logic [31:0] r_wdata = 0, r_rdata, t_rdata;
	logic [3:0]  r_be = 4'hF;
	logic signed [15:0] audio_l, audio_r, cd_l = 0, cd_r = 0;
	logic [25:0] m_addr;
	logic [7:0]  m_burst, m_be;
	logic [63:0] m_wdata;
	logic [3:0]  dbg_snd;
	logic [31:0] dbg;
	int errors = 0;
	aica_top u (.clk, .rst, .r_req, .r_we, .r_addr, .r_wdata, .r_be, .r_ack, .r_rdata,
		.t_req(1'b0), .rtc_ld(1'b0), .rtc_ld_val(32'd0), .cd_l, .cd_r, .t_we(1'b0), .t_addr(4'd0), .t_wdata(32'd0),
		.t_ack, .t_rdata, .sh4_irq, .audio_l, .audio_r, .audio_tick, .out_att(2'd0), .snd_wr(1'b0), .snd_wr_word('0),
		.dbg_snd, .m_rd, .m_we, .m_addr, .m_burst, .m_wdata, .m_be, .m_busy(1'b0), .m_rvalid(1'b0), .m_rdata(64'd0),
		.dbg);

	task automatic wr(input logic [14:0] a, input logic [15:0] d);
		@(posedge clk); r_req <= 1; r_we <= 1; r_addr <= a; r_wdata <= {16'd0, d}; r_be <= 4'h3;
		@(posedge clk);
		while (!r_ack) @(posedge clk);
		r_req <= 0;
		@(posedge clk);
	endtask
	// Flycast: volume_lut, VolumePan
	function automatic int lut(input int i);
		return (i == 0) ? 0 : int'($floor(32768.0 / (2.0 ** ((15 - i) / 2.0))));
	endfunction
	function automatic void vp(input int v, input int vol, input int pan, inout int l, inout int r);
		int t, sc;
		t = (v * lut(vol)) >>> 15;
		sc = (t * lut(15 - (pan & 15))) >>> 15;
		if (pan & 16) begin l += t; r += sc; end else begin l += sc; r += t; end
	endfunction
	task automatic check(input string what, input int sl, input int sr, input int e16, input int e17);
		int wl, wr2;
		wr(15'h2040, 16'(e16)); wr(15'h2044, 16'(e17));
		cd_l <= 16'(sl); cd_r <= 16'(sr);
		repeat (3) begin @(posedge clk); while (!audio_tick) @(posedge clk); end
		@(posedge clk);
		wl = 0; wr2 = 0;
		vp(sl, (e16 >> 8) & 15, e16 & 31, wl, wr2);
		vp(sr, (e17 >> 8) & 15, e17 & 31, wl, wr2);
		if (wl > 32767) wl = 32767; if (wl < -32768) wl = -32768;
		if (wr2 > 32767) wr2 = 32767; if (wr2 < -32768) wr2 = -32768;
		// la tabla del core redondea (vol 12: 11585, Flycast 11585)
		if (audio_l > wl + 1 || audio_l < wl - 1 || audio_r > wr2 + 1 || audio_r < wr2 - 1) begin
			$display("FALLA %s: %0d %0d, se esperaba %0d %0d", what, audio_l, audio_r, wl, wr2); errors++;
		end else $display("ok    %s: %0d %0d", what, audio_l, audio_r);
	endtask

	initial begin
		repeat (5) @(posedge clk); rst <= 0;
		repeat (5) @(posedge clk);
		wr(15'h2800, 16'h000F);                       // MVOL 15
		check("sin nivel", 1000, -2000, 16'h0000, 16'h0000);
		check("16 a la izquierda, 17 a la derecha", 1000, -2000, 16'h0F1F, 16'h0F0F);
		check("ambos al centro", 1000, -2000, 16'h0F00, 16'h0F00);
		check("nivel 13, paneo 5 y 0x13", 20000, 15000, 16'h0D05, 16'h0D13);
		check("satura", 30000, 30000, 16'h0F00, 16'h0F00);
		if (errors == 0) $display("entrada externa del AICA: todo bien"); else $display("entrada externa del AICA: %0d fallas", errors);
		$finish;
	end
endmodule
