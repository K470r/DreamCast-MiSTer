// dc_gdrom.sv: the Dreamcast's GD-ROM drive as the SH-4 sees it on G1 (0x005F7000-0x005F70FF, aw_bus device 1), with
// or without a disc: its ATA registers, Sega's packet commands (SPI) and the G1 DMA of the sectors it reads. Written
// from the drive's documented behaviour, checked against what Flycast's gdromv3.cpp does (no code taken from it). The
// disc itself is the HPS's (hps/dc_disc.cpp): it sends the disc information block once (the TOC and session answers,
// the disc's format) and reads sectors on request through hps_io's block interface, 512-byte blocks: block FAD * 4 + n
// is the n-th quarter of a sector's 2048 bytes of data, block 0x80000000 + FAD * 8 + n the n-th 512 bytes of its whole
// 2352 (CD audio; five blocks, the last one padded).
//
// Registers (byte addresses in the block; each read is the register in the low bits):
//   0x18 alternate status (read) / device control (write, ignored)
//   0x80 data (16 bits)
//   0x84 error (read) / features (write; bit 0 at a packet command: its data by DMA)
//   0x88 interrupt reason (read) / sector count (write)
//   0x8C sector number (read: the drive's state in bits 3:0, the disc's format in 7:4)
//   0x90, 0x94 byte count, low and high
//   0x98 drive select
//   0x9C status (read: clears the interrupt) / command (write)
// Status: 7 BSY, 6 DRDY, 5 DF, 4 DSC, 3 DRQ, 0 CHECK. Interrupt reason: 1 IO, 0 CoD.
//
// ATA commands: A0 packet (then 12 bytes of an SPI command through the data register), A1 identify (80 bytes),
// EF set features, 08 soft reset, 90 diagnostics, EC identify (aborted, the ATAPI signature), anything else aborted.
// SPI commands: 00 test unit, 10 status, 11 mode, 12 set mode (its bytes taken and dropped), 13 sense, 14 TOC, 15
// session, 70 security check (no data), 71 security data, 30 read (data sectors of 2048 bytes, by PIO or by DMA), 20
// CD audio play, 21 seek (pause, stop), 22 scan (taken, does nothing, as in Flycast), 40 subcode (format 1, the Q
// channel: audio status, track, positions; format 0 its header and no subcode yet); 31 ends with sense 5 / 0x20; with
// no disc the reads end with 2 / 0x3A.
// A command with data sets the byte count, DRQ and IO and interrupts; the last word read ends it: status DRDY, IO and
// CoD, and a second interrupt.
//
// 0x71 (security data): the real answer is 43 bytes (the first, 0x1F, a valid GD-ROM: the BIOS looks only at its bit
// 0x10) hidden in about a kilobyte, each byte after one that says how many to skip (the format as MAME's gdrom.cpp
// documents it). Here: 43 records of 00 03 byte, then zeros, 1012 bytes in all. With answer bytes all zero the BIOS
// turns the disc away; with these it boots it (Flycast, the owner's BIOS, 2026-12-24).
//
// After a reset the drive is busy for BUSY_CLKS (one second), as a drive spinning up after power-on (2026-12-24): the
// state reads 0 (busy) and the status 0x00 (not even DRDY), the sense 2 / 0x04 (not ready, becoming ready); then the
// state 2 (standby) with a disc that was there when the spin-up began, 1 (pause) with one that came in during it, or 7
// (no disc), and the sense 6 / 0x29 (power-on reset). That is Flycast's (gdromv3.cpp gd_setdisc: standby, or pause when
// the disc comes with the drive busy; GDRomschd: standby at the end of the busy time). The BIOS plays its boot
// animation and music while the drive is busy; with the drive ready and empty at once it skipped both (the first board
// test: the logo complete at once, no music). Flycast does the same (imgread/common.cpp initDrive and
// discSwapCallback, a second at the SH-4's 200 MHz). A disc put in or taken out later spins the drive up again, with
// the sense 6 / 0x28 (medium changed) after, and the disc put in reads standby.
//
// CD audio (CDDA): play takes a start, an end (0: the disc's end) and repeats (15: for ever); the drive reads the
// sectors' 2352 bytes (588 stereo samples of 16 bits, 44.1 kHz) into one of two halves of an 8 KB buffer while the other
// plays, a sample each tick of the AICA's sample clock (cd_tick), out on cd_l / cd_r: the AICA mixes them as its
// external input (EXTS 0 and 1, the levels and pans of DSP outputs 16 and 17). A data read goes first; while it runs the
// audio may run dry (silence). The drive's state is 3 (play) while it plays, pause after; the status and subcode
// answers give the audio position, its track (from the TOC in the information block, tracks 1 to 31) and the time in it.
//
// The G1 DMA (SB_GDST, gd_start): the sectors of a read go to main RAM at SB_GDSTAR as they come, SB_GDLEN bytes, then
// gd_done (ISTNRM bit 14); a read's sectors may take several DMAs. A DMA started with no read going waits for one; with
// no disc it ends at once.
`default_nettype none
module dc_gdrom #(
	parameter int BUSY_CLKS = 81_000_000,
	parameter logic [25:0] MAIN_BASE = 26'h300_0000   // main RAM in the memory master's 64-bit words
) (
	input  logic        clk,
	input  logic        rst,

	input  logic        r_req,
	input  logic        r_we,
	input  logic [7:0]  r_addr,
	input  logic [15:0] r_wdata,
	output logic        r_ack,
	output logic [31:0] r_rdata,

	output logic        irq,            // Holly's ISTEXT bit 0, a level: until the status register is read

	// the disc (the HPS): its information block (hps/dc_disc.h), and sectors as hps_io blocks (above)
	input  logic        disc_in,
	input  logic        info_we,
	input  logic [9:0]  info_addr,
	input  logic [7:0]  info_data,
	output logic [31:0] sec_lba,        // the first 512-byte block
	output logic [5:0]  sec_cnt,        // blocks - 1
	output logic        sec_rd,
	input  logic        sec_ack,
	input  logic [11:0] sec_baddr,
	input  logic [7:0]  sec_bdata,
	input  logic        sec_bwr,

	// CD audio to the AICA: the next sample on its sample clock's tick
	input  logic        cd_tick,
	output logic signed [15:0] cd_l,
	output logic signed [15:0] cd_r,

	// the G1 DMA (holly_sb) and its memory master
	input  logic        gd_start,
	input  logic [31:0] gdstar,
	input  logic [31:0] gdlen,
	output logic        gd_done,
	output logic        gd_step,        // a word written: holly_sb's GDSTARD and GDLEND advance by 8
	output logic        m_we,
	output logic [25:0] m_addr,
	output logic [7:0]  m_burst,
	output logic [63:0] m_wdata,
	output logic [7:0]  m_be,
	input  logic        m_busy
);
	typedef enum logic [2:0] { G_CMD, G_PKT, G_DIN, G_DOUT, G_RD, G_DMA, G_EXE } gst_t;
	gst_t        gst;
	logic [7:0]  status, error, ireason, seccnt, features, drvsel;
	logic [15:0] bytecnt;
	logic [7:0]  pkt [0:11];
	logic [2:0]  pk;                    // packet words taken
	logic [7:0]  dcmd;                  // the data's source: an SPI command, or A1 for identify
	logic [11:0] dpos, dend;            // the next byte, the end
	logic [9:0]  dbase;                 // a source in the information block: its first byte
	logic [3:0]  sns_key;
	logic [7:0]  sns_asc;
	logic [3:0]  rs_key;                // the sense as REQ_ERROR answers it (taken when it comes)
	logic [7:0]  rs_asc;
	logic        rq_q;
	logic [2:0]  dw;                    // a data register read waits for the memories (five clocks: the bytes below are registers)

	localparam logic [3:0] S_PAUSE = 4'd1, S_STANDBY = 4'd2, S_PLAY = 4'd3, S_NODISC = 4'd7;
	logic        busy;                  // spinning up
	logic [26:0] spin;
	logic        after_rst;             // the spin-up after a reset (not after a disc change)
	logic        disc_start;            // a disc was there when the spin-up began (standby after it; else pause)
	logic        disc_q;
	logic        has_disc;              // the disc the drive spun up with
	logic [3:0]  dstate;                // its state once spun up
	logic [3:0]  fmt;                   // the disc's format (the information block's byte 0x342)
	wire  [7:0]  drv_st = busy ? 8'h00 : {has_disc ? fmt : 4'd0, has_disc ? dstate : S_NODISC};

	// the disc information block: 512 x 16 (the HPS writes bytes)
	logic [15:0] inf_q;
	wire  [8:0]  inf_ra = 9'((dbase + 10'(dpos)) >> 1);
	bram_be #(.W(16), .D(512)) u_info (.clk, .we(info_we), .wa(info_addr[9:1]), .be({info_addr[0], !info_addr[0]}),
		.wd({info_data, info_data}), .ra(inf_ra), .rq(inf_q));
	always_ff @(posedge clk) if (info_we && info_addr == 10'h342) fmt <= info_data[3:0];

	// the sector: 256 x 64 (the HPS writes bytes; the data register reads 16 bits of it, the DMA 64)
	logic [63:0] sec_q;
	logic [7:0]  sec_ra;
	bram_be #(.W(64), .D(256)) u_sec (.clk, .we(sec_bwr && !afetch && !sec_baddr[11]), .wa(sec_baddr[10:3]),
		.be(8'd1 << sec_baddr[2:0]), .wd({8{sec_bdata}}), .ra(sec_ra), .rq(sec_q));

	// ---------------------------------------------------------------- CD audio
	// the tracks (the TOC's entries in the information block, tracks 1 to 31: the start and control of each; an
	// entry of FF, a track not in that area, is left out)
	// (start and control in a block RAM, {ctrl, fad} at the track's number, read a clock later by the scan below: as
	// registers with their 31-way choice they took about 870 flip-flops, the fit, 2026-12-24)
	logic        tkw;                   // an entry's write, a clock after its last byte
	logic [4:0]  tkw_a;
	logic [27:0] tkw_d;
	logic [31:0] tk_q;
	logic [31:1] tk_ok;
	logic [19:0] leadout;               // the disc's end (session 0's answer, bytes 3..5)
	logic [7:0]  ent0, ent1, ent2;
	// (the info port's byte a clock later, with its entry's offset: the timing, 2026-12-24; the HPS writes slowly)
	logic        iq_we, iq_tab;
	logic [9:0]  iq_addr, iq_o;
	logic [7:0]  iq_data;
	always_ff @(posedge clk)
	begin
		iq_we <= info_we; iq_addr <= info_addr; iq_data <= info_data;
		// an entry: 4 bytes; area 0 at 0x000, area 1 at 0x198 (entries 1..31 of each)
		iq_o <= (info_addr >= 10'h198) ? info_addr - 10'h198 : info_addr;
		iq_tab <= info_addr < 10'h330;
		if (rst) iq_we <= 1'b0;
	end
	always_ff @(posedge clk)
	begin
		tkw <= 1'b0;
		if (iq_we)
		begin
			logic [6:0] n;
			n = 7'(iq_o[9:2]) + 7'd1;
			if (iq_tab && n <= 7'd31)
				case (iq_o[1:0])
					2'd0: ent0 <= iq_data;
					2'd1: ent1 <= iq_data;
					2'd2: ent2 <= iq_data;
					default:
						if (ent0 != 8'hFF)
						begin
							tkw <= 1'b1; tkw_a <= 5'(n); tkw_d <= {ent0[7:4], ent1, ent2, iq_data}; tk_ok[5'(n)] <= 1'b1;
						end
				endcase
			if (iq_addr == 10'h333) leadout[19:16] <= iq_data[3:0];
			if (iq_addr == 10'h334) leadout[15:8] <= iq_data;
			if (iq_addr == 10'h335) leadout[7:0] <= iq_data;
			if (iq_addr == 10'h000) tk_ok <= '0;      // a new block
		end
	end
	// where a position is: its track, the track's start and control, one entry a clock (the answers use the last scan)
	logic [19:0] pos_fad;               // the position the answers give: the audio's, or the last sector read
	logic [4:0]  sc_i;
	logic [4:0]  c_trk, pos_trk;
	logic [19:0] c_start, pos_start;
	logic [3:0]  c_ctrl, pos_ctrl;
	logic [4:0]  s_i;                   // the entry read (a clock behind sc_i: the timing)
	logic        s_ok;
	wire  [19:0] s_fad = tk_q[19:0];    // the RAM's word for s_i
	wire  [3:0]  s_ctrl = tk_q[27:24];
	bram_be #(.W(32), .D(32), .LANE(32)) u_tk (.clk, .we(tkw), .wa(tkw_a), .be(4'hF), .wd({4'd0, tkw_d}), .ra(sc_i),
		.rq(tk_q));
	always_ff @(posedge clk)
	begin
		// tracks in order: the last one starting at or before the position
		logic [4:0]  t;
		logic [19:0] st;
		logic [3:0]  ct;
		s_i <= sc_i; s_ok <= tk_ok[sc_i];
		t = (s_i == 5'd1) ? 5'd0 : c_trk;
		st = (s_i == 5'd1) ? 20'd150 : c_start;
		ct = (s_i == 5'd1) ? 4'd4 : c_ctrl;
		if (s_ok && s_fad <= pos_fad) begin t = s_i; st = s_fad; ct = s_ctrl; end
		c_trk <= t; c_start <= st; c_ctrl <= ct;
		if (s_i == 5'd31) begin pos_trk <= (t == 5'd0) ? 5'd1 : t; pos_start <= st; pos_ctrl <= ct; end
		sc_i <= (sc_i == 5'd31) ? 5'd1 : sc_i + 5'd1;
		if (rst) begin sc_i <= 5'd1; s_i <= 5'd0; pos_trk <= 5'd1; pos_start <= 20'd150; pos_ctrl <= 4'd4; end
	end
	logic [19:0] pos_elapsed;                // (a register: the timing)
	always_ff @(posedge clk) pos_elapsed <= pos_fad - pos_start;

	// play: its range and state; the buffer's two halves (588 samples each, at 0 and 1024)
	localparam logic [1:0] CD_NOINFO = 2'd0, CD_PLAYING = 2'd1, CD_PAUSED = 2'd2, CD_ENDED = 2'd3;
	logic [1:0]  cd_st;
	logic [19:0] cd_start, cd_end, cd_cur, cd_next;   // the range, the sector playing, the next to read
	logic [3:0]  cd_rep;
	logic        cd_more;                 // sectors left to read
	logic        nx_last;                 // the next sector is the range's last
	logic [1:0]  afull;                   // the halves holding a sector
	logic [19:0] hfad [0:1];              // their sectors
	logic        aplay;                   // the half playing
	logic        afetch, afh;             // reading a sector into half afh
	logic        adrop;                   // the sector coming in is no longer wanted (a new play, seek or read)
	logic [9:0]  apos;                    // the next sample in it
	logic [31:0] aud_q;
	bram_be #(.W(32), .D(2048)) u_aud (.clk, .we(sec_bwr && afetch && sec_baddr < 12'd2352), .wa({afh, sec_baddr[11:2]}),
		.be(4'd1 << sec_baddr[1:0]), .wd({4{sec_bdata}}), .ra({aplay, apos}), .rq(aud_q));
	always_ff @(posedge clk) pos_fad <= (cd_st == CD_PLAYING || cd_st == CD_PAUSED || cd_st == CD_ENDED) ? cd_cur : cur_fad;

	// a read (SPI 30): the next sector and how many are left; the buffer holds one sector
	logic [19:0] rd_fad, cur_fad;
	logic [23:0] rd_left;
	logic        buf_full, fetch;
	logic [7:0]  dma_w;                 // the DMA's next word in the buffer
	logic        dma_on;
	logic [23:0] dma_dst;               // main RAM, byte address
	logic [24:0] dma_left;              // bytes
	logic [1:0]  dph;                   // the DMA's word: 0 address the buffer, 1 its data comes, 2 written

	// the security data's first 129 bytes (SPI 71), byte i at bits 8i: records of 00 03 and a character of
	// "T-0000000 SEGA ENTERPRISES ..." (the bytes the core always gave, from a table since 2026-12-24)
	localparam logic [8*129-1:0] SEC71 = 1032'h2003004103004E03004103005403004103004B03004103004703004503005303002003004103004703004503005303005303004503005303004903005203005003005203004503005403004E03004503002003004103004703004503005303002003003003003003003003003003003003003003003003002D03005403001F0300;

	// the response bytes (i: from the start of the command's data); st: the drive's state
	function automatic logic [7:0] rbyte(input logic [7:0] c, input logic [10:0] i, input logic [3:0] key,
	                                     input logic [7:0] asc, input logic [7:0] st, input logic [19:0] fad,
	                                     input logic [3:0] rep, input logic [3:0] ctrl, input logic [4:0] trk,
	                                     input logic [19:0] el, input logic [1:0] cst);
		logic [7:0] b;
		b = 8'h00;
		case (c)
			8'hA1:  // identify: the drive's name and firmware
				if (i == 11'd0 || i == 11'd1 || i == 11'd2) b = 8'h20;
				else if (i >= 11'd16 && i < 11'd32) b = (i == 11'd16) ? "S" : (i == 11'd17) ? "E" : 8'h20;
				else if (i >= 11'd32 && i < 11'd48)
					case (i[3:0])
						4'd0: b = "C"; 4'd1: b = "D"; 4'd2: b = "-"; 4'd3: b = "R"; 4'd4: b = "O"; 4'd5: b = "M";
						4'd6: b = " "; 4'd7: b = "D"; 4'd8: b = "R"; 4'd9: b = "I"; 4'd10: b = "V"; 4'd11: b = "E";
						default: b = 8'h20;
					endcase
				else if (i == 11'd48) b = "6";
				else if (i == 11'd49) b = ".";
				else if (i == 11'd50) b = "4";
				else if (i == 11'd51) b = "3";
			8'h10:  // status: the drive's state and format, control / ADR, track, index 1, the FAD
				case (i[3:0])
					4'd0: b = {4'd0, st[3:0]};
					4'd1: b = {st[7:4], rep};
					4'd2: b = {ctrl, 4'd1};
					4'd3: b = {3'd0, trk};
					4'd4: b = 8'h01;
					4'd5: b = {4'd0, fad[19:16]};
					4'd6: b = fad[15:8];
					4'd7: b = fad[7:0];
					default: b = 8'h00;
				endcase
			8'h11:  // mode: standby time, read flags, retries, the drive's name, version and date
				case (i[4:0])
					5'd4:  b = 8'hB4;
					5'd5:  b = 8'h19;
					5'd9:  b = 8'h08;
					5'd10: b = "S"; 5'd11: b = "E";
					5'd12, 5'd13, 5'd14, 5'd15, 5'd16, 5'd17: b = 8'h20;
					5'd18: b = "R"; 5'd19: b = "e"; 5'd20: b = "v"; 5'd21: b = " ";
					5'd22: b = "6"; 5'd23: b = "."; 5'd24: b = "4"; 5'd25: b = "3";
					5'd26: b = "9"; 5'd27: b = "9"; 5'd28: b = "0"; 5'd29: b = "4"; 5'd30: b = "0"; 5'd31: b = "8";
					default: b = 8'h00;
				endcase
			8'h13:  // sense
				case (i[3:0])
					4'd0: b = 8'hF0;
					4'd2: b = {4'd0, key};
					4'd8: b = asc;
					default: b = 8'h00;
				endcase
			8'h71:  // security data: records 00 03 byte for the 43 bytes, then zeros (a table: no division by 3 here)
				if (i < 11'd129) b = SEC71[8 * i[7:0] +: 8];
			8'h40, 8'hC0:   // subcode: format 1 (40), the Q channel; format 0 (C0) its header and no subcode yet
				case (i[6:0])
					7'd1: b = (cst == 2'd1) ? 8'h11 : (cst == 2'd2) ? 8'h12 : (cst == 2'd3) ? 8'h13 : 8'h15;
					7'd3: b = (c == 8'h40) ? 8'h0E : 8'd100;
					7'd4: b = (c == 8'h40) ? {ctrl, 4'd1} : 8'h00;
					7'd5: b = (c == 8'h40) ? {3'd0, trk} : 8'h00;
					7'd6: b = (c == 8'h40) ? 8'h01 : 8'h00;
					7'd7: b = (c == 8'h40) ? {4'd0, el[19:16]} : 8'h00;
					7'd8: b = (c == 8'h40) ? el[15:8] : 8'h00;
					7'd9: b = (c == 8'h40) ? el[7:0] : 8'h00;
					7'd11: b = (c == 8'h40) ? {4'd0, fad[19:16]} : 8'h00;
					7'd12: b = (c == 8'h40) ? fad[15:8] : 8'h00;
					7'd13: b = (c == 8'h40) ? fad[7:0] : 8'h00;
					default: b = 8'h00;
				endcase
			8'hF4: b = 8'hFF;                   // the TOC with no disc
			8'hF5: if (i == 11'd0) b = {4'd0, st[3:0]};   // the session with no disc
			default: b = 8'h00;
		endcase
		return b;
	endfunction

	// the data register's word: from the information block (TOC, session), the sector, or the bytes above
	// (the timing: the offset's part, the offset, then the byte, each in a register; one rbyte works out the low and
	// the high byte on alternate clocks (its logic once: the fit, 2026-12-24). A data register read waits five clocks,
	// so both bytes are the read's own by then: dpos and the command do not change between the reads)
	logic [7:0]  radd;                  // the offset from byte 2 (status, mode, sense), else 0
	logic [11:0] roff;
	logic        rsel, roff_hi;             // the byte worked out this clock: the low and the high in turn (one rbyte)
	logic [7:0]  rd_lo_c, rd_hi_c;
	always_ff @(posedge clk)
	begin
		radd <= ((dcmd == 8'h10) || (dcmd == 8'h11) || (dcmd == 8'h13)) ? pkt[2] : 8'd0;
		rsel <= !rsel;
		roff <= dpos + 12'(radd) + 12'(rsel);
		roff_hi <= rsel;
		if (roff_hi) rd_hi_c <= rbyte(dcmd, roff[10:0], rs_key, rs_asc, drv_st, pos_fad, cd_rep, pos_ctrl, pos_trk, pos_elapsed, cd_st);
		else rd_lo_c <= rbyte(dcmd, roff[10:0], rs_key, rs_asc, drv_st, pos_fad, cd_rep, pos_ctrl, pos_trk, pos_elapsed, cd_st);
	end
	logic [15:0] dword;
	always_comb
		case (dcmd)
			8'h14: dword = inf_q;
			8'h15: dword = (dpos == 12'd0) ? {inf_q[15:8], 4'd0, drv_st[3:0]} : inf_q;
			8'h30: dword = sec_q[16 * dpos[2:1] +: 16];
			default: dword = {rd_hi_c, rd_lo_c};
		endcase
	assign sec_ra = (gst == G_DMA) ? dma_w : dpos[10:3];

	// a command with data: n bytes from source c (from byte 'base' of the information block for 14 and 15)
	// (chk: the status's CHECK bit from here on)
	task automatic din(input logic [7:0] c, input logic [11:0] n, input logic chk, input logic [9:0] base);
		dcmd <= c;
		dpos <= 12'd0;
		dend <= n;
		dbase <= base;
		if (n == 12'd0) fin(chk);
		else
		begin
			bytecnt <= {4'd0, n};
			ireason <= 8'h02;           // IO, not CoD
			status <= {1'b0, status[6:4], 1'b1, status[2:1], chk};   // DRQ, not BSY
			gst <= G_DIN;
			irq <= 1'b1;
		end
	endtask
	// the command's end
	task automatic fin(input logic chk);
		status <= {1'b0, 1'b1, status[5:4], 1'b0, status[2:1], chk};    // DRDY, not BSY, not DRQ
		ireason <= 8'h03;               // IO, CoD
		gst <= G_CMD;
		irq <= 1'b1;
	endtask
	wire        sns_chk = (sns_key != 4'd0) && (sns_key != 4'hB);
	logic [10:0] alloc, l40, lc0;      // the TOC's length, the subcode's (Q channel, format 0); registers: the timing
	logic [9:0]  b15;                  // the session's answer in the information block
	always_ff @(posedge clk)
	begin
		alloc <= 11'({pkt[3], pkt[4]} > 16'd408 ? 16'd408 : {pkt[3], pkt[4]});
		l40 <= ({pkt[3], pkt[4]} > 16'd14) ? 11'd14 : 11'({pkt[3], pkt[4]});
		lc0 <= ({pkt[3], pkt[4]} > 16'd100) ? 11'd100 : 11'({pkt[3], pkt[4]});
		b15 <= 10'h330 + 10'(pkt[2]) * 10'd6;
	end
	wire        ready = has_disc && !busy;

	// an SPI command's numbers, worked out in the clocks after its last word (G_EXE), so that no MSF conversion or
	// compare is in the clock that takes the word (the timing, 2026-12-24): FAD = M * 4500 + S * 75 + F
	// (one conversion for bytes 2..4 and 8..10 on alternate clocks, the fit, 2026-12-25; positions in 20 bits: a GD-ROM's
	// last FAD is about 549150, so a byte 2 above 0F or a minute above 232 is out of any disc and its top bits are lost)
	logic        cv_sel, cv_q;          // the conversion's bytes this clock: 0 start (2..4), 1 end (8..10); a clock later
	logic [19:0] cv_1, cv_2;
	wire  [7:0]  cv_m = cv_sel ? pkt[8] : pkt[2], cv_s = cv_sel ? pkt[9] : pkt[3], cv_f = cv_sel ? pkt[10] : pkt[4];
	logic [19:0] msf_a, msf_e;          // bytes 2..4 and 8..10 as MSF
	logic [19:0] sp_a, sp_e0, sp_e;     // play / seek: the start and the end (byte 1's mode: 2 MSF, else FAD; end 0: the
	logic        sp_ae, sp_aend;        // disc's end); start before the end, and before the end playing
	logic [2:0]  ex;                    // clocks left to the command (G_EXE)
	always_ff @(posedge clk)
	begin
		cv_sel <= !cv_sel; cv_q <= cv_sel;
		cv_1 <= 20'(cv_m) * 20'd4500;
		cv_2 <= 20'(cv_s) * 20'd75 + 20'(cv_f);
		if (cv_q) msf_e <= cv_1 + cv_2; else msf_a <= cv_1 + cv_2;
		sp_a <= (pkt[1][2:0] == 3'd2) ? msf_a : {pkt[2][3:0], pkt[3], pkt[4]};
		sp_e0 <= (pkt[1][2:0] == 3'd2) ? msf_e : {pkt[8][3:0], pkt[9], pkt[10]};
		sp_e <= (sp_e0 == 20'd0) ? leadout : sp_e0;
		sp_ae <= sp_a < sp_e;
		sp_aend <= sp_a < cd_end;
	end

	always_ff @(posedge clk)
	begin
		gd_done <= 1'b0;
		gd_step <= 1'b0;
		// the spin-up: when it ends, the drive reports the disc (or none), the sense: power-on reset or medium changed
		disc_q <= disc_in;
		if (busy)
		begin
			spin <= spin + 27'd1;
			if (spin == 27'(BUSY_CLKS - 1))
			begin
				busy <= 1'b0; has_disc <= disc_in; dstate <= (disc_in && disc_start) ? S_STANDBY : S_PAUSE;
				sns_key <= 4'd6; sns_asc <= after_rst ? 8'h29 : 8'h28; after_rst <= 1'b0;
			end
		end
		else if (disc_in != disc_q)
		begin
			busy <= 1'b1; spin <= 27'd0; sns_key <= 4'd2; sns_asc <= 8'h04; has_disc <= 1'b0; rd_left <= '0;
			disc_start <= disc_in;
			cd_st <= CD_NOINFO; afull <= 2'b00; adrop <= afetch;
		end

		nx_last <= cd_next + 20'd1 >= cd_end;   // (a register: the timing; cd_next does not change while a sector comes)
		// a sector from the HPS: asked while the buffer is free and a read has sectors left; in when its ack falls
		if (!fetch && !afetch && !buf_full && rd_left != 24'd0 && ready && (gst == G_RD || gst == G_DMA))
		begin
			fetch <= 1'b1; sec_lba <= {10'd0, rd_fad, 2'b00}; sec_cnt <= 6'd3; sec_rd <= 1'b1;
		end
		// CD audio: a sector's 2352 bytes into a free half while it plays
		else if (!fetch && !afetch && cd_st == CD_PLAYING && cd_more && ready && !(afull[0] && afull[1]))
		begin
			afetch <= 1'b1; afh <= afull[aplay] ? !aplay : aplay;
			sec_lba <= {1'b1, 8'd0, cd_next, 3'd0}; sec_cnt <= 6'd4; sec_rd <= 1'b1;
		end
		if (sec_ack) sec_rd <= 1'b0;
		if (fetch && !sec_rd && !sec_ack)
		begin
			fetch <= 1'b0; buf_full <= 1'b1; cur_fad <= rd_fad;
			rd_fad <= rd_fad + 20'd1; rd_left <= rd_left - 24'd1;
		end
		if (afetch && !sec_rd && !sec_ack)
		begin
			afetch <= 1'b0; adrop <= 1'b0;
			if (!adrop)
			begin
				afull[afh] <= 1'b1; hfad[afh] <= cd_next;
				if (nx_last)
				begin
					if (cd_rep != 4'd0) begin cd_next <= cd_start; if (cd_rep != 4'd15) cd_rep <= cd_rep - 4'd1; end
					else cd_more <= 1'b0;
				end
				else cd_next <= cd_next + 20'd1;
			end
		end
		// a sample each tick of the AICA's sample clock; silence while the next sector isn't in; the end when none is left
		if (cd_tick)
		begin
			cd_l <= 16'sd0; cd_r <= 16'sd0;
			if (cd_st == CD_PLAYING)
			begin
				if (afull[aplay])
				begin
					cd_l <= aud_q[15:0]; cd_r <= aud_q[31:16]; cd_cur <= hfad[aplay];
					if (apos == 10'd587) begin apos <= 10'd0; afull[aplay] <= 1'b0; aplay <= !aplay; end
					else apos <= apos + 10'd1;
				end
				else if (!cd_more && !afetch) begin cd_st <= CD_ENDED; dstate <= S_PAUSE; end
			end
		end
		// a PIO read: the sector is in, out through the data register
		if (gst == G_RD && buf_full)
		begin
			dcmd <= 8'h30; dpos <= 12'd0; dend <= 12'd2048;
			bytecnt <= 16'd2048; ireason <= 8'h02;
			status <= {1'b0, 1'b1, status[5:4], 1'b1, status[2:1], 1'b0};   // DRDY, DRQ
			gst <= G_DIN; irq <= 1'b1;
		end

		// the DMA: a start; with a read going, its sectors as they come; with no disc, its end at once
		if (gd_start)
		begin
			if (!has_disc) gd_done <= 1'b1;
			else
			begin
				dma_on <= 1'b1; dma_dst <= gdstar[23:0]; dph <= 2'd0;
				dma_left <= (gdlen[24:0] == 25'd0) ? 25'h1000000 : gdlen[24:0];
			end
		end
		if (dma_on && gst == G_DMA && buf_full)
			case (dph)
				2'd0: dph <= 2'd1;                                  // sec_ra = dma_w: the word's address
				2'd1: begin m_wdata <= sec_q; m_we <= 1'b1; dph <= 2'd2; end   // its data, out to memory
				default:
					if (!m_busy)
					begin
						m_we <= 1'b0;
						dma_dst <= dma_dst + 24'd8; dma_left <= dma_left - 25'd8; dma_w <= dma_w + 8'd1; gd_step <= 1'b1;
						dph <= 2'd0;
						if (dma_w == 8'd255) buf_full <= 1'b0;
						if (dma_left == 25'd8) begin dma_on <= 1'b0; gd_done <= 1'b1; end
					end
			endcase
		// the read's end: every sector sent
		if (gst == G_DMA && rd_left == 24'd0 && !buf_full && !fetch)
		begin
			dstate <= S_PAUSE;
			fin(1'b0);
		end

		rq_q <= r_req;
		r_ack <= 1'b0;
		// a register access: one each request (held until the ack); a data register read waits five clocks
		if (dw != 3'd0)
		begin
			dw <= dw - 3'd1;
			if (dw == 3'd1)
			begin
				r_ack <= 1'b1;
				r_rdata <= {16'd0, dword};
				dpos <= dpos + 11'd2;
				bytecnt <= bytecnt - 16'd2;
				if (dpos + 11'd2 >= dend)
				begin
					if (dcmd != 8'h30) fin(status[0]);
					else
					begin
						buf_full <= 1'b0;
						if (rd_left == 24'd0) begin dstate <= S_PAUSE; fin(1'b0); end
						else begin status <= 8'h80; gst <= G_RD; end   // BSY until the next sector
					end
				end
			end
		end
		else if (r_req && !rq_q)
		begin
			r_rdata <= 32'd0;
			if (!r_we && r_addr == 8'h80 && gst == G_DIN) dw <= 3'd5;
			else r_ack <= 1'b1;
			if (!r_we)
				case (r_addr)
					8'h18: r_rdata <= {24'd0, status};
					8'h84: r_rdata <= {24'd0, sns_key, error[3:0]};
					8'h88: r_rdata <= {24'd0, ireason};
					8'h8C: r_rdata <= {24'd0, drv_st};
					8'h90: r_rdata <= {24'd0, bytecnt[7:0]};
					8'h94: r_rdata <= {24'd0, bytecnt[15:8]};
					8'h98: r_rdata <= {24'd0, drvsel};
					8'h9C:
					begin
						irq <= 1'b0;
						r_rdata <= drvsel[4] ? 32'd0 : {24'd0, status};   // no slave drive
					end
					default: ;
				endcase
			else
				case (r_addr)
					8'h80:
						if (gst == G_PKT)
						begin
							pkt[{pk, 1'b0}] <= r_wdata[7:0];
							pkt[{pk, 1'b1}] <= r_wdata[15:8];
							pk <= pk + 3'd1;
							if (pk == 3'd5)
							begin
								// the SPI command is whole: it runs a few clocks later (below), when its numbers are worked out
								gst <= G_EXE; ex <= 3'd7;
								status <= {1'b1, status[6:4], 1'b0, status[2:0]};   // BSY, not DRQ
							end
						end
						else if (gst == G_DOUT)
						begin
							dpos <= dpos + 11'd2;
							if (dpos + 11'd2 >= dend) fin(status[0]);
						end
					8'h84: features <= r_wdata[7:0];
					8'h88: seccnt <= r_wdata[7:0];
					8'h90: bytecnt[7:0] <= r_wdata[7:0];
					8'h94: bytecnt[15:8] <= r_wdata[7:0];
					8'h98: drvsel <= {drvsel[7:5], r_wdata[4:0]};
					8'h9C:
						if (!drvsel[4])
						begin
							error[2] <= 1'b0;                  // ABRT
							case (r_wdata[7:0])
								8'hA0:
								begin
									// packet: its 12 bytes next
									pk <= 3'd0;
									ireason <= 8'h01;              // CoD, not IO
									status <= {1'b0, status[6:4], 1'b1, status[2:1], sns_chk && sns_key != 4'd6};
									gst <= G_PKT;
								end
								8'hA1: din(8'hA1, 12'd80, sns_chk && sns_key != 4'd6, 10'd0);
								8'hEF: begin fin(sns_chk && sns_key != 4'd6); status[5:4] <= 2'b00; end
								8'h08:
								begin
									status <= 8'h00; error <= 8'h01; ireason <= 8'h01; bytecnt <= 16'hEB14;
									sns_key <= 4'd0; sns_asc <= 8'h00; gst <= G_CMD;
								end
								8'h90:
								begin
									error <= 8'h01; sns_key <= 4'd0;
									status <= {2'b01, status[5:1], 1'b1}; gst <= G_CMD; irq <= 1'b1;
								end
								8'hEC:
								begin
									drvsel <= 8'hA0; seccnt <= 8'h01; bytecnt <= 16'hEB14; error <= 8'h04;
									status <= 8'h41; gst <= G_CMD; irq <= 1'b1;
								end
								default:
								begin
									error <= 8'h04;                  // ABRT (the sense key reads in 7:4)
									if (r_wdata[7:0] != 8'h00) begin sns_key <= 4'd5; sns_asc <= 8'h20; end
									status <= {2'b01, status[5:4], 1'b0, status[2:1], 1'b1};
									gst <= G_CMD; irq <= 1'b1;
								end
							endcase
						end
					default: ;
				endcase
		end
		// the SPI command, seven clocks after its last word (its numbers are in the registers by then: msf_a, sp_a, ...)
		if (gst == G_EXE)
		begin
			ex <= ex - 3'd1;
			if (ex == 3'd1)
			begin
				gst <= G_CMD;
					case (pkt[0])
						8'h00: fin(busy);
						8'h70: fin(1'b0);
						8'h10: din(8'h10, 12'(pkt[4]), sns_chk, 10'd0);
						8'h11: din(8'h11, 12'(pkt[4]), sns_chk, 10'd0);
						8'h12:
						begin
							// set mode: its bytes come in, then the end
							dpos <= 12'd0;
							dend <= 12'(pkt[4]);
							if (pkt[4] == 8'd0) fin(sns_chk);
							else
							begin
								bytecnt <= {8'd0, pkt[4]};
								ireason <= 8'h00;
								status <= {1'b0, status[6:4], 1'b1, status[2:1], sns_chk};
								gst <= G_DOUT;
								irq <= 1'b1;
							end
						end
						8'h13:
						begin
							din(8'h13, 12'(pkt[4]), 1'b0, 10'd0);
							rs_key <= sns_key; rs_asc <= sns_asc; sns_key <= 4'd0; sns_asc <= 8'h00;
						end
						8'h14:
							if (ready) din(8'h14, 12'(alloc), sns_chk, pkt[1][0] ? 10'h198 : 10'h000);
							else din(8'hF4, 12'(alloc), sns_chk, 10'd0);     // no disc: all FF
						8'h15:
							if (ready) din(8'h15, 12'(pkt[4]), sns_chk, b15);
							else din(8'hF5, 12'(pkt[4]), sns_chk, 10'd0);   // no disc: the state, zeros
						8'h71:
							if (ready) begin din(8'h71, 12'd1012, 1'b0, 10'd0); dstate <= S_PAUSE; end
							else begin sns_key <= 4'd2; sns_asc <= 8'h3A; fin(1'b1); end
						8'h30:
							if (ready)
							begin
								// FAD (or MSF when bit 0 of byte 1), count in bytes 8..10
								rd_fad <= pkt[1][0] ? msf_a : {pkt[2][3:0], pkt[3], pkt[4]};
								rd_left <= {pkt[8], pkt[9], pkt[10]};
								buf_full <= 1'b0; dma_w <= 8'd0;
								cd_st <= CD_NOINFO; afull <= 2'b00; adrop <= afetch;   // (audio stops)
								status <= 8'h80;                 // BSY while the drive reads
								gst <= features[0] ? G_DMA : G_RD;
								if ({pkt[8], pkt[9], pkt[10]} == 24'd0) fin(1'b0);
							end
							else begin sns_key <= 4'd2; sns_asc <= 8'h3A; fin(1'b1); end
						8'h20:   // CD audio: play (1 FAD, 2 MSF: start in bytes 2..4, end in 8..10, repeats in 6; 7 resume)
							if (!ready) begin sns_key <= 4'd2; sns_asc <= 8'h3A; fin(1'b1); end
							else
							begin
								if (pkt[1][2:0] == 3'd1 || pkt[1][2:0] == 3'd2)
								begin
									cd_start <= sp_a; cd_cur <= sp_a; cd_next <= sp_a; cd_end <= sp_e; cd_more <= sp_ae;
									cd_rep <= pkt[6][3:0]; cd_st <= CD_PLAYING; dstate <= S_PLAY;
									afull <= 2'b00; aplay <= 1'b0; apos <= 10'd0; adrop <= afetch;
								end
								else if (pkt[1][2:0] == 3'd7 && cd_st == CD_PAUSED)
								begin
									if (cd_cur > cd_end) begin cd_st <= CD_ENDED; dstate <= S_STANDBY; end
									else begin cd_st <= CD_PLAYING; dstate <= S_PLAY; end
								end
								fin(1'b0);
							end
						8'h21:   // seek (1 FAD, 2 MSF: paused there; 3 stop, home; 4 pause)
							if (!ready) begin sns_key <= 4'd2; sns_asc <= 8'h3A; fin(1'b1); end
							else
							begin
								if (cd_st == CD_PLAYING) cd_st <= CD_PAUSED;
								case (pkt[1][2:0])
									3'd1, 3'd2:
									begin
										dstate <= S_PAUSE;
										cd_start <= sp_a; cd_cur <= sp_a; cd_next <= sp_a; cd_more <= sp_aend;
										afull <= 2'b00; aplay <= 1'b0; apos <= 10'd0; adrop <= afetch;
									end
									3'd3:
									begin
										dstate <= S_STANDBY; cd_st <= CD_NOINFO;
										cd_start <= 20'd150; cd_cur <= 20'd150; cd_next <= 20'd150;
										afull <= 2'b00; aplay <= 1'b0; apos <= 10'd0; adrop <= afetch;
									end
									3'd4: dstate <= S_PAUSE;
									default: ;
								endcase
								fin(1'b0);
							end
						8'h22:   // scan: taken, nothing done (as Flycast)
							if (ready) fin(1'b0);
							else begin sns_key <= 4'd2; sns_asc <= 8'h3A; fin(1'b1); end
						8'h40:   // subcode: format 0 (100 bytes) or the Q channel (14)
							if (pkt[1][3:0] == 4'd0) din(8'hC0, 12'(lc0), sns_chk, 10'd0);
							else din(8'h40, 12'(l40), sns_chk, 10'd0);
						8'h31:
							if (ready) begin sns_key <= 4'd5; sns_asc <= 8'h20; fin(1'b1); end
							else begin sns_key <= 4'd2; sns_asc <= 8'h3A; fin(1'b1); end
						default:
						begin
							sns_key <= 4'd5; sns_asc <= 8'h20;  // illegal request: unsupported command
							fin(1'b1);
						end
					endcase
			end
		end
		if (rst)
		begin
			gst <= G_CMD;
			status <= 8'h00;                    // not ready yet (the spin-up)
			busy <= 1'b1; spin <= 27'd0; after_rst <= 1'b1; has_disc <= 1'b0; dstate <= S_PAUSE; disc_start <= disc_in;
			error <= 8'h00; ireason <= 8'h00; seccnt <= 8'h00; features <= 8'h00; drvsel <= 8'h00;
			bytecnt <= 16'd0; pk <= 3'd0; dcmd <= 8'h00; dpos <= 12'd0; dend <= 12'd0; dbase <= 10'd0; dw <= 3'd0; ex <= 3'd0;
			sns_key <= 4'd2; sns_asc <= 8'h04; rs_key <= 4'd0; rs_asc <= 8'h00;   // not ready, becoming ready
			irq <= 1'b0; r_ack <= 1'b0; rq_q <= 1'b0; gd_done <= 1'b0;
			rd_left <= '0; rd_fad <= '0; cur_fad <= '0; buf_full <= 1'b0; fetch <= 1'b0; sec_rd <= 1'b0;
			sec_lba <= '0; sec_cnt <= 6'd3; dma_on <= 1'b0; dma_w <= 8'd0; dph <= 2'd0; m_we <= 1'b0;
			cd_st <= CD_NOINFO; cd_start <= 20'd150; cd_cur <= 20'd150; cd_next <= 20'd150; cd_end <= 20'd150;
			cd_rep <= 4'd0; cd_more <= 1'b0; afull <= 2'b00; aplay <= 1'b0; afetch <= 1'b0; afh <= 1'b0; apos <= 10'd0;
			adrop <= 1'b0; cd_l <= 16'sd0; cd_r <= 16'sd0;
		end
	end

`ifdef DC_GDDBG
	// (simulation) what the drive does: commands, DMAs, and its state every 4M clocks
	logic [21:0] dbg_n;
	always_ff @(posedge clk)
	begin
		dbg_n <= dbg_n + 22'd1;
		if (dbg_n == 22'd0)
			$display("gdrom: gst %0d rd_left %0d rd_fad %0d dma_on %0d dma_left %0d dma_w %0d dph %0d buf_full %0d fetch %0d sec_rd %0d m_we %0d m_busy %0d",
				gst, rd_left, rd_fad, dma_on, dma_left, dma_w, dph, buf_full, fetch, sec_rd, m_we, m_busy);
		if (gd_start) $display("gdrom: DMA a %08h, %0d bytes", gdstar, gdlen);
		if (gd_done) $display("gdrom: DMA hecho");
		if (r_req && !rq_q && r_we && r_addr == 8'h9C) $display("gdrom: ATA %02h (estado %02h, sentido %0h/%02h)", r_wdata[7:0], status, sns_key, sns_asc);
		if (r_req && !rq_q && r_we && r_addr == 8'h18) $display("gdrom: control %02h", r_wdata[7:0]);
		if (disc_in != disc_q) $display("gdrom: disco %0d (gira)", disc_in);
		if (busy && spin == 27'(BUSY_CLKS - 1)) $display("gdrom: giro hecho, disco %0d, estado %0d", disc_in, (disc_in && disc_start) ? S_STANDBY : S_PAUSE);
		if (gst == G_EXE && ex == 3'd1) $display("gdrom: SPI corre %02h %02h, listo %0d, sentido %0h/%02h", pkt[0], pkt[1], ready, sns_key, sns_asc);
		if (r_req && !rq_q && r_we && r_addr == 8'h80 && gst == G_PKT && pk == 3'd5)
			$display("gdrom: SPI %02h %02h %02h %02h %02h .. %02h %02h %02h", pkt[0], pkt[1], pkt[2], pkt[3], pkt[4], pkt[8], pkt[9], r_wdata[7:0]);
	end
`endif
	assign m_addr = MAIN_BASE + {5'd0, dma_dst[23:3]};
	assign m_burst = 8'd1;
	assign m_be = 8'hFF;
endmodule
`default_nettype wire
