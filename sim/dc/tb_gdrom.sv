// tb_gdrom.sv: prueba de dc_gdrom.sv sin disco: el arranque del lector (ocupado y sin DRDY tras el reset, SET FEATURES
// como lo hace la BIOS, después vacío con el sentido 6 / 0x29), REQ_STAT por paquete, sentido tras un CD_READ y el
// IDENTIFY de ATA. sim/dc/run_gdrom.sh la compila con Verilator y la corre.
`timescale 1ns/1ps
module tb_gdrom;
	logic clk = 0, rst = 1;
	logic r_req = 0, r_we = 0, r_ack, irq, gd_done;
	logic [7:0] r_addr = 0;
	logic [15:0] r_wdata = 0;
	logic [31:0] r_rdata;
	int errors = 0;
	always #5 clk = !clk;
	logic sec_rd, m_we;
	logic [31:0] sec_lba;
	logic [5:0]  sec_cnt;
	logic signed [15:0] cd_l, cd_r;
	logic [25:0] m_addr;
	logic [7:0] m_burst, m_be;
	logic [63:0] m_wdata;
	dc_gdrom #(.BUSY_CLKS(400)) dut (.clk, .rst, .r_req, .r_we, .r_addr, .r_wdata, .r_ack, .r_rdata, .irq,
		.disc_in(1'b0), .info_we(1'b0), .info_addr(10'd0), .info_data(8'd0), .sec_lba, .sec_cnt, .sec_rd, .sec_ack(1'b0),
		.sec_baddr(12'd0), .sec_bdata(8'd0), .sec_bwr(1'b0), .cd_tick(1'b0), .cd_l, .cd_r,
		.gd_start(1'b0), .gdstar(32'd0), .gdlen(32'd0), .gd_done, .m_we, .m_addr, .m_burst, .m_wdata, .m_be, .m_busy(1'b0));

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
	task automatic packet(input logic [7:0] b0, input logic [7:0] b2, input logic [7:0] b4);
		logic [31:0] q;
		acc(1, 8'h9C, 16'h00A0, q);
		acc(0, 8'h18, 0, q); expect8("A0: DRQ", q & 32'h08, 8'h08);
		acc(1, 8'h80, {8'h00, b0}, q);
		acc(1, 8'h80, {8'h00, b2}, q);
		acc(1, 8'h80, {8'h00, b4}, q);
		acc(1, 8'h80, 0, q); acc(1, 8'h80, 0, q); acc(1, 8'h80, 0, q);
		// the drive is busy (BSY) for a few clocks while it takes the command, as a real one; the BIOS waits for it
		do acc(0, 8'h18, 0, q); while (q[7]);
	endtask

	initial begin
		logic [31:0] q;
		repeat (3) @(posedge clk); rst <= 0; @(posedge clk);
		// the spin-up after the reset: what Flycast shows the BIOS (status 0x00, state 0), its SET FEATURES
		acc(0, 8'h18, 0, q); expect8("arranque: estado alterno", q, 8'h00);
		acc(0, 8'h8C, 0, q); expect8("arranque: sector number (ocupado)", q, 8'h00);
		acc(1, 8'h18, 16'h0008, q); acc(1, 8'h88, 16'h000B, q); acc(1, 8'h84, 16'h0003, q);
		acc(1, 8'h9C, 16'h00EF, q);
		acc(0, 8'h9C, 0, q); expect8("arranque: EF, estado", q, 8'h41);
		acc(0, 8'h84, 0, q); expect8("arranque: EF, error (sentido 2)", q & 32'hF0, 8'h20);
		repeat (400) @(posedge clk);
		acc(0, 8'h8C, 0, q); expect8("sector number (sin disco)", q, 8'h07);
		packet(8'h13, 8'h00, 8'd10);
		acc(0, 8'h80, 0, q); expect8("arranque: REQ_ERROR byte 0", q, 8'hF0);
		acc(0, 8'h80, 0, q); expect8("arranque: REQ_ERROR clave (encendido)", q, 8'h06);
		repeat (2) acc(0, 8'h80, 0, q);
		acc(0, 8'h80, 0, q); expect8("arranque: REQ_ERROR ASC", q, 8'h29);
		acc(0, 8'h9C, 0, q); expect8("estado tras el sentido", q, 8'h40);
		// REQ_STAT, 10 bytes
		packet(8'h10, 8'h00, 8'd10);
		if (!irq) begin $display("FALLA REQ_STAT: sin interrupción"); errors++; end
		acc(0, 8'h9C, 0, q); expect8("REQ_STAT: DRQ", q & 32'h08, 8'h08);
		if (irq) begin $display("FALLA: leer el estado no bajó la interrupción"); errors++; end
		acc(0, 8'h88, 0, q); expect8("REQ_STAT: IO", q, 8'h02);
		acc(0, 8'h90, 0, q); expect8("REQ_STAT: bytes", q, 8'd10);
		acc(0, 8'h80, 0, q); expect8("REQ_STAT byte 0 (estado)", q, 8'h07);
		repeat (4) acc(0, 8'h80, 0, q);
		acc(0, 8'h9C, 0, q); expect8("REQ_STAT: final", q, 8'h40);
		acc(0, 8'h88, 0, q); expect8("REQ_STAT: IO y CoD", q, 8'h03);
		// CD_READ sin disco: CHECK, sentido 2 / 3A
		packet(8'h30, 8'h00, 8'h00);
		acc(0, 8'h9C, 0, q); expect8("CD_READ: CHECK", q, 8'h41);
		acc(0, 8'h84, 0, q); expect8("CD_READ: error (sentido 2)", q & 32'hF0, 8'h20);
		packet(8'h13, 8'h00, 8'd10);
		acc(0, 8'h80, 0, q); expect8("REQ_ERROR byte 0", q, 8'hF0);
		acc(0, 8'h80, 0, q); expect8("REQ_ERROR byte 2 (clave)", q, 8'h02);
		repeat (2) acc(0, 8'h80, 0, q);
		acc(0, 8'h80, 0, q); expect8("REQ_ERROR byte 8 (ASC)", q, 8'h3A);
		acc(0, 8'h9C, 0, q); expect8("REQ_ERROR: final sin CHECK", q, 8'h40);
		// IDENTIFY (A1): 80 bytes, "SE" en el byte 16
		acc(1, 8'h9C, 16'h00A1, q);
		repeat (8) acc(0, 8'h80, 0, q);
		acc(0, 8'h80, 0, q); expect8("A1 byte 16", q, "S");
		if (errors == 0) $display("dc_gdrom: todo bien"); else $display("dc_gdrom: %0d fallas", errors);
		$finish;
	end
endmodule
