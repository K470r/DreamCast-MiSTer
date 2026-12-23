// tb_flash_sd.sv: dc_flash_sd.sv with aw_nvram.sv, a DDR3 port that answers late and at random, and hps_io's side of
// image 1 as Main_MiSTer plays it (a sector a request, its bytes some clocks apart). +img= a 128 KB image (hex, a byte
// a line). Checks: the mount puts the image into the flash's copy; writes into the copy (as the BIOS's, sram_wr) reach
// the image after a quiet while, and on the OSD's opening; a write during a save is saved too; a read-only image
// loads but is never written.
`timescale 1ns/1ps
module tb_flash_sd;
	logic clk = 0; always #5 clk = ~clk;
	localparam logic [25:0] BASE = 26'h084_0000;

	logic [7:0]  img [0:131071];        // the file on the SD card
	logic [63:0] ddr [0:16383];         // the flash's copy in DDR3
	string f;
	int errs = 0;

	// hps_io's image 1
	logic        img_mounted = 0, img_readonly = 0, osd = 0, flash_dl = 0;
	logic [63:0] img_size = 64'd131072;
	logic [31:0] sd_lba;
	logic        sd_rd, sd_wr, sd_ack = 0, sd_buff_wr = 0;
	logic [13:0] sd_buff_addr = 0;
	logic [7:0]  sd_buff_dout = 0, sd_buff_din;
	// the machine's writes
	logic        sram_wr = 0;
	logic [13:0] sram_wa = 0;
	// between the module and aw_nvram
	logic        nv_dl, nv_wr, nv_ul, nv_stall, nv_busy;
	logic [16:0] nv_addr;
	logic [7:0]  nv_wdata, nv_rdata;
	logic        ld_on, ld_wr, hold;
	logic [16:0] ld_addr;
	logic [7:0]  ld_din;
	logic        m_rd, m_we, m_busy, m_rvalid;
	logic [25:0] m_addr;
	logic [63:0] m_wdata, m_rdata;
	logic [7:0]  m_be;

	dc_flash_sd #(.WAIT_W(10), .IDLE_W(12)) dut (.*);
	logic nv_rst = 1;
	aw_nvram #(.SRAM_BASE(BASE)) u_nv (.clk, .rst(nv_rst), .clr(1'b0), .dl(nv_dl), .wr(nv_wr), .ul(nv_ul), .addr(nv_addr),
		.wdata(nv_wdata), .rdata(nv_rdata), .stall(nv_stall), .busy(nv_busy), .own(1'b1), .m_rd, .m_we, .m_addr, .m_wdata,
		.m_be, .m_busy, .m_rvalid, .m_rdata);

	// the DDR3 port: busy at random, a read's data 5-12 clocks later
	int rq = 0, rlat = 0;
	logic [13:0] rwa;
	always @(posedge clk) begin
		m_busy <= ($urandom % 4) == 0;
		m_rvalid <= 0;
		if (m_we && !m_busy) for (int b = 0; b < 8; b++) if (m_be[b]) ddr[m_addr - BASE][8*b +: 8] <= m_wdata[8*b +: 8];
		if (m_rd && !m_busy) begin rq <= 1; rlat <= 5 + $urandom % 8; rwa <= 14'(m_addr - BASE); end
		if (rq) begin if (rlat == 0) begin rq <= 0; m_rvalid <= 1; m_rdata <= ddr[rwa]; end else rlat <= rlat - 1; end
	end

	// Main_MiSTer's side: a read fills the buffer, a write takes it (sd_buff_din a clock after the address)
	initial begin
		forever begin
			@(posedge clk);
			if (sd_rd || sd_wr) begin
				automatic logic w = sd_wr;
				automatic int l = sd_lba;
				repeat (3) @(posedge clk); sd_ack <= 1;
				for (int i = 0; i < 512; i++) begin
					repeat (2) @(posedge clk);
					sd_buff_addr <= 14'(i);
					if (!w) begin sd_buff_dout <= img[l*512+i]; sd_buff_wr <= 1; @(posedge clk); sd_buff_wr <= 0; end
					else begin repeat (2) @(posedge clk); if (!img_readonly) img[l*512+i] = sd_buff_din; end
				end
				@(posedge clk); sd_ack <= 0;
			end
		end
	end

	task automatic poke(int a, logic [7:0] v);  // the machine writes a byte of the flash
		ddr[a >> 3][8*(a & 7) +: 8] = v;
		@(posedge clk); sram_wr <= 1; sram_wa <= 14'(a >> 3); @(posedge clk); sram_wr <= 0;
	endtask
	function automatic int diff();
		int n = 0;
		for (int a = 0; a < 131072; a++) if (img[a] !== ddr[a >> 3][8*(a & 7) +: 8]) n++;
		return n;
	endfunction
	task automatic expect0(string what);
		automatic int n = diff();
		if (n) begin $display("MAL %s: %0d bytes distintos", what, n); errs++; end else $display("bien %s", what);
	endtask

	initial begin
		if (!$value$plusargs("img=%s", f)) $fatal(1, "falta +img");
		$readmemh(f, img);
		for (int w = 0; w < 16384; w++) ddr[w] = 64'h5A5A_5A5A_5A5A_5A5A;   // what boot1.rom would have left
		repeat (3) @(posedge clk); nv_rst <= 0;
		// boot1.rom's load ends: the wait for the mount holds the machine
		repeat (5) @(posedge clk); flash_dl <= 1; repeat (5) @(posedge clk); flash_dl <= 0;
		repeat (5) @(posedge clk);
		if (!hold) begin $display("MAL: no espera el montaje"); errs++; end
		// the mount
		@(posedge clk); img_mounted <= 1; @(posedge clk); img_mounted <= 0;
		repeat (5) @(posedge clk);
		while (hold) @(posedge clk);
		expect0("montaje: la imagen en la copia de la flash");
		// the BIOS writes a few bytes in two sectors, then nothing: saved after the quiet while
		poke('h1C000 + 224*64 + 2, 8'h12); poke('h1C000 + 224*64 + 62, 8'h34); poke('h1F000, 8'h00);
		repeat (20000) @(posedge clk);
		wait (dut.st == 0); repeat (10) @(posedge clk);
		expect0("guardado tras la pausa");
		// a write, then the OSD opens at once: saved without the wait
		poke(5, 8'hA5);
		repeat (50) @(posedge clk); osd <= 1;
		repeat (3000) @(posedge clk);
		wait (dut.st == 0); repeat (10) @(posedge clk);
		expect0("guardado al abrir el OSD");
		osd <= 0;
		// writes in the middle of a save: the sector saved again
		poke(1000, 8'h11); poke(1000 + 512*40, 8'h22);
		wait (dut.st != 0); repeat (300) @(posedge clk); poke(1001 + 512*40, 8'h33);
		repeat (30000) @(posedge clk);
		wait (dut.st == 0); repeat (10) @(posedge clk);
		expect0("escrituras durante un guardado");
		// a read-only image: loads, never written
		img_readonly <= 1; @(posedge clk); img_mounted <= 1; @(posedge clk); img_mounted <= 0;
		repeat (5) @(posedge clk); while (hold) @(posedge clk);
		poke(7, 8'h77);
		repeat (20000) @(posedge clk);
		if (img[7] === 8'h77) begin $display("MAL: escribió una imagen de solo lectura"); errs++; end
		else $display("bien solo lectura");
		$display("fin: %0d errores", errs);
		if (errs == 0) $display("dc_flash_sd: todo bien");
		$finish;
	end
	initial begin #400ms; $display("MAL: se pasó del tiempo"); $finish; end
endmodule
