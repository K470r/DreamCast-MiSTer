// tb_maple_vmu.sv: holly_maple.sv con DREAMCAST y un VMU en el bus A (docs/fase3-vmu.md): listas de comandos en una
// memoria de mentira (64 bits, como la DDR3) y las respuestas comparadas con lo que hace Flycast (maple_sega_vmu): el
// mando avisa del VMU (remitente 0x21), el estado del VMU, la información del medio sin formato y con formato, la
// escritura de un bloque en sus cuatro fases (los bytes en la memoria del VMU), su lectura, el reloj, y sin VMU en el
// bus B (0xFFFFFFFF). sim/dc/run_maple_vmu.sh la corre.
`timescale 1ns/1ps
module tb_maple_vmu;
	import aw_pkg::*;
	logic clk = 0, rst = 1;
	always #5 clk = ~clk;
	logic start = 0, done;
	logic [31:0] mdstar = 32'h0C001000;
	logic [15:0] pad [0:3];
	logic [31:0] axis [0:3];
	logic [15:0] trig [0:3];
	logic m_rd, m_we, m_busy = 0, m_rvalid = 0;
	logic [25:0] m_addr;
	logic [7:0] m_burst, m_be;
	logic [63:0] m_wdata, m_rdata;
	logic occ_set; logic [1:0] occ_bus;
	int errors = 0;
	logic mk; logic [1:0] mk_bus; logic [7:0] mk_sec;
	int marks5 = 0, marks_other = 0;
	always @(posedge clk) if (mk) begin if (mk_sec == 8'd5 && mk_bus == 2'd0) marks5++; else marks_other++; end

	initial for (int b = 0; b < 4; b++) begin pad[b] = 0; axis[b] = 32'h80808080; trig[b] = 0; end

	holly_maple dut (.clk, .rst, .start, .mdstar, .mmsel(1'b1), .present(4'b0011), .pad, .axis, .trig, .gun(4'd0),
		.gun_trig(4'd0), .occ_set, .occ_bus, .occ_end(1'b0), .done, .vmu(4'b0001), .pause(1'b0), .idle(), .vmu_mark(mk),
		.vmu_mark_bus(mk_bus), .vmu_mark_sec(mk_sec),
		.m_rd, .m_we, .m_addr, .m_burst, .m_wdata, .m_be, .m_busy, .m_rvalid, .m_rdata);

	// la memoria: palabras de 64 bits por dirección de m_addr; la lectura vuelve dos relojes después
	logic [63:0] mem [logic [25:0]];
	logic [25:0] ra1, ra2; logic rv1 = 0, rv2 = 0;
	always @(posedge clk) begin
		rv2 <= rv1; ra2 <= ra1; rv1 <= m_rd && !m_busy; ra1 <= m_addr;
		m_rvalid <= rv2; m_rdata <= mem.exists(ra2) ? mem[ra2] : 64'd0;
		if (m_we && !m_busy) begin
			logic [63:0] o;
			o = mem.exists(m_addr) ? mem[m_addr] : 64'd0;
			for (int k = 0; k < 8; k++) if (m_be[k]) o[8 * k +: 8] = m_wdata[8 * k +: 8];
			mem[m_addr] = o;
		end
	end
	function automatic logic [25:0] mw(input logic [31:0] a); return MAIN_BASE + {5'd0, a[23:3]}; endfunction
	task automatic wr32(input logic [31:0] a, input logic [31:0] v);
		logic [63:0] o;
		o = mem.exists(mw(a)) ? mem[mw(a)] : 64'd0;
		if (a[2]) o[63:32] = v; else o[31:0] = v;
		mem[mw(a)] = o;
	endtask
	function automatic logic [31:0] rd32(input logic [31:0] a);
		logic [63:0] o;
		o = mem.exists(mw(a)) ? mem[mw(a)] : 64'd0;
		return a[2] ? o[63:32] : o[31:0];
	endfunction
	function automatic logic [7:0] vbyte(input logic [16:0] a);
		logic [25:0] k; logic [63:0] o;
		k = CART_BASE + {12'd0, a[16:3]};
		o = mem.exists(k) ? mem[k] : 64'd0;
		return o[8 * a[2:0] +: 8];
	endfunction
	task automatic expect32(input string what, input logic [31:0] got, input logic [31:0] want);
		if (got !== want) begin $display("FALLA %s: %08x, se esperaba %08x", what, got, want); errors++; end
		else $display("ok    %s = %08x", what, got);
	endtask

	// una trama: bus, comando, destinatario, datos; la respuesta en 0x0C002000
	localparam logic [31:0] ANS = 32'h0C002000;
	task automatic frame(input logic [1:0] bus, input logic [7:0] cmd, input logic [7:0] to, input logic [31:0] d [],
		input int nd);
		wr32(mdstar, {1'b1, 13'd0, bus, 5'd0, 3'd0, 8'(nd)});
		wr32(mdstar + 4, ANS);
		wr32(mdstar + 8, {8'(nd), 8'h00, to, cmd});
		for (int k = 0; k < nd; k++) wr32(mdstar + 12 + 4 * k, d[k]);
		@(posedge clk) start <= 1; @(posedge clk) start <= 0;
		wait (done); @(posedge clk);
	endtask

	initial begin
		logic [31:0] d [];
		d = new[40];
		repeat (3) @(posedge clk); rst <= 0;
		// el mando del bus A con su VMU: el remitente de la respuesta lleva el bit de la ranura 1
		frame(2'd0, 8'd1, 8'h20, d, 0);
		expect32("mando: cabecera (remitente 0x21)", rd32(ANS), {8'd28, 8'h21, 8'h00, 8'd5});
		// el VMU: su estado
		frame(2'd0, 8'd1, 8'h01, d, 0);
		expect32("VMU: cabecera", rd32(ANS), {8'd28, 8'h01, 8'h00, 8'd5});
		expect32("VMU: funciones", rd32(ANS + 4), 32'h0E000000);
		expect32("VMU: datos del almacenamiento", rd32(ANS + 16), 32'h00410F00);
		expect32("VMU: nombre", rd32(ANS + 20), 32'h695600FF);
		expect32("VMU: consumo", rd32(ANS + 112), 32'h0082007C);
		frame(2'd0, 8'd2, 8'h01, d, 0);
		expect32("VMU estado completo: cabecera", rd32(ANS), {8'd48, 8'h01, 8'h00, 8'd6});
		expect32("VMU estado completo: versión", rd32(ANS + 4 * 29), 32'h73726556);
		// la información del medio sin formato
		d[0] = 32'h02000000;
		frame(2'd0, 8'h0A, 8'h01, d, 2);
		expect32("medio sin formato: cabecera", rd32(ANS), {8'd7, 8'h01, 8'h00, 8'd8});
		expect32("medio sin formato: palabra 1", rd32(ANS + 8), 32'h000000FF);
		expect32("medio sin formato: palabra 5", rd32(ANS + 24), 32'h001F00C8);
		// escribir el bloque 5 en sus cuatro fases (32 palabras cada una)
		for (int ph = 0; ph < 4; ph++) begin
			d[0] = 32'h02000000; d[1] = {8'd5, 8'd0, 8'(ph), 8'd0};
			for (int k = 0; k < 32; k++) d[2 + k] = {8'(ph), 8'(k), 8'hA5, 8'(k * 4 + ph)};
			frame(2'd0, 8'h0C, 8'h01, d, 34);
			expect32($sformatf("escritura fase %0d: respuesta", ph), rd32(ANS), {8'd0, 8'h01, 8'h00, 8'd7});
		end
		expect32("marcas del sector 5 (una por palabra escrita)", marks5, 128);
		expect32("marcas de otros sectores", marks_other, 0);
		begin
			int bad = 0;
			for (int ph = 0; ph < 4; ph++) for (int k = 0; k < 32; k++) begin
				logic [31:0] v; logic [16:0] a;
				a = 17'(5 * 512 + ph * 128 + k * 4);
				v = {vbyte(a + 3), vbyte(a + 2), vbyte(a + 1), vbyte(a)};
				if (v !== {8'(ph), 8'(k), 8'hA5, 8'(k * 4 + ph)}) bad++;
			end
			if (bad) begin $display("FALLA memoria del VMU: %0d palabras mal", bad); errors++; end
			else $display("ok    memoria del VMU: el bloque 5 escrito (128 palabras)");
		end
		// leerlo
		d[0] = 32'h02000000; d[1] = {8'd5, 8'd0, 8'd0, 8'd0};
		frame(2'd0, 8'h0B, 8'h01, d, 2);
		expect32("lectura: cabecera", rd32(ANS), {8'd130, 8'h01, 8'h00, 8'd8});
		expect32("lectura: función", rd32(ANS + 4), 32'h02000000);
		expect32("lectura: posición", rd32(ANS + 8), {8'd5, 8'd0, 8'd0, 8'd0});
		begin
			int bad = 0;
			for (int ph = 0; ph < 4; ph++) for (int k = 0; k < 32; k++)
				if (rd32(ANS + 12 + 4 * (ph * 32 + k)) !== {8'(ph), 8'(k), 8'hA5, 8'(k * 4 + ph)}) bad++;
			if (bad) begin $display("FALLA lectura: %0d palabras mal", bad); errors++; end
			else $display("ok    lectura: las 128 palabras del bloque 5");
		end
		// un bloque raíz con formato (0x00FF en 0x40 del bloque 255): la información del medio sale de ahí
		d[0] = 32'h02000000; d[1] = {8'd255, 8'd0, 8'd0, 8'd0};
		for (int k = 0; k < 32; k++) d[2 + k] = 32'h0;
		frame(2'd0, 8'h0C, 8'h01, d, 34);
		d[2 + 16] = 32'h000000FF; d[2 + 17] = 32'h00FE00FF; d[2 + 21] = 32'h12345678;
		frame(2'd0, 8'h0C, 8'h01, d, 34);
		d[0] = 32'h02000000;
		frame(2'd0, 8'h0A, 8'h01, d, 2);
		expect32("medio con formato: palabra 1", rd32(ANS + 8), 32'h000000FF);
		expect32("medio con formato: palabra 6", rd32(ANS + 28), 32'h12345678);
		// el reloj
		d[0] = 32'h08000000; d[1] = 32'h0;
		frame(2'd0, 8'h0B, 8'h01, d, 2);
		expect32("reloj: cabecera", rd32(ANS), {8'd3, 8'h01, 8'h00, 8'd8});
		// fuera de los 128 KB: error de archivo
		d[0] = 32'h02000000; d[1] = {8'hFF, 8'h01, 8'd3, 8'd0};   // bloque 0x1FF, fase 3
		frame(2'd0, 8'h0C, 8'h01, d, 34);
		expect32("escritura fuera: error de archivo", rd32(ANS), {8'd0, 8'h01, 8'h00, 8'hFB});
		// el bus B: mando sin VMU
		frame(2'd1, 8'd1, 8'h20, d, 0);
		expect32("mando sin VMU: cabecera (remitente 0x20)", rd32(ANS), {8'd28, 8'h20, 8'h00, 8'd5});
		frame(2'd1, 8'd1, 8'h01, d, 0);
		expect32("sin VMU: nadie", rd32(ANS), 32'hFFFFFFFF);
		if (errors == 0) $display("holly_maple con VMU: todo bien"); else $display("holly_maple con VMU: %0d fallas", errors);
		$finish;
	end
	initial begin #50ms; $display("FALLA: tiempo agotado"); $finish; end
endmodule
