// dc_medir.sv (the speed-measuring build only, DC_MEDIR; docs/medir.md): what holds a game back, counted on the board.
// Five numbers, each in three BCD digits, brought up to date at the end of each window:
//   img: pictures started (STARTRENDERs taken) in 60 fields, a second in NTSC
//   dib: % of the system clock's window the renderer is drawing (holly_pvr's snap_hold)
//   mem: % of the CPU clock's window a request of the CPU's bus to main RAM waits (not taken, or a read's first beat
//        not back), as aw_sys.sv's AW_DBGWAIT counts it
//   ta:  the same for the TA's area (10000000 to 13FFFFFF)
//   ipc: instructions retired a hundred CPU clocks
// No division: a window is 100 x 2^19 clocks of its clock, so a count shifted 19 bits is the percentage; each count is
// kept as 19 low bits and three BCD digits that step when those overflow. The CPU side's three are latched in its
// clock and cross to the system clock by a toggle (the clocks are asynchronous groups, Dreamcast.sdc): the latched
// digits stay still for a whole window, long after the toggle has crossed.
`default_nettype none
module dc_medir (
	input  logic        clk_cpu,
	input  logic        rst_cpu_n,
	input  logic        ret,            // an instruction retired
	input  logic        req_valid,      // the CPU's bus (aw_sys.sv CC)
	input  logic        req_ready,
	input  logic        req_write,
	input  logic [2:0]  req_area,       // req_addr[28:26]: 3 main RAM, 4 the TA's
	input  logic        rsp_valid,
	input  logic        clk,
	input  logic        rst,
	input  logic        drawing,
	input  logic        pic,            // a STARTRENDER taken (a pulse)
	input  logic        vblank,
	output logic [11:0] img,
	output logic [11:0] dib,
	output logic [11:0] mem,
	output logic [11:0] ta,
	output logic [11:0] ipc,
	// simulation probes (sim/dc/dcsim.cpp checks the counts against its own)
	output logic [2:0]  c_ev,           // this clock's events: {ta, mem, ret}
	output logic        c_last,         // this clock ends the CPU side's window
	output logic [35:0] c_l,            // the CPU side's latched digits {ipc, ta, mem}
	output logic        s_last,
	output logic        i_last
);
	function automatic logic [11:0] inc(input logic [11:0] b);   // one more in three BCD digits, held at 999
		logic [11:0] r;
		r = b;
		if (b != 12'h999)
		begin
			if (b[3:0] != 4'd9) r[3:0] = b[3:0] + 4'd1;
			else
			begin
				r[3:0] = 4'd0;
				if (b[7:4] != 4'd9) r[7:4] = b[7:4] + 4'd1;
				else begin r[7:4] = 4'd0; r[11:8] = b[11:8] + 4'd1; end
			end
		end
		inc = r;
	endfunction

	// ---- the CPU's clock
	logic [18:0] cw;
	logic [6:0]  cwn;
	logic        rd_w;                  // a read taken, its first beat not back
	logic        rd_mem, rd_ta;         // its area
	logic [2:0]  ev;
	logic [18:0] cp [0:2];
	logic [11:0] cb [0:2], cl [0:2];
	logic        c_tog;
	wire         q_mem = req_area == 3'd3, q_ta = req_area == 3'd4;
	always_comb
	begin
		ev[0] = ret;
		ev[1] = (req_valid && !req_ready) ? q_mem : (rd_w && !rsp_valid && rd_mem);
		ev[2] = (req_valid && !req_ready) ? q_ta : (rd_w && !rsp_valid && rd_ta);
	end
	wire         clast = (&cw) && cwn == 7'd99;
	always_ff @(posedge clk_cpu)
	begin
		cw <= cw + 19'd1;
		if (&cw) cwn <= (cwn == 7'd99) ? 7'd0 : cwn + 7'd1;
		if (req_valid && req_ready && !req_write) begin rd_w <= 1'b1; rd_mem <= q_mem; rd_ta <= q_ta; end
		else if (rsp_valid) rd_w <= 1'b0;
		for (int k = 0; k < 3; k++)
		begin
			if (clast) begin cl[k] <= cb[k]; cb[k] <= '0; cp[k] <= '0; end
			else if (ev[k])
			begin
				cp[k] <= cp[k] + 19'd1;
				if (&cp[k]) cb[k] <= inc(cb[k]);
			end
		end
		if (clast) c_tog <= !c_tog;
		if (!rst_cpu_n)
		begin
			cw <= '0; cwn <= '0; rd_w <= 1'b0; c_tog <= 1'b0;
			for (int k = 0; k < 3; k++) begin cp[k] <= '0; cb[k] <= '0; cl[k] <= '0; end
		end
	end
	assign c_ev = ev;
	assign c_last = clast;
	assign c_l = {cl[0], cl[2], cl[1]};

	// ---- the system's clock
	logic [2:0]  ts;
	logic [18:0] sw, sp;
	logic [6:0]  swn;
	logic [11:0] sb, ib;
	logic [5:0]  fc;
	logic        vb_q;
	wire         slast = (&sw) && swn == 7'd99;
	wire         ilast = vblank && !vb_q && fc == 6'd59;
	always_ff @(posedge clk)
	begin
		ts <= {ts[1:0], c_tog};
		if (ts[2] != ts[1]) begin mem <= cl[1]; ta <= cl[2]; ipc <= cl[0]; end
		sw <= sw + 19'd1;
		if (&sw) swn <= (swn == 7'd99) ? 7'd0 : swn + 7'd1;
		if (slast) begin dib <= sb; sb <= '0; sp <= '0; end
		else if (drawing)
		begin
			sp <= sp + 19'd1;
			if (&sp) sb <= inc(sb);
		end
		vb_q <= vblank;
		if (vblank && !vb_q) fc <= (fc == 6'd59) ? 6'd0 : fc + 6'd1;
		if (ilast) begin img <= ib; ib <= '0; end
		else if (pic) ib <= inc(ib);
		if (rst)
		begin
			sw <= '0; swn <= '0; sp <= '0; sb <= '0; ib <= '0; fc <= '0;
			img <= '0; dib <= '0; mem <= '0; ta <= '0; ipc <= '0;
		end
	end
	assign s_last = slast;
	assign i_last = ilast;
endmodule
`default_nettype wire
