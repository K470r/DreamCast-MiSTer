// tb_gdrom_disc.sv: dc_gdrom.sv con disco: el bloque de información que manda el HPS, el arranque (estado pausa,
// formato GD-ROM), el TOC de la zona de alta densidad, la respuesta 0x71 (decodificada como lo hace la BIOS), y la
// lectura de sectores por PIO y por DMA con un HPS y una memoria de mentira. sim/dc/run_gdrom.sh la corre.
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
	logic [10:0] sec_baddr = 0;
	logic m_we, m_busy = 0;
	logic [25:0] m_addr;
	logic [7:0] m_burst, m_be;
	logic [63:0] m_wdata;
	int errors = 0;
	always #5 clk = !clk;
	dc_gdrom #(.BUSY_CLKS(400), .MAIN_BASE(26'd0)) dut (.clk, .rst, .r_req, .r_we, .r_addr, .r_wdata, .r_ack, .r_rdata, .irq,
		.disc_in, .info_we, .info_addr, .info_data, .sec_lba, .sec_rd, .sec_ack, .sec_baddr, .sec_bdata, .sec_bwr,
		.gd_start, .gdstar, .gdlen, .gd_done, .m_we, .m_addr, .m_burst, .m_wdata, .m_be, .m_busy);

	// los bytes de un sector: un patrón que depende del FAD
	function automatic logic [7:0] pat(input logic [31:0] fad, input int i);
		return 8'(fad * 7 + i * 13 + (i >> 8));
	endfunction
	// el HPS de mentira: tras 50 relojes, los 2048 bytes del sector pedido
	int reads = 0;
	initial forever begin
		@(posedge clk);
		if (sec_rd) begin
			logic [31:0] fad;
			fad = sec_lba; reads++;
			repeat (50) @(posedge clk);
			sec_ack <= 1;
			for (int i = 0; i < 2048; i++) begin @(posedge clk); sec_bwr <= 1; sec_baddr <= 11'(i); sec_bdata <= pat(fad, i); end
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
			if (i == 12'h342) v = 8'h08;
			if (i == 12'h343) v = 8'h01;
			@(posedge clk); info_we <= 1; info_addr <= 10'(i); info_data <= v;
		end
		@(posedge clk); info_we <= 0; disc_in <= 1;
		acc(0, 8'h8C, 0, q); expect8("arranque: ocupado", q, 8'h00);
		repeat (500) @(posedge clk);
		acc(0, 8'h8C, 0, q); expect8("con disco: pausa, GD-ROM", q, 8'h81);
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
		if (errors == 0) $display("dc_gdrom con disco: todo bien"); else $display("dc_gdrom con disco: %0d fallas", errors);
		$finish;
	end
endmodule
