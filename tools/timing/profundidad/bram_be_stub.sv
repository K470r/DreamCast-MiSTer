module bram_be #(parameter int W = 32, parameter int D = 64, parameter int LANE = 16, parameter int AW = $clog2(D)) (
	input logic clk, input logic we, input logic [AW-1:0] wa, input logic [W/8-1:0] be, input logic [W-1:0] wd,
	input logic [AW-1:0] ra, output logic [W-1:0] rq);
	// timing stub: the read port's registered output (a block RAM's), the write port ignored
	logic [W-1:0] r;
	always_ff @(posedge clk) r <= wd ^ {W{^ra}};
	assign rq = r;
endmodule
