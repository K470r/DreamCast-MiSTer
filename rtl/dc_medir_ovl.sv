// dc_medir_ovl.sv (the speed-measuring build only, DC_MEDIR; docs/medir.md): dc_medir.sv's five numbers as one line of
// text near the bottom of the picture, white on black, while the OSD's "Medir velocidad" is on:
//   IMG nnn  DIB nnn  MEM nnn  TA nnn  IPC nnn
// Each field's lines 224 to 231 (in 480i every other picture line, so the text is 16 lines high), 44 cells of 12 pixels
// from pixel 56: a 5 x 7 letter (made for this core) drawn twice as wide, one column and one row of space. Leading zeros
// are left blank. The letter is in one M10K. Two clocks late against the picture (a pixel lasts six), which a bar of text
// does not mind.
`default_nettype none
module dc_medir_ovl (
	input  logic        clk,
	input  logic        on,
	input  logic        ce_pix,
	input  logic        hblank,
	input  logic        vblank,
	input  logic [11:0] img,
	input  logic [11:0] dib,
	input  logic [11:0] mem,
	input  logic [11:0] ta,
	input  logic [11:0] ipc,
	input  logic [23:0] rgb_in,
	output logic [23:0] rgb_out
);
	localparam int X0 = 56, Y0 = 224;
	// the letter, in a block RAM (one M10K, read a clock late): address {character, row}, 5 bits, the left one first.
	// Characters: 0-9 the digits, 10 I, 11 M, 12 G, 13 D, 14 B, 15 E, 16 T, 17 A, 18 P, 19 C, anything else blank
	(* romstyle = "M10K" *) logic [4:0] font [0:255];
	initial
	begin
		for (int k = 0; k < 256; k++) font[k] = 5'd0;
		font[8'h00] = 5'b01110; font[8'h01] = 5'b10001; font[8'h02] = 5'b10011; font[8'h03] = 5'b10101; font[8'h04] = 5'b11001; font[8'h05] = 5'b10001; font[8'h06] = 5'b01110;
		font[8'h08] = 5'b00100; font[8'h09] = 5'b01100; font[8'h0A] = 5'b00100; font[8'h0B] = 5'b00100; font[8'h0C] = 5'b00100; font[8'h0D] = 5'b00100; font[8'h0E] = 5'b01110;
		font[8'h10] = 5'b01110; font[8'h11] = 5'b10001; font[8'h12] = 5'b00001; font[8'h13] = 5'b00010; font[8'h14] = 5'b00100; font[8'h15] = 5'b01000; font[8'h16] = 5'b11111;
		font[8'h18] = 5'b11111; font[8'h19] = 5'b00010; font[8'h1A] = 5'b00100; font[8'h1B] = 5'b00010; font[8'h1C] = 5'b00001; font[8'h1D] = 5'b10001; font[8'h1E] = 5'b01110;
		font[8'h20] = 5'b00010; font[8'h21] = 5'b00110; font[8'h22] = 5'b01010; font[8'h23] = 5'b10010; font[8'h24] = 5'b11111; font[8'h25] = 5'b00010; font[8'h26] = 5'b00010;
		font[8'h28] = 5'b11111; font[8'h29] = 5'b10000; font[8'h2A] = 5'b11110; font[8'h2B] = 5'b00001; font[8'h2C] = 5'b00001; font[8'h2D] = 5'b10001; font[8'h2E] = 5'b01110;
		font[8'h30] = 5'b00110; font[8'h31] = 5'b01000; font[8'h32] = 5'b10000; font[8'h33] = 5'b11110; font[8'h34] = 5'b10001; font[8'h35] = 5'b10001; font[8'h36] = 5'b01110;
		font[8'h38] = 5'b11111; font[8'h39] = 5'b00001; font[8'h3A] = 5'b00010; font[8'h3B] = 5'b00100; font[8'h3C] = 5'b01000; font[8'h3D] = 5'b01000; font[8'h3E] = 5'b01000;
		font[8'h40] = 5'b01110; font[8'h41] = 5'b10001; font[8'h42] = 5'b10001; font[8'h43] = 5'b01110; font[8'h44] = 5'b10001; font[8'h45] = 5'b10001; font[8'h46] = 5'b01110;
		font[8'h48] = 5'b01110; font[8'h49] = 5'b10001; font[8'h4A] = 5'b10001; font[8'h4B] = 5'b01111; font[8'h4C] = 5'b00001; font[8'h4D] = 5'b00010; font[8'h4E] = 5'b01100;
		font[8'h50] = 5'b01110; font[8'h51] = 5'b00100; font[8'h52] = 5'b00100; font[8'h53] = 5'b00100; font[8'h54] = 5'b00100; font[8'h55] = 5'b00100; font[8'h56] = 5'b01110;  // I
		font[8'h58] = 5'b10001; font[8'h59] = 5'b11011; font[8'h5A] = 5'b10101; font[8'h5B] = 5'b10101; font[8'h5C] = 5'b10001; font[8'h5D] = 5'b10001; font[8'h5E] = 5'b10001;  // M
		font[8'h60] = 5'b01110; font[8'h61] = 5'b10001; font[8'h62] = 5'b10000; font[8'h63] = 5'b10111; font[8'h64] = 5'b10001; font[8'h65] = 5'b10001; font[8'h66] = 5'b01111;  // G
		font[8'h68] = 5'b11110; font[8'h69] = 5'b10001; font[8'h6A] = 5'b10001; font[8'h6B] = 5'b10001; font[8'h6C] = 5'b10001; font[8'h6D] = 5'b10001; font[8'h6E] = 5'b11110;  // D
		font[8'h70] = 5'b11110; font[8'h71] = 5'b10001; font[8'h72] = 5'b10001; font[8'h73] = 5'b11110; font[8'h74] = 5'b10001; font[8'h75] = 5'b10001; font[8'h76] = 5'b11110;  // B
		font[8'h78] = 5'b11111; font[8'h79] = 5'b10000; font[8'h7A] = 5'b10000; font[8'h7B] = 5'b11110; font[8'h7C] = 5'b10000; font[8'h7D] = 5'b10000; font[8'h7E] = 5'b11111;  // E
		font[8'h80] = 5'b11111; font[8'h81] = 5'b00100; font[8'h82] = 5'b00100; font[8'h83] = 5'b00100; font[8'h84] = 5'b00100; font[8'h85] = 5'b00100; font[8'h86] = 5'b00100;  // T
		font[8'h88] = 5'b01110; font[8'h89] = 5'b10001; font[8'h8A] = 5'b10001; font[8'h8B] = 5'b11111; font[8'h8C] = 5'b10001; font[8'h8D] = 5'b10001; font[8'h8E] = 5'b10001;  // A
		font[8'h90] = 5'b11110; font[8'h91] = 5'b10001; font[8'h92] = 5'b10001; font[8'h93] = 5'b11110; font[8'h94] = 5'b10000; font[8'h95] = 5'b10000; font[8'h96] = 5'b10000;  // P
		font[8'h98] = 5'b01110; font[8'h99] = 5'b10001; font[8'h9A] = 5'b10000; font[8'h9B] = 5'b10000; font[8'h9C] = 5'b10000; font[8'h9D] = 5'b10001; font[8'h9E] = 5'b01110;  // C
	end
	// what cell k holds: a fixed character (0-19), digit d of number n (32 + 3 n + d, hundreds first; numbers in the
	// order IMG, DIB, MEM, TA, IPC), or a space (63)
	function automatic logic [5:0] cell_of(input logic [5:0] k);
		logic [5:0] r;
		case (k)
			6'd1: r = 6'd10;  6'd2: r = 6'd11;  6'd3: r = 6'd12;                        // IMG
			6'd5: r = 6'd32;  6'd6: r = 6'd33;  6'd7: r = 6'd34;
			6'd10: r = 6'd13; 6'd11: r = 6'd10; 6'd12: r = 6'd14;                       // DIB
			6'd14: r = 6'd35; 6'd15: r = 6'd36; 6'd16: r = 6'd37;
			6'd19: r = 6'd11; 6'd20: r = 6'd15; 6'd21: r = 6'd11;                       // MEM
			6'd23: r = 6'd38; 6'd24: r = 6'd39; 6'd25: r = 6'd40;
			6'd28: r = 6'd16; 6'd29: r = 6'd17;                                         // TA
			6'd31: r = 6'd41; 6'd32: r = 6'd42; 6'd33: r = 6'd43;
			6'd36: r = 6'd10; 6'd37: r = 6'd18; 6'd38: r = 6'd19;                       // IPC
			6'd40: r = 6'd44; 6'd41: r = 6'd45; 6'd42: r = 6'd46;
			default: r = 6'd63;
		endcase
		cell_of = r;
	endfunction

	logic [9:0] x;
	logic [8:0] y;
	logic       hb_q, bar0, bar1, live;
	logic [5:0] cx;                         // the cell
	logic [3:0] sx;                         // the pixel within it (0..11)
	logic [2:0] sx1;                        // its column, a clock late
	logic [4:0] f_q;
	wire  [8:0] ry = y - 9'(Y0);
	wire  [5:0] ck = cell_of(cx);
	wire  [5:0] dc = ck - 6'd32;          // (a digit cell) 3 n + d
	wire  [2:0] nsel = (dc >= 6'd12) ? 3'd4 : (dc >= 6'd9) ? 3'd3 : (dc >= 6'd6) ? 3'd2 : (dc >= 6'd3) ? 3'd1 : 3'd0;
	wire [11:0] nv = (nsel == 3'd0) ? img : (nsel == 3'd1) ? dib : (nsel == 3'd2) ? mem : (nsel == 3'd3) ? ta : ipc;
	wire  [1:0] dpos = 2'(dc - 6'(3 * nsel));   // 0 hundreds, 1 tens, 2 units
	wire  [3:0] dn = (dpos == 2'd0) ? nv[11:8] : (dpos == 2'd1) ? nv[7:4] : nv[3:0];
	wire        dblank = (dpos == 2'd0 && nv[11:8] == 4'd0) || (dpos == 2'd1 && nv[11:4] == 8'd0);
	wire  [4:0] code = (ck < 6'd20) ? ck[4:0] : (ck == 6'd63 || dblank) ? 5'd31 : {1'b0, dn};
	always_ff @(posedge clk)
	begin
		hb_q <= hblank;
		if (hblank) begin x <= '0; cx <= '0; sx <= '0; end
		else if (ce_pix)
		begin
			x <= x + 10'd1;
			if (x >= 10'(X0)) begin sx <= (sx == 4'd11) ? 4'd0 : sx + 4'd1; if (sx == 4'd11) cx <= cx + 6'd1; end
		end
		if (vblank) y <= '0;
		else if (hblank && !hb_q) y <= y + 9'd1;
		// a clock to read the letter, a clock to pick its dot
		bar0 <= on && !hblank && !vblank && ry < 9'd8 && x >= 10'(X0) && cx < 6'd44;
		live <= ry < 9'd7 && sx < 4'd10;
		sx1 <= sx[3:1];
		f_q <= font[{code, ry[2:0]}];
		bar1 <= bar0;
	end
	wire dot = live && f_q[3'd4 - sx1];
	assign rgb_out = bar1 ? (dot ? 24'hFFFFFF : 24'h000000) : rgb_in;
endmodule
`default_nettype wire
