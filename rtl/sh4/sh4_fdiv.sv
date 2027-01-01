// sh4_fdiv.sv: the SH-4's divider unit: FDIV, FSQRT and FSRRA, single precision, from a table and multipliers (DSP
// blocks) instead of two bits a clock (sh4_fpu.sv with DIVU, which it replaces in int_pipe.sv; 2027-01-01). The same
// interface and, for every operand, the same result as that unit, bit for bit, in both rounding modes
// (sim/sh4/run_fdiv.sh); denormal operands count as zero, a result too small for a normal number becomes zero of its
// sign, a NaN result is 0x7fbfffff.
//
// Clocks from go to done: FDIV 6 (it was 17), FSQRT 5 (18), FSRRA 11 (34): sqrt, rounded, then 1 / it, rounded, as Flycast
// does it. From start one more. Operations (op): 3 FDIV b / a, 4 FSQRT sqrt(b), 10 FSRRA 1 / sqrt(b).
//
//   S_IDLE/S_START  the operands unpacked; the table's address, dx, both mantissas and the exponent registered
//   S_T1            the table's word; the slope s = c1 + c2 * dx
//   S_T2            y = c0 + s * dx: 1 / a's mantissa (27 bits), or the root itself (25 bits: FSQRT skips S_MUL)
//   S_MUL           h = the first 25 bits of b's mantissa * y
//   S_CHK           the product that says on which side of the exact result h is: h * a's mantissa, or h * h
//   S_ROUND         the result
//
// Why it is exact. Let u be h's last bit (half a unit of the result's last place) and z the exact quotient or root,
// scaled to [1, 2). tools/sh4_fdiv/mktab.py builds the table with this same arithmetic and checks, for every one of the
// 2^23 divisors and 2^24 radicands, that y is so close that |h - z| < u: for the division z < z' < z * (1 + 2^-25) with
// z' = mb * y, so h = trunc(z') is above z - u and below z + u whatever b is. Then:
//   - h * ma - mb * 2^k (or h^2 - N) fits in 25 (27) signed bits, so the product's low bits alone give its sign: the
//     other term has zeros there but in its top one or two;
//   - to nearest, h even is the result doubled (z is within half a unit of h / 2), and h odd is the midpoint between two
//     results: the sign says which. A quotient or root is never exactly a midpoint;
//   - toward zero, h / 2 rounded down, one less if h is even and above z.
//   a's mantissa 1.0 alone needs its own rule, because 1 / 1.0 does not fit under 1.0 in y: dx gets a bit below its last
//   ("one"), y comes out 1 to 4 units of 2^-27 short, h is always the exact quotient (even) less one, and is rounded up.
// Neither a quotient nor a root rounds up to the next power of two, so the exponent is known before the rounding.
`default_nettype none
module sh4_fdiv (
	input  logic        clk,
	input  logic        rst,
	input  logic        start,
	input  logic        go,             // start at once, from the operands latched in the clock before
	input  logic        cancel,
	input  logic [3:0]  op,
	input  logic [31:0] a, b,           // FRm, FRn
	input  logic        rz,             // round toward zero (FPSCR.RM = 1), with the operands
	output logic        busy,
	output logic        done /*verilator public_flat_rd*/,
	output logic [31:0] res /*verilator public_flat_rw*/
);
	localparam logic [3:0] FDIV = 4'd3, FSQRT = 4'd4, FSRRA = 4'd10;

	typedef enum logic [2:0] { S_IDLE, S_START, S_T1, S_T2, S_MUL, S_CHK, S_ROUND } st_t;
	st_t         st;
	assign busy = st != S_IDLE;

	// ---------------------------------------------------------------- operands
	// latched in every clock; FSRRA's second half (ph) takes 1.0 and the root, which is in res
	logic [31:0] a_l, b_l;
	logic [3:0]  op_l;
	logic        rz_l, ph;
	wire  [31:0] ax = ph ? res : a_l;
	wire  [31:0] bx = ph ? 32'h3f80_0000 : b_l;
	wire         sq = (op_l == FSQRT || op_l == FSRRA) && !ph;
	wire         a_z = ax[30:23] == 8'd0,  b_z = bx[30:23] == 8'd0;        // zero and denormals
	wire         a_x = ax[30:23] == 8'hff, b_x = bx[30:23] == 8'hff;
	wire         a_0 = ax[22:0] == 23'd0,  b_0 = bx[22:0] == 23'd0;
	wire         a_n = a_x && !a_0, a_i = a_x && a_0, b_n = b_x && !b_0, b_i = b_x && b_0;

	// ---------------------------------------------------------------- the operation's registers
	logic        o_sq, o_rra, o_rz;     // a root (or FSRRA's first half); FSRRA's first half; toward zero
	logic        o_odd;                 // the root's radicand is twice b's mantissa
	logic        rs;                    // sign
	logic signed [9:0] re;              // exponent (one less if the quotient is below 1)
	logic        sp;                    // a special result: zero, infinity or NaN
	logic        sp_n, sp_i;
	logic [23:0] ma;
	logic [23:0] mb;
	logic        one;
	logic [15:0] dx;

	// ---------------------------------------------------------------- the table (3 M10K): address and word held from
	// the operation's first clock through S_T2
	wire         ld = st == S_IDLE || st == S_START;
	wire  [8:0]  ti = sq ? {1'b1, !bx[23], bx[22:16]} : {1'b0, ax[22:15]};
	logic [59:0] tw;
	sh4_fdiv_tab u_tab (.clk(clk), .ce(ld), .a(ti), .q(tw));
	wire signed [12:0] c2 = {o_sq, tw[59:48]};          // LSB 2^-12
	wire signed [20:0] c1 = {!o_sq, tw[47:28]};                             // LSB 2^-20
	wire  [27:0] c0 = tw[27:0];                                             // LSB 2^-28, modulo 1

	logic signed [26:0] s;              // LSB 2^-26
	logic [27:0] y;                     // LSB 2^-28, modulo 1 (the root's leading one is not in it)
	logic [24:0] h;
	logic        lt;                    // the quotient is below 1
	wire  [24:0] hr = {1'b1, y[27:4]};
	wire  [24:0] hs = o_sq ? hr : h;

	// ---------------------------------------------------------------- the multipliers
	wire signed [35:0] sw = $signed({c1, 15'd0}) + c2 * $signed({1'b0, dx});                 // LSB 2^-35
	wire signed [45:0] pb = s * $signed({1'b0, dx, 1'b0, one});                              // LSB 2^-51
	wire  [50:0] pc = mb * y[27:1];                                                          // LSB 2^-50
	wire  [48:0] pd_w = h * ma;
	wire  [49:0] pr_w = hr * hr;
	logic [24:0] pd;                    // h * ma, its low bits
	logic [26:0] pr;                    // the root squared, its low bits

	// ---------------------------------------------------------------- the rounding
	wire         n24 = !lt && mb[0];                                        // the dividend's bit 24 (those below are 0)
	wire         n25 = !o_odd && mb[0], n26 = o_odd ? mb[0] : mb[1];        // the radicand's bits 25, 26
	// h is below the exact result: the sign of the difference (its bit 24, or 26 with the borrow of bit 25)
	wire         lo = o_sq ? pr[26] ^ n26 ^ (!pr[25] && n25) : pd[24] ^ n24;
	wire         eq = o_sq ? pr == {n26, n25, 25'd0} : pd == {n24, 24'd0};  // it is the exact result
	wire         inc = hs[0] && lo && (!o_rz || one);
	wire         dec = o_rz && !hs[0] && !lo && !eq;
	wire  [22:0] mr = hs[23:1] + {23{dec}} + {22'd0, inc};
	wire         ov = !re[9] && re[8:0] >= 9'd255, un = re[9] || re[8:0] == 9'd0;
	logic [31:0] r;
	always_comb begin
		if (sp)      r = sp_n ? 32'h7fbf_ffff : {rs, {8{sp_i}}, 23'd0};
		else if (un) r = {rs, 31'd0};
		else if (ov) r = {rs, o_rz ? 31'h7f7f_ffff : 31'h7f80_0000};
		else         r = {rs, re[7:0], mr};
	end

	// ---------------------------------------------------------------- the sequence
	always_ff @(posedge clk) begin
		done <= 1'b0;
		a_l <= a; b_l <= b; op_l <= op; rz_l <= rz;
		s <= sw[35:9];
		pd <= pd_w[24:0];
		pr <= pr_w[26:0];
		if (ld) begin                       // in every idle clock: it takes effect when the state moves on
			o_sq <= sq; o_odd <= !bx[23];
			if (!ph) begin o_rra <= op_l == FSRRA; o_rz <= rz_l; end
			ma <= {1'b1, ax[22:0]}; mb <= {1'b1, bx[22:0]};
			dx <= sq ? bx[15:0] : ax[15:0];
			one <= !sq && a_0;
			if (sq) begin
				rs <= bx[31];
				sp <= b_z || b_x || bx[31];
				sp_n <= b_n || (bx[31] && !b_z);
				sp_i <= b_i;
				re <= 10'((9'(bx[30:23]) + 9'd127) >> 1);
			end
			else begin
				rs <= ax[31] ^ bx[31];
				sp <= a_z || a_x || b_z || b_x;
				sp_n <= a_n || b_n || (a_z && b_z) || (a_i && b_i);
				sp_i <= b_i || a_z;
				re <= 10'(bx[30:23]) - 10'(ax[30:23]) + 10'd127;
			end
			lt <= 1'b0;
		end
		case (st)
			S_IDLE: if (go) st <= S_T1; else if (start) st <= S_START;
			S_START: st <= S_T1;
			S_T1: st <= S_T2;
			S_T2: begin
				y <= c0 + {{5{pb[45]}}, pb[45:23]};
				st <= o_sq ? S_CHK : S_MUL;
			end
			S_MUL: begin
				h <= (pc[50] || one) ? pc[50:26] : pc[49:25];
				lt <= !(pc[50] || one);
				if (!(pc[50] || one)) re <= re - 10'sd1;
				st <= S_CHK;
			end
			S_CHK: st <= S_ROUND;
			S_ROUND: begin
				res <= r;
				if (o_rra && !ph) begin ph <= 1'b1; st <= S_START; end
				else begin ph <= 1'b0; done <= 1'b1; st <= S_IDLE; end
			end
			default: st <= S_IDLE;
		endcase
		if (rst || cancel) begin st <= S_IDLE; done <= 1'b0; ph <= 1'b0; end
	end

`ifdef VERILATOR
	// go's promise, as sh4_fpu.sv checks it: what is presented now is what was latched
	always_ff @(posedge clk)
		if (!rst && !cancel && st == S_IDLE && go && ((op == FDIV && a_l != a) || b_l != b || op_l != op))
			$fatal(1, "sh4_fdiv: go with operands that changed (op %0d: a %08x/%08x b %08x/%08x)", op, a_l, a, b_l, b);
`endif
endmodule
`default_nettype wire
