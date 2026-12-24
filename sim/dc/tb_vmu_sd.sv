// tb_vmu_sd.sv: dc_vmu_sd.sv (el VMU del mando A en la SD, boot2.vhd) con un puerto de memoria que se presta a ratos,
// ocupado y con respuestas tardías al azar, y el lado de hps_io de la imagen 2 como lo hace Main_MiSTer (como
// tb_flash_sd.sv). Comprueba: el montaje pone la imagen en la memoria del VMU y lo da por puesto al final; las escrituras
// de bloques (las marcas de holly_maple) llegan a la imagen tras una pausa y al abrir el OSD; una escritura durante un
// guardado también; una imagen de solo lectura se carga y no se escribe; sin imagen (tamaño 0) no hay VMU.
`timescale 1ns/1ps
module tb_vmu_sd;
	logic clk = 0; always #5 clk = ~clk;
	logic [7:0]  img [0:131071];        // el archivo en la SD
	logic [63:0] mem [0:16383];         // la memoria del VMU en la DDR3
	int errs = 0;

	logic        img_mounted = 0, img_readonly = 0, osd = 0;
	logic [63:0] img_size = 64'd131072;
	logic [31:0] sd_lba;
	logic        sd_rd, sd_wr, sd_ack = 0, sd_buff_wr = 0;
	logic [13:0] sd_buff_addr = 0;
	logic [7:0]  sd_buff_dout = 0, sd_buff_din;
	logic        m_req, own = 0, m_rd, m_we, m_busy = 0, m_rvalid = 0;
	logic [13:0] m_word;
	logic [63:0] m_wdata, m_rdata;
	logic        mark = 0, present;
	logic [7:0]  mark_sec = 0;

	dc_vmu_sd #(.IDLE_W(12)) dut (.*);

	// el puerto: se presta un reloj después de pedirlo y no siempre (Maple ocupado), ocupado al azar, la lectura 3-10
	// relojes después
	int rq = 0, rlat = 0;
	logic [13:0] rwa;
	always @(posedge clk) begin
		own <= m_req && (own || ($urandom % 3) == 0);
		m_busy <= ($urandom % 4) == 0;
		m_rvalid <= 0;
		if (m_we && !m_busy) mem[m_word] <= m_wdata;
		if (m_rd && !m_busy) begin rq <= 1; rlat <= 3 + $urandom % 8; rwa <= m_word; end
		if (rq) begin if (rlat == 0) begin rq <= 0; m_rvalid <= 1; m_rdata <= mem[rwa]; end else rlat <= rlat - 1; end
	end

	// Main_MiSTer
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

	task automatic blkw(int a, logic [7:0] v);  // holly_maple escribe un byte del VMU (y marca su sector)
		mem[a >> 3][8*(a & 7) +: 8] = v;
		@(posedge clk); mark <= 1; mark_sec <= 8'(a >> 9); @(posedge clk); mark <= 0;
	endtask
	function automatic int diff();
		int n = 0;
		for (int a = 0; a < 131072; a++) if (img[a] !== mem[a >> 3][8*(a & 7) +: 8]) n++;
		return n;
	endfunction
	task automatic expect0(string what);
		automatic int n = diff();
		if (n) begin $display("MAL %s: %0d bytes distintos", what, n); errs++; end else $display("bien %s", what);
	endtask
	task automatic mount();
		@(posedge clk); img_mounted <= 1; @(posedge clk); img_mounted <= 0;
		repeat (5) @(posedge clk);
		wait (dut.st == 0); repeat (5) @(posedge clk);
	endtask

	initial begin
		for (int a = 0; a < 131072; a++) img[a] = 8'(a * 7 + (a >> 9));
		for (int w = 0; w < 16384; w++) mem[w] = 64'h5A5A_5A5A_5A5A_5A5A;
		repeat (5) @(posedge clk);
		if (present) begin $display("MAL: VMU sin imagen"); errs++; end
		mount();
		expect0("montaje: la imagen en la memoria del VMU");
		if (!present) begin $display("MAL: el VMU no quedó puesto"); errs++; end else $display("bien VMU puesto");
		blkw(255 * 512 + 'h40, 8'hFF); blkw(3 * 512 + 100, 8'h12); blkw(3 * 512 + 101, 8'h34);
		repeat (10000) @(posedge clk);
		wait (dut.st == 0); repeat (10) @(posedge clk);
		expect0("guardado tras la pausa");
		blkw(5, 8'hA5);
		repeat (50) @(posedge clk); osd <= 1;
		repeat (3000) @(posedge clk);
		wait (dut.st == 0); repeat (10) @(posedge clk);
		expect0("guardado al abrir el OSD");
		osd <= 0;
		blkw(1000, 8'h11); blkw(1000 + 512*40, 8'h22);
		wait (dut.st != 0); repeat (300) @(posedge clk); blkw(1001 + 512*40, 8'h33);
		repeat (20000) @(posedge clk);
		wait (dut.st == 0); repeat (10) @(posedge clk);
		expect0("escrituras durante un guardado");
		img_readonly <= 1; mount();
		blkw(7, 8'h77);
		repeat (10000) @(posedge clk);
		if (img[7] === 8'h77) begin $display("MAL: escribió una imagen de solo lectura"); errs++; end
		else $display("bien solo lectura");
		img_size <= 64'd0; mount();
		if (present) begin $display("MAL: VMU con imagen vacía"); errs++; end else $display("bien sin imagen no hay VMU");
		$display("fin: %0d errores", errs);
		if (errs == 0) $display("dc_vmu_sd: todo bien");
		$finish;
	end
	initial begin #400ms; $display("MAL: se pasó del tiempo"); $finish; end
endmodule
