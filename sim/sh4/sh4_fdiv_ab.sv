// sh4_fdiv_ab.sv: simulation only (SH4_FDIV_AB, int_pipe.sv): the SH-4's divider new (sh4_fdiv.sv) and old (sh4_fpu.sv
// with DIVU) side by side on the same operations; the CPU gets the results, and the clocks, of the one `old` names, and
// every result of both is compared. `want` (the bench writes it) takes effect while neither works.
`default_nettype none
module sh4_fdiv_ab (
	input  logic        clk, rst, start, go, cancel,
	input  logic [3:0]  op,
	input  logic [31:0] a, b,
	input  logic        rz,
	output logic        busy, done,
	output logic [31:0] res
);
	logic want /*verilator public_flat_rw*/;
	logic old /*verilator public_flat_rw*/;     // (the bench sets it after a state saved with the old unit alone)
	logic bn, dn, bo, d_o;
	logic [31:0] rn, ro;
	sh4_fdiv u_new (.clk(clk), .rst(rst), .start(start), .go(go), .cancel(cancel), .op(op), .a(a), .b(b), .rz(rz),
	                .busy(bn), .done(dn), .res(rn));
	sh4_fpu #(.DIVU(1'b1)) u_old (.clk(clk), .rst(rst), .start(start), .go(go), .cancel(cancel), .op(op), .a(a), .b(b),
	                .c(32'd0), .i(32'd0), .rz(rz), .byp_a(1'b0), .byp_b(1'b0), .byp_c(1'b0), .fvn(128'd0), .fvm(128'd0),
	                .xmtrx(512'd0), .busy(bo), .done(d_o), .res(ro), .res4(), .t());
	assign busy = old ? bo : bn;
	assign done = old ? d_o : dn;
	assign res  = old ? ro : rn;
	// the new one's results wait for the old one's (only while the old one is the CPU's are they all comparable: the new
	// one takes operations the old one, still busy, misses)
	logic [31:0] q; logic qv;
	initial begin want = 1'b0; old = 1'b0; qv = 1'b0; end
	always_ff @(posedge clk) begin
		if (!bo && !bn && !start && !go && !dn && !d_o) old <= want;
		if (dn) begin q <= rn; qv <= 1'b1; end
		if (d_o && old) begin
			if (qv && q != ro) $fatal(1, "sh4_fdiv_ab: %08x, the old unit %08x", q, ro);
			qv <= 1'b0;
		end
		if (rst || cancel || !old) qv <= 1'b0;
	end
endmodule
`default_nettype wire
