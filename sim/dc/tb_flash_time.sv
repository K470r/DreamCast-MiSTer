// tb_flash_time.sv: dc_flash_time.sv on a real flash. +flash= the dump, +want= the same with the time put in by
// tools/dc_flash_time.py (+secs= the time). Three runs: the time after the flash, the time before it, no time (the
// wait ends by itself); and a fourth: the option off as the flash loads, turned on afterwards (nothing written, never
// held). Checks the copy byte for byte and that the machine is held only while the patch waits.
`timescale 1ns/1ps
module tb_flash_time;
	logic clk = 0; always #5 clk = ~clk;
	logic        flash_dl = 0, wr = 0, rtc_ld = 0, pw_ack;
	logic [16:0] addr = 0;
	logic [7:0]  din = 0;
	logic [31:0] rtc_secs = 0;
	logic        pw, ready;
	logic [16:0] pw_addr;
	logic [7:0]  pw_data;
	logic [7:0]  fl [0:131071], want [0:131071], mem [0:131071];
	int errs = 0, nw;
	string ff, wf;
	int secs, mode;
	logic rst_dut = 0;

	assign pw_ack = pw;   // the loader takes each byte at once
	logic en = 1;
	dc_flash_time #(.TMO_W(12)) dut (.*);

	always @(posedge clk) if (pw && pw_ack) begin mem[pw_addr] <= pw_data; nw++; end

	task automatic load();
		flash_dl = 1;
		for (int i = 0; i < 131072; i++) begin
			@(posedge clk); wr <= 1; addr <= i[16:0]; din <= fl[i]; mem[i] = fl[i];
			@(posedge clk); wr <= 0;
		end
		@(posedge clk); flash_dl <= 0;
	endtask
	task automatic check(string what, logic patched);
		int bad = 0;
		for (int i = 0; i < 131072; i++) if (mem[i] !== (patched ? want[i] : fl[i])) bad++;
		if (bad) begin $display("MAL %s: %0d bytes distintos", what, bad); errs++; end
		else $display("bien %s (%0d bytes escritos)", what, nw);
	endtask

	initial begin
		if (!$value$plusargs("flash=%s", ff) || !$value$plusargs("want=%s", wf) || !$value$plusargs("secs=%d", secs)) $fatal(1, "faltan +flash +want +secs");
		$readmemh(ff, fl); $readmemh(wf, want);
		if (!$value$plusargs("mode=%d", mode)) mode = 0;
		nw = 0;
		if (mode == 3) en = 0;
		if (mode == 1) begin rtc_secs = secs; @(posedge clk); rtc_ld <= 1; @(posedge clk); rtc_ld <= 0; end
		load();
		if (mode == 0) begin
			repeat (10) @(posedge clk);
			if (ready) begin $display("MAL: listo sin la hora"); errs++; end
			rtc_secs = secs; @(posedge clk); rtc_ld <= 1; @(posedge clk); rtc_ld <= 0;
		end
		if (mode == 3) begin
			rtc_secs = secs; @(posedge clk); rtc_ld <= 1; @(posedge clk); rtc_ld <= 0;
			repeat (5000) @(posedge clk);   // the wait over
			en = 1;                          // the OSD's option turned on with the machine running
			for (int i = 0; i < 300; i++) begin @(posedge clk); if (!ready) begin $display("MAL: retenida al encender la opción"); errs++; break; end end
		end
		repeat (mode == 2 ? 5000 : 200) @(posedge clk);
		if (!ready) begin $display("MAL: no quedó listo"); errs++; end
		check(mode == 0 ? "hora después de la flash" : mode == 1 ? "hora antes de la flash" : mode == 2 ? "sin hora (espera vencida)" :
		      "opción encendida después de la carga (nada escrito)", mode < 2);
		$display("fin: %0d errores", errs);
		if (errs == 0) $display("dc_flash_time: todo bien");
		$finish;
	end
endmodule
