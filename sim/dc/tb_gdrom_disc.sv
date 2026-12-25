// tb_gdrom_disc.sv: dc_gdrom.sv con disco: el bloque de información que manda el HPS, el arranque (estado reposo,
// formato GD-ROM), el TOC de la zona de alta densidad, la respuesta 0x71 (decodificada como lo hace la BIOS), y la
// lectura de sectores por PIO y por DMA con un HPS y una memoria de mentira, y el audio de CD (reproducir 3 sectores
// de la pista 2, las muestras que salen, el subcódigo durante y al final). sim/dc/run_gdrom.sh la corre.
`timescale 1ns/1ps
module tb_gdrom_disc;
	logic clk = 0, rst = 1;
	logic r_req = 0, r_we = 0, r_ack, irq, gd_done, gd_start = 0;
	logic [7:0] r_addr = 0;
	logic [15:0] r_wdata = 0;
	logic [31:0] r_rdata, gdstar = 0, gdlen = 0;
	logic disc_in = 0, info_we = 0, sec_rd, sec_ack = 0, sec_bwr = 0;
	logic [9:0] info_addr = 0;
	logic [7:0] info_data = 0, sec_bdata = 0;
	logic [31:0] sec_lba;
	logic [5:0]  sec_cnt;
	logic [11:0] sec_baddr = 0;
	logic cd_tick = 0;
	bit tick_on = 0, mon_on = 0;
	// las muestras salen un reloj tras el tic: el silencio hasta el primer sector, luego 3 sectores de 588 desde FAD 600
	int mon_k = 0, mon_bad = 0;
	logic tick_d = 0;
	always @(posedge clk) begin
		tick_d <= cd_tick;
		if (mon_on && tick_d && mon_k < 3 * 588 && !(mon_k == 0 && cd_l == 0 && cd_r == 0)) begin
			int sct, j;
			logic [15:0] wl, wr;
			sct = mon_k / 588; j = mon_k % 588;
			wl = {apat(600 + sct, 4 * j + 1), apat(600 + sct, 4 * j)};
			wr = {apat(600 + sct, 4 * j + 3), apat(600 + sct, 4 * j + 2)};
			if (cd_l !== wl || cd_r !== wr) begin
				if (mon_bad < 4) $display("  muestra %0d: %04x %04x, se esperaba %04x %04x", mon_k, cd_l, cd_r, wl, wr);
				mon_bad <= mon_bad + 1;
			end
			mon_k <= mon_k + 1;
		end
	end
	int tick_n = 0;
	always @(posedge clk) begin
		tick_n <= (tick_n == 19) ? 0 : tick_n + 1;
		cd_tick <= tick_on && tick_n == 19;
	end
	logic signed [15:0] cd_l, cd_r;
	logic m_we, m_busy = 0;
	logic [25:0] m_addr;
	logic [7:0] m_burst, m_be;
	logic [63:0] m_wdata;
	int errors = 0;
	always #5 clk = !clk;
	dc_gdrom #(.BUSY_CLKS(400), .MAIN_BASE(26'd0)) dut (.clk, .rst, .r_req, .r_we, .r_addr, .r_wdata, .r_ack, .r_rdata, .irq,
		.disc_in, .info_we, .info_addr, .info_data, .sec_lba, .sec_cnt, .sec_rd, .sec_ack, .sec_baddr, .sec_bdata, .sec_bwr,
		.cd_tick, .cd_l, .cd_r, .gd_start, .gdstar, .gdlen, .gd_done, .m_we, .m_addr, .m_burst, .m_wdata, .m_be, .m_busy);

	// los bytes de un sector: un patrón que depende del FAD
	function automatic logic [7:0] pat(input logic [31:0] fad, input int i);
		return 8'(fad * 7 + i * 13 + (i >> 8));
	endfunction
	// los 2352 bytes de un sector de audio
	function automatic logic [7:0] apat(input logic [31:0] fad, input int i);
		return 8'(fad * 3 + i * 5 + 1 + (i >> 8));
	endfunction
	// el HPS de mentira: tras 50 relojes, los bloques pedidos: datos (bloque FAD * 4) o audio (0x80000000 + FAD * 8)
	int reads = 0, areads = 0;
	initial forever begin
		@(posedge clk);
		if (sec_rd) begin
			logic [31:0] fad;
			logic raw;
			int n;
			raw = sec_lba[31];
			fad = raw ? (sec_lba & 32'h7FFFFFFF) >> 3 : sec_lba >> 2;
			n = (int'(sec_cnt) + 1) * 512;
			if (raw) areads++; else reads++;
			if (!raw && (sec_lba[1:0] != 0 || sec_cnt != 6'd3)) begin $display("FALLA: pedido de datos %08x de %0d bloques", sec_lba, sec_cnt + 1); errors++; end
			if (raw && (sec_lba[2:0] != 0 || sec_cnt != 6'd4)) begin $display("FALLA: pedido de audio %08x de %0d bloques", sec_lba, sec_cnt + 1); errors++; end
			repeat (50) @(posedge clk);
			sec_ack <= 1;
			for (int i = 0; i < n; i++) begin
				@(posedge clk); sec_bwr <= 1; sec_baddr <= 12'(i);
				sec_bdata <= raw ? ((i < 2352) ? apat(fad, i) : 8'h00) : pat(fad, i);
			end
			@(posedge clk); sec_bwr <= 0; sec_ack <= 0;
		end
	end
	// la memoria de mentira: ocupada a ratos
	logic [63:0] mem [logic [25:0]];
	int busy_n = 0;
	always @(posedge clk) begin
		busy_n <= busy_n + 1;
		m_busy <= (busy_n % 7) < 2;
		if (m_we && !m_busy) mem[m_addr] = m_wdata;
	end

	task automatic acc(input logic we, input logic [7:0] a, input logic [15:0] d, output logic [31:0] q);
		@(posedge clk); r_req <= 1; r_we <= we; r_addr <= a; r_wdata <= d;
		@(posedge clk); r_req <= 0;
		while (!r_ack) @(posedge clk);
		q = r_rdata;
		@(posedge clk);
	endtask
	task automatic expect8(input string what, input logic [31:0] got, input logic [7:0] want);
		if (got[7:0] !== want) begin $display("FALLA %s: %02x, se esperaba %02x", what, got[7:0], want); errors++; end
		else $display("ok    %s = %02x", what, got[7:0]);
	endtask
	task automatic packet12(input logic [7:0] b [0:11]);
		logic [31:0] q;
		acc(1, 8'h9C, 16'h00A0, q);
		for (int i = 0; i < 6; i++) acc(1, 8'h80, {b[2 * i + 1], b[2 * i]}, q);
	endtask
	task automatic wait_irq();
		int n = 0;
		while (!irq && n < 200000) begin @(posedge clk); n++; end
		if (!irq) begin $display("FALLA: sin interrupción"); errors++; end
	endtask

	initial begin
		logic [31:0] q;
		logic [7:0] b [0:11];
		logic [7:0] sec [0:1011];
		int bad, off;
		repeat (3) @(posedge clk); rst <= 0;
		// el bloque de información: TOC de alta densidad (pistas 3 y 4), formato 8, disco puesto
		for (int i = 0; i < 1024; i++) begin
			logic [7:0] v;
			v = (i < 12'h330) ? 8'hFF : 8'h00;
			if (i >= 12'h198 + 8 && i < 12'h198 + 12) v = (i == 12'h198 + 8) ? 8'h41 : (i == 12'h198 + 9) ? 8'h00 : (i == 12'h198 + 10) ? 8'hB0 : 8'h5E;
			// zona 0: pista 1 (datos, FAD 150) y pista 2 (audio, FAD 600); la sesión 0 termina en 0x0861B4
			if (i < 8) v = (i == 0) ? 8'h41 : (i == 3) ? 8'h96 : (i == 4) ? 8'h01 : (i == 6) ? 8'h02 : (i == 7) ? 8'h58 : 8'h00;
			if (i == 12'h333) v = 8'h08;
			if (i == 12'h334) v = 8'h61;
			if (i == 12'h335) v = 8'hB4;
			if (i == 12'h342) v = 8'h08;
			if (i == 12'h343) v = 8'h01;
			@(posedge clk); info_we <= 1; info_addr <= 10'(i); info_data <= v;
		end
		@(posedge clk); info_we <= 0; disc_in <= 1;
		acc(0, 8'h8C, 0, q); expect8("arranque: ocupado", q, 8'h00);
		repeat (500) @(posedge clk);
		acc(0, 8'h8C, 0, q); expect8("con disco (metido con el lector quieto): reposo, GD-ROM", q, 8'h82);
		// TOC de la zona de alta densidad: la entrada 2 (pista 3)
		b = '{8'h14, 8'h01, 8'h00, 8'h01, 8'h98, 0, 0, 0, 0, 0, 0, 0};
		packet12(b);
		wait_irq();
		acc(0, 8'h90, 0, q); expect8("TOC: bytes (bajo)", q, 8'h98);
		acc(0, 8'h94, 0, q); expect8("TOC: bytes (alto)", q, 8'h01);
		for (int i = 0; i < 4; i++) acc(0, 8'h80, 0, q);
		acc(0, 8'h80, 0, q); expect8("TOC entrada 2 byte 0", q, 8'h41); expect8("TOC entrada 2 byte 1", q >> 8, 8'h00);
		acc(0, 8'h80, 0, q); expect8("TOC entrada 2 byte 2", q, 8'hB0); expect8("TOC entrada 2 byte 3", q >> 8, 8'h5E);
		for (int i = 6; i < 204; i++) acc(0, 8'h80, 0, q);
		acc(0, 8'h9C, 0, q); expect8("TOC: final (CHECK: queda el sentido 6 del arranque)", q, 8'h41);
		// 0x71: 1012 bytes; lo que lee la BIOS de ellos
		b = '{8'h71, 8'h1F, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0};
		packet12(b);
		wait_irq();
		for (int i = 0; i < 506; i++) begin acc(0, 8'h80, 0, q); sec[2 * i] = q[7:0]; sec[2 * i + 1] = q[15:8]; end
		acc(0, 8'h9C, 0, q); expect8("0x71: final", q, 8'h40);
		off = 0;
		begin
			string got;
			logic [7:0] first;
			got = "";
			for (int i = 0; i < 43; i++) begin
				logic [7:0] c;
				off++;
				off += sec[off] - 2;
				c = sec[off]; off++;
				if (i == 0) first = c; else got = {got, string'(c)};
			end
			expect8("0x71: resultado", first, 8'h1F);
			if (got != "T-0000000 SEGA ENTERPRISESSEGA SEGAKATANA ") begin $display("FALLA 0x71: '%s'", got); errors++; end
			else $display("ok    0x71: '%s'", got);
		end
		// CD_READ por PIO: 2 sectores desde el FAD 45150
		b = '{8'h30, 8'h24, 8'h00, 8'hB0, 8'h5E, 0, 0, 0, 8'h00, 8'h00, 8'h02, 0};
		acc(1, 8'h84, 16'h0000, q);
		packet12(b);
		for (int s = 0; s < 2; s++) begin
			wait_irq();
			acc(0, 8'h9C, 0, q); expect8($sformatf("PIO sector %0d: DRQ", s), q, 8'h48);
			bad = 0;
			for (int i = 0; i < 1024; i++) begin
				acc(0, 8'h80, 0, q);
				if (q[7:0] !== pat(45150 + s, 2 * i) || q[15:8] !== pat(45150 + s, 2 * i + 1)) bad++;
			end
			if (bad) begin $display("FALLA PIO sector %0d: %0d palabras mal", s, bad); errors++; end
			else $display("ok    PIO sector %0d: 1024 palabras bien", s);
		end
		wait_irq();
		acc(0, 8'h9C, 0, q); expect8("PIO: final", q, 8'h40);
		// CD_READ por DMA: 3 sectores desde el FAD 45160, en dos DMA (4096 bytes y 2048)
		b = '{8'h30, 8'h24, 8'h00, 8'hB0, 8'h68, 0, 0, 0, 8'h00, 8'h00, 8'h03, 0};
		acc(1, 8'h84, 16'h0001, q);
		packet12(b);
		repeat (20) @(posedge clk);
		gdstar <= 32'h0C001000; gdlen <= 32'd4096; @(posedge clk); gd_start <= 1; @(posedge clk); gd_start <= 0;
		while (!gd_done) @(posedge clk);
		$display("ok    DMA 1: fin");
		gdstar <= 32'h0C002000; gdlen <= 32'd2048; @(posedge clk); gd_start <= 1; @(posedge clk); gd_start <= 0;
		while (!gd_done) @(posedge clk);
		$display("ok    DMA 2: fin");
		wait_irq();
		acc(0, 8'h9C, 0, q); expect8("DMA: final", q, 8'h40);
		bad = 0;
		for (int s = 0; s < 3; s++)
			for (int w = 0; w < 256; w++) begin
				logic [25:0] a;
				logic [63:0] want;
				a = 26'((32'h001000 + s * 2048 + w * 8) >> 3);
				for (int k = 0; k < 8; k++) want[8 * k +: 8] = pat(45160 + s, w * 8 + k);
				if (!mem.exists(a) || mem[a] !== want) begin
					if (bad < 4) $display("  DMA sector %0d palabra %0d: %016x, se esperaba %016x", s, w, mem.exists(a) ? mem[a] : 64'hx, want);
					bad++;
				end
			end
		if (bad) begin $display("FALLA DMA: %0d palabras mal", bad); errors++; end
		else $display("ok    DMA: 768 palabras bien en la RAM");
		if (reads != 5) begin $display("FALLA: %0d sectores pedidos, se esperaban 5", reads); errors++; end
		// audio de CD: la pista 2 desde FAD 600 hasta 603 (3 sectores), sin repetir; un tic de muestra cada 20 relojes
		b = '{8'h20, 8'h01, 8'h00, 8'h02, 8'h58, 0, 8'h00, 0, 8'h00, 8'h02, 8'h5B, 0};
		packet12(b);
		wait_irq();
		acc(0, 8'h9C, 0, q); expect8("CD_PLAY: final", q, 8'h40);
		acc(0, 8'h8C, 0, q); expect8("CD_PLAY: estado reproduciendo, GD-ROM", q, 8'h83);
		begin
			logic [7:0] sc [0:13];
			int waitn;
			tick_on = 1; mon_on = 1;
			waitn = 0;
			while (mon_k < 300) @(posedge clk);
			// a mitad: el subcódigo dice reproduciendo (las muestras siguen saliendo mientras)
			b = '{8'h40, 8'h01, 0, 8'h00, 8'h0E, 0, 0, 0, 0, 0, 0, 0};
			packet12(b);
			wait_irq();
			for (int w = 0; w < 7; w++) begin acc(0, 8'h80, 0, q); sc[2 * w] = q[7:0]; sc[2 * w + 1] = q[15:8]; end
			acc(0, 8'h9C, 0, q); expect8("subcódigo durante: final (CHECK: el sentido 6 del arranque sigue)", q, 8'h41);
			expect8("subcódigo durante: reproduciendo", sc[1], 8'h11);
			expect8("subcódigo durante: pista", sc[5], 8'h02);
			while (mon_k < 3 * 588 && waitn < 400000) begin @(posedge clk); waitn++; end
			if (mon_k < 3 * 588) begin $display("FALLA audio: %0d muestras de %0d", mon_k, 3 * 588); errors++; end
			else if (mon_bad) begin $display("FALLA audio: %0d muestras mal", mon_bad); errors++; end
			else $display("ok    audio: 1764 muestras bien");
			repeat (3000) @(posedge clk);
			tick_on = 0; mon_on = 0;
		end
		acc(0, 8'h8C, 0, q); expect8("audio al final: pausa", q, 8'h81);
		begin
			logic [7:0] sc [0:13];
			b = '{8'h40, 8'h01, 0, 8'h00, 8'h0E, 0, 0, 0, 0, 0, 0, 0};
			packet12(b);
			wait_irq();
			acc(0, 8'h90, 0, q); expect8("subcódigo: bytes", q, 8'h0E);
			for (int w = 0; w < 7; w++) begin acc(0, 8'h80, 0, q); sc[2 * w] = q[7:0]; sc[2 * w + 1] = q[15:8]; end
			acc(0, 8'h9C, 0, q); expect8("subcódigo: final (CHECK: el sentido 6)", q, 8'h41);
			expect8("subcódigo: terminado", sc[1], 8'h13);
			expect8("subcódigo: control (audio)", sc[4], 8'h01);
			expect8("subcódigo: pista", sc[5], 8'h02);
			expect8("subcódigo: tiempo en la pista", sc[9], 8'h02);
			expect8("subcódigo: FAD (alto)", sc[12], 8'h02);
			expect8("subcódigo: FAD (bajo)", sc[13], 8'h5A);
		end
		// MSF (modo 2): la misma conversión para el principio (bytes 2..4) y el final (8..10), 2026-12-25
		begin
			logic [7:0] sc [0:13];
			int a0;
			// seek a 01:02:03 = FAD 4500 + 150 + 3 = 4653 (0x122D): pausa ahí
			b = '{8'h21, 8'h02, 8'h01, 8'h02, 8'h03, 0, 0, 0, 0, 0, 0, 0};
			packet12(b);
			wait_irq();
			acc(0, 8'h9C, 0, q); expect8("seek MSF: final", q, 8'h40);
			b = '{8'h40, 8'h01, 0, 8'h00, 8'h0E, 0, 0, 0, 0, 0, 0, 0};
			packet12(b);
			wait_irq();
			for (int w = 0; w < 7; w++) begin acc(0, 8'h80, 0, q); sc[2 * w] = q[7:0]; sc[2 * w + 1] = q[15:8]; end
			acc(0, 8'h9C, 0, q);
			expect8("seek MSF: FAD (byte 1)", sc[11], 8'h00);
			expect8("seek MSF: FAD (byte 2)", sc[12], 8'h12);
			expect8("seek MSF: FAD (byte 3)", sc[13], 8'h2D);
			a0 = areads;
			// play de 01:02:03 a 01:02:03: el principio no está antes del final, no se lee nada
			b = '{8'h20, 8'h02, 8'h01, 8'h02, 8'h03, 0, 8'h00, 0, 8'h01, 8'h02, 8'h03, 0};
			packet12(b);
			wait_irq();
			acc(0, 8'h9C, 0, q);
			repeat (3000) @(posedge clk);
			if (areads != a0) begin $display("FALLA play MSF vacío: %0d sectores pedidos", areads - a0); errors++; end
			else $display("ok    play MSF de 01:02:03 a 01:02:03: nada que leer");
			// play de 01:02:03 a 01:02:04: un sector
			b = '{8'h20, 8'h02, 8'h01, 8'h02, 8'h03, 0, 8'h00, 0, 8'h01, 8'h02, 8'h04, 0};
			packet12(b);
			wait_irq();
			acc(0, 8'h9C, 0, q);
			repeat (3000) @(posedge clk);
			if (areads != a0 + 1) begin $display("FALLA play MSF: %0d sectores pedidos, se esperaba 1", areads - a0); errors++; end
			else $display("ok    play MSF de 01:02:03 a 01:02:04: un sector");
			// stop
			b = '{8'h21, 8'h03, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0};
			packet12(b);
			wait_irq();
			acc(0, 8'h9C, 0, q);
		end
		// el disco sacado y vuelto a meter con el lector quieto: gira de nuevo y queda en reposo (0x82), como Flycast
		disc_in <= 0; repeat (600) @(posedge clk);
		acc(0, 8'h8C, 0, q); expect8("sin disco tras sacarlo", q, 8'h07);
		disc_in <= 1; repeat (20) @(posedge clk);
		acc(0, 8'h8C, 0, q); expect8("disco metido: ocupado", q, 8'h00);
		repeat (600) @(posedge clk);
		acc(0, 8'h8C, 0, q); expect8("disco metido: reposo, GD-ROM", q, 8'h82);
		// un reset con el disco puesto: reposo al terminar de girar; un disco que llega mientras gira: pausa
		rst <= 1; repeat (3) @(posedge clk); rst <= 0;
		repeat (600) @(posedge clk);
		acc(0, 8'h8C, 0, q); expect8("reset con disco: reposo", q, 8'h82);
		disc_in <= 0; repeat (600) @(posedge clk);
		rst <= 1; repeat (3) @(posedge clk); rst <= 0;
		repeat (50) @(posedge clk); disc_in <= 1;
		repeat (600) @(posedge clk);
		acc(0, 8'h8C, 0, q); expect8("disco llegado durante el giro: pausa", q, 8'h81);
		if (areads != 4) begin $display("FALLA: %0d sectores de audio pedidos, se esperaban 4", areads); errors++; end
		if (errors == 0) $display("dc_gdrom con disco: todo bien"); else $display("dc_gdrom con disco: %0d fallas", errors);
		$finish;
	end
endmodule
