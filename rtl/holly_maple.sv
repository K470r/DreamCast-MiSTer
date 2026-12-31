// holly_maple.sv: Holly's Maple DMA with the Atomiswave's controllers behind it, as Flycast's maple_DoDma (maple_if.cpp)
// and maple_atomiswave_controller (maple_devs.cpp) do it. Started by SB_MDST: from SB_MDSTAR it reads the command list
// in main RAM, a transfer at a time:
//   word 0  bit 31 the last transfer, bits 17:16 the bus (0-3), bits 10:8 the pattern, bits 7:0 the frame's words - 1
//   word 1  where the answer goes (pattern 0 only)
//   then the frame: command (7:0), recipient (15:8), sender (23:16), words (31:24), and its data
// Pattern 0 (start) sends the frame and writes the answer; patterns 2, 3, 4, 7 (light-gun occupy, reset, cancel, NOP) are
// one word and do nothing here. With SB_MMSEL 0 every frame word is byte-swapped both ways.
// A controller on bus b (present[b]) answers a frame for its main unit (recipient bits 4:0 clear; nothing is plugged into
// its expansion slots): device request (1) and all-status (2) with its fixed status, get condition (9) with its buttons
// (pad[b], the AW key bits, 1 = pressed; opposite directions both held read as neither), two axes at 0x80 and the
// bus's four analogue axes (axis[b], axis 2 in bits 7:0 to axis 5 in 31:24; 0x80 each when it has none), reset (3)
// and kill (4) with a bare reply, anything else "unknown command". Elsewhere the answer is 0xFFFFFFFF (no device).
// The answer's header: reply code, the frame's sender and recipient swapped, its words.
// A light gun on bus b (gun[b]; the gun games have theirs on buses 2 and 3, their buttons' controllers on 0 and 1) is
// Flycast's atomiswave_lightgun: its own status (function 0x81000000, "Dreamcast Gun"; all-status gives the same 28
// words), get condition with only BTN0, the trigger (gun_trig), and no axes. Pattern 2 on its bus aims it: occ_set
// with the bus (holly_pvr.sv then latches SPG_TRIGGER_POS at the aimed line), and the list's end is not signalled
// until the next vblank-out (occ_end) or a pattern 4: SB_MDST stays set meanwhile (holly_pvr.sv clears it at the aimed
// line or at vblank-in, without the interrupt), as Flycast's SDCKBOccupied.
// SB_MDST's done (holly_sb md_done, ISTNRM bit 12) when the last transfer is answered. One word at a time over DDR3.
// With DREAMCAST (the Dreamcast core) the controller is the console's standard pad (Flycast's maple_sega_controller):
// its caps FE060F00, pad[b] in the Dreamcast's button bits (1 = pressed: 0 C, 1 B, 2 A, 3 Start, 4 up, 5 down, 6 left,
// 7 right, 8 Z, 9 Y, 10 X, 11 D; the standard pad has no C, Z, D or second D-pad, which read released), trig[b] its
// analogue triggers (L in 15:8, R in 7:0; 0 released) and axis[b] its stick (X in 7:0, Y in 15:8, 0x80 centred;
// 31:16 0x8080).
`default_nettype none
module holly_maple
	import aw_pkg::*;
#(parameter logic [25:0] VMU_BASE = CART_BASE)
(
	input  logic        clk,
	input  logic        rst,
	input  logic        start,          // holly_sb md_start
	input  logic [31:0] mdstar,
	input  logic        mmsel,
	input  logic [3:0]  present,        // a controller on each bus
	input  logic [15:0] pad [0:3],      // AW key bits, 1 = pressed: 0 BTN2, 1 BTN1, 2 BTN0, 3 START, 4 UP, 5 DOWN,
	                                    // 6 LEFT, 7 RIGHT, 9 BTN4, 10 BTN3, 13 SERVICE, 14 TEST
	input  logic [31:0] axis [0:3],     // the controller's analogue axes 2 to 5
	input  logic [15:0] trig [0:3],     // (DREAMCAST) the pad's triggers
	input  logic [3:0]  gun,            // the bus's device is a light gun
	input  logic [3:0]  gun_trig,       // its trigger
	output logic        occ_set,        // a gun is aimed (pattern 2 on its bus)
	output logic [1:0]  occ_bus,
	input  logic        occ_end,        // vblank-out
	output logic        done,
`ifdef DREAMCAST
	input  logic [3:0]  vmu,            // a VMU in the bus's pad, slot 1 (docs/fase3-vmu.md); its 128 KB at VMU_BASE + bus
	input  logic        pause,          // the memory port is lent (dc_vmu_sd.sv): a list waits, started when it ends
	output logic        idle,
	output logic        vmu_mark,       // a block write into a VMU: its bus and sector (dc_vmu_sd.sv saves it)
	output logic [1:0]  vmu_mark_bus,
	output logic [7:0]  vmu_mark_sec,
`endif

	output logic        m_rd,
	output logic        m_we,
	output logic [25:0] m_addr,
	output logic [7:0]  m_burst,
	output logic [63:0] m_wdata,
	output logic [7:0]  m_be,
	input  logic        m_busy,
	input  logic        m_rvalid,
	input  logic [63:0] m_rdata
);
	// the controller's device status (28 words) and the all-status extra (20 words), as Flycast's
	// maple_sega_controller writes them (AW caps 0xFF663F00); generated
	function automatic logic [31:0] status_word(input logic [5:0] i);
		case (i)
			6'd0: return 32'h01000000;
`ifdef DREAMCAST
			6'd1: return 32'hFE060F00;
`else
			6'd1: return 32'hFF663F00;
`endif
			6'd2: return 32'h00000000;
			6'd3: return 32'h00000000;
			6'd4: return 32'h724400FF;
			6'd5: return 32'h636D6165;
			6'd6: return 32'h20747361;
			6'd7: return 32'h746E6F43;
			6'd8: return 32'h6C6C6F72;
			6'd9: return 32'h20207265;
			6'd10: return 32'h20202020;
			6'd11: return 32'h20202020;
			6'd12: return 32'h646F7250;
			6'd13: return 32'h64656375;
			6'd14: return 32'h20794220;
			6'd15: return 32'h5520726F;
			6'd16: return 32'h7265646E;
			6'd17: return 32'h63694C20;
			6'd18: return 32'h65736E65;
			6'd19: return 32'h6F724620;
			6'd20: return 32'h4553206D;
			6'd21: return 32'h45204147;
			6'd22: return 32'h5245544E;
			6'd23: return 32'h53495250;
			6'd24: return 32'h4C2C5345;
			6'd25: return 32'h202E4454;
			6'd26: return 32'h20202020;
			6'd27: return 32'h01F401AE;
			6'd28: return 32'h73726556;
			6'd29: return 32'h206E6F69;
			6'd30: return 32'h31302E31;
			6'd31: return 32'h39312C30;
			6'd32: return 32'h302F3839;
			6'd33: return 32'h38322F39;
			6'd34: return 32'h3531332C;
			6'd35: return 32'h3132362D;
			6'd36: return 32'h42412D31;
			6'd37: return 32'h2C202020;
			6'd38: return 32'h6C616E41;
			6'd39: return 32'h4D20676F;
			6'd40: return 32'h6C75646F;
			6'd41: return 32'h203A2065;
			6'd42: return 32'h20656854;
			6'd43: return 32'h20687434;
			6'd44: return 32'h74696445;
			6'd45: return 32'h2E6E6F69;
			6'd46: return 32'h20382F35;
			6'd47: return 32'h46442B20;
			default: return 32'h0;
		endcase
	endfunction

	// the VMU's status where it differs from the pad's (Flycast's maple_sega_vmu): its functions (storage, LCD, clock)
	// and their data, "Visual Memory", its power; the all-status extra, the VMU BIOS's version text (80 bytes); generated
	function automatic logic [31:0] vmu_word(input logic [5:0] i);
		case (i)
			6'd0: return 32'h0E000000;
			6'd1: return 32'h403F7E7E;
			6'd2: return 32'h00100500;
			6'd3: return 32'h00410F00;
			6'd4: return 32'h695600FF;
			6'd5: return 32'h6C617573;
			6'd6: return 32'h6D654D20;
			6'd7: return 32'h2079726F;
			6'd8, 6'd9, 6'd10, 6'd11: return 32'h20202020;
			6'd27: return 32'h0082007C;
			6'd28: return 32'h73726556;
			6'd29: return 32'h206E6F69;
			6'd30: return 32'h30302E31;
			6'd31: return 32'h39312C35;
			6'd32: return 32'h302F3939;
			6'd33: return 32'h35312F34;
			6'd34: return 32'h3531332C;
			6'd35: return 32'h3032362D;
			6'd36: return 32'h33302D38;
			6'd37: return 32'h4745532C;
			6'd38: return 32'h69562041;
			6'd39: return 32'h6C617573;
			6'd40: return 32'h6D654D20;
			6'd41: return 32'h2079726F;
			6'd42: return 32'h74737953;
			6'd43: return 32'h42206D65;
			6'd44: return 32'h20534F49;
			6'd45: return 32'h646F7250;
			6'd46: return 32'h64656375;
			6'd47: return 32'h20796220;
			default: return status_word(i);
		endcase
	endfunction
	// an unformatted VMU's media information (Flycast's values when the root block's 0x40 is not 0x00FF)
	function automatic logic [31:0] vmu_media(input logic [2:0] k);
		case (k)
			3'd0: return 32'h000000FF;
			3'd1: return 32'h00FE00FF;
			3'd2: return 32'h00FD0001;
			3'd3: return 32'h0000000D;
			3'd4: return 32'h001F00C8;
			default: return 32'h00000000;
		endcase
	endfunction

	function automatic logic [31:0] swap32(input logic [31:0] w);
		return {w[7:0], w[15:8], w[23:16], w[31:24]};
	endfunction

	typedef enum logic [4:0] { S_IDLE, S_H1, S_H1W, S_H2, S_H2W, S_FH, S_FHW, S_P1, S_P1W, S_P2, S_P2W, S_WD_R, S_WD_RW,
		S_WD_W, S_ANS, S_VR, S_VRW, S_VA, S_WR, S_NEXT, S_DONE } st_t;
	st_t st;
	logic [28:0] addr, ra;              // the list; the word being read
	logic [31:0] h1, h2, fh;
	logic [31:0] p1, p2;                // (a VMU's frames) the function, the location
	logic [7:0]  n, i;                  // the answer's words after its header; the word being written
	logic [7:0]  resp;
	logic        nodev;
	logic        isgun;                 // the frame's device is a gun
	logic        isvmu;                 // the frame's device is a VMU (DREAMCAST)
	logic        vfmt;                  // (a VMU's media information) its root block says formatted
	logic [16:0] va;                    // a VMU's byte
	logic [31:0] vdat;                  // the word read there
	logic [7:0]  vk, vlen;              // a block write's words: the one moved, how many
	logic        occ;                   // a gun holds the bus: the list's end waits for vblank-out
	logic        pend = 1'b0;           // a start while the port is lent
`ifdef DREAMCAST
	wire  [3:0]  vmu_on = vmu;
	wire         paused = pause;
`else
	wire  [3:0]  vmu_on = 4'd0;
	wire         paused = 1'b0;
`endif
	// a gun's status where it differs from the controller's
	function automatic logic [31:0] gun_word(input logic [5:0] i);
		case (i)
			6'd0: return 32'h81000000;
			6'd1: return 32'h00000000;
			6'd2: return 32'hFE000000;
			6'd4: return 32'h72440001;
			6'd7: return 32'h206E7547;
			6'd8, 6'd9: return 32'h20202020;
			6'd27: return 32'h01200069;
			default: return status_word(i);
		endcase
	endfunction
	logic [31:0] w;                     // the word being written
	logic [28:0] wa;

	wire rd_take = m_rd && !m_busy;
	// the word to read in S_H1 / S_H2 / S_FH / S_P1 / S_P2 / S_WD_R (kept in ra when the read is taken)
	wire [28:0] raddr = addr + ((st == S_H2) ? 29'd4 : (st == S_FH) ? 29'd8 : (st == S_P1) ? 29'd12 :
		(st == S_P2) ? 29'd16 : (st == S_WD_R) ? 29'd20 + {19'd0, vk, 2'b00} : 29'd0);
	wire wr_take = m_we && !m_busy;
	wire [1:0] bus = h1[17:16];
	wire       vsel = (st == S_VR || st == S_WD_W);  // the access is the VMU's memory
	wire [25:0] vword = VMU_BASE + {10'd0, bus, va[16:3]};
`ifdef DREAMCAST
	assign idle = (st == S_IDLE);
	assign vmu_mark = (st == S_WD_W) && wr_take;
	assign vmu_mark_bus = bus;
	assign vmu_mark_sec = va[16:9];
`endif

	// the memory's address from a register: an access starts a clock after its state is entered (st_d), when the address
	// worked out from that state's operands is there (the timing, 2026-12-24: the offset's sum and the base's ran
	// into the memory port's arbiter in the same clock). Each access leaves its state when taken.
	st_t st_d;
	logic [25:0] m_addr_q;
	always_ff @(posedge clk)
	begin
		st_d <= st;
		m_addr_q <= vsel ? vword : MAIN_BASE + {5'd0, (st == S_WR ? wa[23:3] : raddr[23:3])};
		if (rst) st_d <= S_IDLE;
	end
	always_comb
	begin
		m_rd = (st == S_H1 || st == S_H2 || st == S_FH || st == S_P1 || st == S_P2 || st == S_WD_R || st == S_VR) && st == st_d;
		m_we = (st == S_WR || st == S_WD_W) && st == st_d;
		m_addr = m_addr_q;
		m_burst = 8'd1;
		m_wdata = {w, w};
		m_be = (st == S_WD_W ? va[2] : wa[2]) ? 8'hF0 : 8'h0F;
	end
	wire [31:0] rword = ra[2] ? m_rdata[63:32] : m_rdata[31:0];
	wire [31:0] fword = mmsel ? rword : swap32(rword);     // a frame word as the device sees it

	// the controller's buttons on bus b, as maple_atomiswave_controller::getButtonState (active low, 16 bits)
	function automatic logic [15:0] buttons(input logic [15:0] p);
		logic [15:0] k;
`ifdef DREAMCAST
		k = ~(p & 16'h06FE);                // the standard pad: no C, Z, D or second D-pad
`else
		k = ~p;
`endif
		if (k[4] == 1'b0 && k[5] == 1'b0) begin k[4] = 1'b1; k[5] = 1'b1; end
		if (k[6] == 1'b0 && k[7] == 1'b0) begin k[6] = 1'b1; k[7] = 1'b1; end
		return k;
	endfunction

	// a VMU's answer word i reads its memory (block read: words 3 on; media information: words 2 to 7), and where
	wire        v_media = isvmu && resp == 8'd8 && fh[7:0] == 8'h0A && p1 == 32'h02000000;
	wire        v_read = isvmu && resp == 8'd8 && fh[7:0] == 8'h0B && p1 == 32'h02000000;
	wire        v_mem = (v_read && i >= 8'd3) || (v_media && i >= 8'd2);
	wire [15:0] v_blk = {p2[23:16], p2[31:24]};
	wire [7:0]  v_i3 = i - 8'd3, v_i2 = i - 8'd2;
	wire [16:0] v_at = v_read ? {v_blk[7:0], 9'd0} + {7'd0, v_i3, 2'b00} : 17'h1FE40 + {7'd0, v_i2, 2'b00};

	// word i of the answer (0: the header)
	logic [31:0] ans;
	always_comb
	begin
		logic [7:0] sender;
		sender = fh[15:8];
		if (!isvmu && sender[5] && vmu_on[bus]) sender[0] = 1'b1;   // the pad says its VMU is in slot 1
		if (nodev) ans = 32'hFFFF_FFFF;
		else if (i == 8'd0) ans = {n, sender, fh[23:16], resp};
		else if (isvmu)
		begin
			if (resp == 8'd5 || resp == 8'd6) ans = vmu_word(6'(i - 8'd1));
			else if (i == 8'd1) ans = p1;
			else if (v_read) ans = (i == 8'd2) ? p2 : vdat;
			else if (v_media) ans = (i == 8'd2) ? ((vdat[15:0] == 16'h00FF) ? vdat : vmu_media(3'd0))
			                                    : (vfmt ? vdat : vmu_media(3'(i - 8'd2)));
			else if (p1 == 32'h04000000) ans = 32'h02101F2F;              // the LCD: 48x32, one colour
			else ans = (i == 8'd2) ? 32'h01010000 + 32'd1999 : 32'h00000000; // the clock: 1999-01-01 00:00:00
		end
		else if (resp == 8'd8)
			case (i)
				8'd1: ans = 32'h0100_0000;
`ifdef DREAMCAST
				8'd2: ans = {trig[bus], buttons(pad[bus])};
`else
				8'd2: ans = isgun ? {16'h0000, 13'h1FFF, !gun_trig[bus], 2'b11} : {16'h8080, buttons(pad[bus])};
`endif
				default: ans = isgun ? 32'h8080_8080 : axis[bus];
			endcase
		else ans = isgun ? gun_word(6'(i - 8'd1)) : status_word(6'(i - 8'd1));
		if (!mmsel) ans = swap32(ans);
	end

	always_ff @(posedge clk)
	begin
		done <= 1'b0;
		occ_set <= 1'b0;
		if (occ_end && occ) begin done <= 1'b1; occ <= 1'b0; end
		case (st)
			S_IDLE:
				if ((start || pend) && !paused) begin addr <= {mdstar[28:5], 5'd0}; st <= S_H1; pend <= 1'b0; end
				else if (start) pend <= 1'b1;
			S_H1: if (rd_take) begin ra <= raddr; st <= S_H1W; end
			S_H1W:
				if (m_rvalid)
				begin
					h1 <= rword;
					st <= (rword[10:8] == 3'd0) ? S_H2 : S_NEXT;
					if (rword[10:8] == 3'd2 && gun[rword[17:16]])
					begin
						occ <= 1'b1; occ_set <= 1'b1; occ_bus <= rword[17:16];
					end
					if (rword[10:8] == 3'd4) occ <= 1'b0;
				end
			S_H2: if (rd_take) begin ra <= raddr; st <= S_H2W; end
			S_H2W:
				if (m_rvalid) begin h2 <= {3'd0, rword[28:5], 5'd0}; st <= S_FH; end
			S_FH: if (rd_take) begin ra <= raddr; st <= S_FHW; end
			S_FHW:
				if (m_rvalid)
				begin
					logic dev, vdev;
					fh <= fword;
					dev = present[bus] && (fword[12:8] == 5'd0);
					vdev = present[bus] && vmu_on[bus] && (fword[12:8] == 5'd1);
					nodev <= !(dev || vdev);
					isgun <= gun[bus];
					isvmu <= vdev;
					p1 <= 32'd0;
					i <= 8'd0;
					st <= S_ANS;
					if (vdev)
						case (fword[7:0])
							8'd1: begin resp <= 8'd5; n <= 8'd28; end
							8'd2: begin resp <= 8'd6; n <= 8'd48; end
							8'd3, 8'd4, 8'h0D, 8'h0E: begin resp <= 8'd7; n <= 8'd0; end
							8'h0A, 8'h0B, 8'h0C: st <= S_P1;
							default: begin resp <= 8'hFD; n <= 8'd0; end
						endcase
					else
						case (fword[7:0])
							8'd1: begin resp <= 8'd5; n <= 8'd28; end
							8'd2: begin resp <= 8'd6; n <= gun[bus] ? 8'd28 : 8'd48; end
							8'd9: begin resp <= 8'd8; n <= 8'd3; end
							8'd3, 8'd4: begin resp <= 8'd7; n <= 8'd0; end
							default: begin resp <= 8'hFD; n <= 8'd0; end
						endcase
					if (!(dev || vdev)) begin n <= 8'd0; st <= S_ANS; end
				end
			// a VMU's frame: its function word, then its location word
			S_P1: if (rd_take) begin ra <= raddr; st <= S_P1W; end
			S_P1W:
				if (m_rvalid)
				begin
					p1 <= fword;
					st <= S_ANS;
					if (fh[7:0] == 8'h0A)
					begin
						if (fword == 32'h02000000) begin resp <= 8'd8; n <= 8'd7; end        // storage
						else if (fword == 32'h04000000) begin resp <= 8'd8; n <= 8'd2; end   // LCD
						else begin resp <= 8'hFE; n <= 8'd0; end
					end
					else st <= S_P2;
				end
			S_P2: if (rd_take) begin ra <= raddr; st <= S_P2W; end
			S_P2W:
				if (m_rvalid)
				begin
					logic [15:0] blk;
					logic [17:0] at;
					p2 <= fword;
					blk = {fword[23:16], fword[31:24]};
					at = {1'b0, blk[7:0], 9'd0} + {3'd0, fword[15:8], 7'd0} + {8'd0, fh[31:24] - 8'd2, 2'b00};
					st <= S_ANS;
					if (fh[7:0] == 8'h0B)
					begin
						if (p1 == 32'h02000000) begin resp <= 8'd8; n <= 8'd130; end         // a 512-byte block
						else if (p1 == 32'h08000000) begin resp <= 8'd8; n <= 8'd3; end      // the clock
						else begin resp <= 8'hFE; n <= 8'd0; end
					end
					else if (p1 == 32'h02000000)                                            // a block write
					begin
						if (blk > 16'd255 || at > 18'h20000) begin resp <= 8'hFB; n <= 8'd0; end
						else
						begin
							resp <= 8'd7; n <= 8'd0;
							va <= 17'({1'b0, blk[7:0], 9'd0} + {3'd0, fword[15:8], 7'd0});
							vk <= 8'd0; vlen <= fh[31:24] - 8'd2;
							st <= (fh[31:24] > 8'd2) ? S_WD_R : S_ANS;
						end
					end
					else if (p1 == 32'h04000000 || p1 == 32'h08000000) begin resp <= 8'd7; n <= 8'd0; end
					else begin resp <= 8'hFE; n <= 8'd0; end
				end
			// a block write's words, from the frame into the VMU's memory
			S_WD_R: if (rd_take) begin ra <= raddr; st <= S_WD_RW; end
			S_WD_RW: if (m_rvalid) begin w <= fword; st <= S_WD_W; end
			S_WD_W:
				if (wr_take)
				begin
					va <= va + 17'd4; vk <= vk + 8'd1;
					st <= (vk + 8'd1 == vlen) ? S_ANS : S_WD_R;
				end
			S_ANS:
			begin
				wa <= h2[28:0] + {19'd0, i, 2'b00};
				if (v_mem && !nodev) begin va <= v_at; st <= S_VR; end
				else begin w <= ans; st <= S_WR; end
			end
			// a word of the VMU's memory for the answer
			S_VR: if (rd_take) begin ra <= {26'd0, va[2], 2'b00}; st <= S_VRW; end
			S_VRW:
				if (m_rvalid)
				begin
					vdat <= rword;
					if (v_media && i == 8'd2) vfmt <= (rword[15:0] == 16'h00FF);
					st <= S_VA;
				end
			S_VA: begin w <= ans; st <= S_WR; end
			S_WR:
				if (wr_take)
				begin
					i <= i + 8'd1;
					st <= (i == n) ? S_NEXT : S_ANS;
				end
			S_NEXT:
			begin
				addr <= addr + ((h1[10:8] == 3'd0) ? {17'd0, {2'd0, h1[7:0]} + 10'd3, 2'd0} : 29'd4);
				st <= h1[31] ? S_DONE : S_H1;
			end
			S_DONE:
			begin
				if (!occ) done <= 1'b1;
				st <= S_IDLE;
			end
			default: st <= S_IDLE;
		endcase
		if (rst) begin st <= S_IDLE; occ <= 1'b0; pend <= 1'b0; end
	end
`ifdef DC_MAPLEDBG
	// (simulation) each frame to a VMU: its command, function and location, and the answer's code
	always_ff @(posedge clk)
		if (st == S_ANS && i == 8'd0 && isvmu)
			$display("maple: VMU bus %0d cmd %02x func %08x pos %08x -> %02x, %0d palabras", bus, fh[7:0], p1, p2, resp, n);
`endif
endmodule
`default_nettype wire
