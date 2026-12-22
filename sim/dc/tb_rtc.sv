// tb_rtc.sv: prueba de dc_rtc.sv: la hora de MiSTer (BCD, formato MSM6242B) a segundos desde 1950, y que solo toma la
// primera. sim/dc/run_rtc.sh la corre.
`timescale 1ns/1ps
module tb_rtc;
	logic clk = 0; always #5 clk = !clk;
	logic [64:0] rtc = '0;
	logic ld; logic [31:0] secs;
	int errors = 0;
	dc_rtc dut (.clk, .rtc, .ld, .secs);
	task automatic send(input logic [7:0] yy, mo, dd, hh, mi, ss);
		rtc[63:0] = {8'h40, 8'h00, yy, mo, dd, hh, mi, ss};
		rtc[64] = !rtc[64];
	endtask
	task automatic expect_ld(input string what, input logic [31:0] want);
		int n = 0;
		while (!ld && n < 20) begin @(posedge clk); n++; end
		if (!ld) begin $display("FALLA %s: no cargó", what); errors++; end
		else if (secs !== want) begin $display("FALLA %s: %08x, se esperaba %08x", what, secs, want); errors++; end
		else $display("ok    %s = %08x", what, secs);
	endtask
	initial begin
		repeat (3) @(posedge clk);
		send(8'h24, 8'h03, 8'h01, 8'h13, 8'h05, 8'h07);   // 2024-03-01 13:05:07 (año bisiesto, después de febrero)
		expect_ld("2024-03-01 13:05:07", 32'h8B80_7003);
		@(posedge clk);
		send(8'h26, 8'h01, 8'h01, 8'h00, 8'h00, 8'h00);   // otra hora: no se toma
		repeat (20) @(posedge clk);
		if (ld) begin $display("FALLA: tomó una segunda hora"); errors++; end else $display("ok    la segunda hora no se toma");
		if (errors == 0) $display("dc_rtc: todo bien"); else $display("dc_rtc: %0d fallas", errors);
		$finish;
	end
endmodule
