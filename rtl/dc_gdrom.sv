// dc_gdrom.sv: the Dreamcast's GD-ROM drive as the SH-4 sees it on G1 (0x005F7000-0x005F70FF, aw_bus device 1), with
// or without a disc: its ATA registers, Sega's packet commands (SPI) and the G1 DMA of the sectors it reads. Written
// from the drive's documented behaviour, checked against what Flycast's gdromv3.cpp does (no code taken from it). The
// disc itself is the HPS's (hps/dc_disc.cpp): it sends the disc information block once (the TOC and session answers,
// the disc's format) and reads sectors on request, 2048 bytes at a time by FAD (hps_io's block interface).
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
// session, 70 security check (no data), 71 security data, 30 read (data sectors of 2048 bytes, by PIO or by DMA); 20,
// 21, 22, 31 and 40 (CD audio, its position) end with sense 5 / 0x20 for now; with no disc the reads end with 2 / 0x3A.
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
// state 1 (pause) with a disc or 7 (no disc), and the sense 6 / 0x29 (power-on reset). The BIOS plays its boot
// animation and music while the drive is busy; with the drive ready and empty at once it skipped both (the first board
// test: the logo complete at once, no music). Flycast does the same (imgread/common.cpp initDrive and
// discSwapCallback, a second at the SH-4's 200 MHz). A disc put in or taken out later spins the drive up again, with
// the sense 6 / 0x28 (medium changed) after.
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

	// the disc (the HPS): its information block (hps/dc_disc.h), and sectors by FAD (hps_io's block interface)
	input  logic        disc_in,
	input  logic        info_we,
	input  logic [9:0]  info_addr,
	input  logic [7:0]  info_data,
	output logic [31:0] sec_lba,
	output logic        sec_rd,
	input  logic        sec_ack,
	input  logic [10:0] sec_baddr,
	input  logic [7:0]  sec_bdata,
	input  logic        sec_bwr,

	// the G1 DMA (holly_sb) and its memory master
	input  logic        gd_start,
	input  logic [31:0] gdstar,
	input  logic [31:0] gdlen,
	output logic        gd_done,
	output logic        m_we,
	output logic [25:0] m_addr,
	output logic [7:0]  m_burst,
	output logic [63:0] m_wdata,
	output logic [7:0]  m_be,
	input  logic        m_busy
);
	typedef enum logic [2:0] { G_CMD, G_PKT, G_DIN, G_DOUT, G_RD, G_DMA } gst_t;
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
	logic [1:0]  dw;                    // a data register read waits for the memories (two clocks)

	localparam logic [3:0] S_PAUSE = 4'd1, S_NODISC = 4'd7;
	logic        busy;                  // spinning up
	logic [26:0] spin;
	logic        after_rst;             // the spin-up after a reset (not after a disc change)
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
	bram_be #(.W(64), .D(256)) u_sec (.clk, .we(sec_bwr), .wa(sec_baddr[10:3]), .be(8'd1 << sec_baddr[2:0]),
		.wd({8{sec_bdata}}), .ra(sec_ra), .rq(sec_q));

	// a read (SPI 30): the next sector and how many are left; the buffer holds one sector
	logic [23:0] rd_fad, rd_left, cur_fad;
	logic        buf_full, fetch;
	logic [7:0]  dma_w;                 // the DMA's next word in the buffer
	logic        dma_on;
	logic [23:0] dma_dst;               // main RAM, byte address
	logic [24:0] dma_left;              // bytes
	logic [1:0]  dph;                   // the DMA's word: 0 address the buffer, 1 its data comes, 2 written

	// the response bytes (i: from the start of the command's data); st: the drive's state
	function automatic logic [7:0] rbyte(input logic [7:0] c, input logic [10:0] i, input logic [3:0] key,
	                                     input logic [7:0] asc, input logic [7:0] st, input logic [23:0] fad);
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
					4'd1: b = {st[7:4], 4'd0};
					4'd2: b = 8'h41;
					4'd3: b = (fad >= 24'd45150) ? 8'd3 : 8'd1;
					4'd4: b = 8'h01;
					4'd5: b = fad[23:16];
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
			8'h71:  // security data: records 00 03 byte for the 43 bytes, then zeros
				if (i < 11'd129)
				begin
					logic [5:0] n;
					logic [1:0] r;
					n = 6'(i / 11'd3); r = 2'(i % 11'd3);
					if (r == 2'd1) b = 8'h03;
					else if (r == 2'd2)
						case (n)
							6'd0: b = 8'h1F;
							6'd1: b = "T"; 6'd2: b = "-";
							6'd3, 6'd4, 6'd5, 6'd6, 6'd7, 6'd8, 6'd9: b = "0";
							6'd10, 6'd15, 6'd31, 6'd42: b = " ";
							6'd11, 6'd24, 6'd26, 6'd27, 6'd32: b = "S";
							6'd12, 6'd16, 6'd19, 6'd25, 6'd28, 6'd33: b = "E";
							6'd13, 6'd29, 6'd34: b = "G";
							6'd14, 6'd30, 6'd35, 6'd37, 6'd39, 6'd41: b = "A";
							6'd17, 6'd40: b = "N";
							6'd18, 6'd38: b = "T";
							6'd20, 6'd22: b = "R";
							6'd21: b = "P";
							6'd23: b = "I";
							6'd36: b = "K";
							default: b = 8'h00;
						endcase
				end
			8'hF4: b = 8'hFF;                   // the TOC with no disc
			8'hF5: if (i == 11'd0) b = {4'd0, st[3:0]};   // the session with no disc
			default: b = 8'h00;
		endcase
		return b;
	endfunction

	// the data register's word: from the information block (TOC, session), the sector, or the bytes above
	wire [11:0] roff = dpos + (((dcmd == 8'h10) || (dcmd == 8'h11) || (dcmd == 8'h13)) ? 12'(pkt[2]) : 12'd0);
	wire [7:0]  rd_lo_c = rbyte(dcmd, roff[10:0], rs_key, rs_asc, drv_st, cur_fad);
	wire [7:0]  rd_hi_c = rbyte(dcmd, 11'(roff + 12'd1), rs_key, rs_asc, drv_st, cur_fad);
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
	wire [10:0] alloc = 11'({pkt[3], pkt[4]} > 16'd408 ? 16'd408 : {pkt[3], pkt[4]});
	wire        ready = has_disc && !busy;

	always_ff @(posedge clk)
	begin
		gd_done <= 1'b0;
		// the spin-up: when it ends, the drive reports the disc (or none), the sense: power-on reset or medium changed
		disc_q <= disc_in;
		if (busy)
		begin
			spin <= spin + 27'd1;
			if (spin == 27'(BUSY_CLKS - 1))
			begin
				busy <= 1'b0; has_disc <= disc_in; dstate <= S_PAUSE;
				sns_key <= 4'd6; sns_asc <= after_rst ? 8'h29 : 8'h28; after_rst <= 1'b0;
			end
		end
		else if (disc_in != disc_q)
		begin
			busy <= 1'b1; spin <= 27'd0; sns_key <= 4'd2; sns_asc <= 8'h04; has_disc <= 1'b0; rd_left <= '0;
		end

		// a sector from the HPS: asked while the buffer is free and a read has sectors left; in when its ack falls
		if (!fetch && !buf_full && rd_left != 24'd0 && ready && (gst == G_RD || gst == G_DMA))
		begin
			fetch <= 1'b1; sec_lba <= {8'd0, rd_fad}; sec_rd <= 1'b1;
		end
		if (sec_ack) sec_rd <= 1'b0;
		if (fetch && !sec_rd && !sec_ack)
		begin
			fetch <= 1'b0; buf_full <= 1'b1; cur_fad <= rd_fad;
			rd_fad <= rd_fad + 24'd1; rd_left <= rd_left - 24'd1;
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
						dma_dst <= dma_dst + 24'd8; dma_left <= dma_left - 25'd8; dma_w <= dma_w + 8'd1;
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
		// a register access: one each request (held until the ack); a data register read waits two clocks
		if (dw != 2'd0)
		begin
			dw <= dw - 2'd1;
			if (dw == 2'd1)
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
			if (!r_we && r_addr == 8'h80 && gst == G_DIN) dw <= 2'd2;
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
								// the SPI command (its bytes 0 to 9 already in, byte 10 in this word's low half)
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
										if (ready) din(8'h15, 12'(pkt[4]), sns_chk, 10'h330 + 10'(pkt[2]) * 10'd6);
										else din(8'hF5, 12'(pkt[4]), sns_chk, 10'd0);   // no disc: the state, zeros
									8'h71:
										if (ready) begin din(8'h71, 12'd1012, 1'b0, 10'd0); dstate <= S_PAUSE; end
										else begin sns_key <= 4'd2; sns_asc <= 8'h3A; fin(1'b1); end
									8'h30:
										if (ready)
										begin
											// FAD (or MSF when bit 0 of byte 1), count in bytes 8..10
											rd_fad <= pkt[1][0] ? 24'(pkt[2]) * 24'd4500 + 24'(pkt[3]) * 24'd75 + 24'(pkt[4])
											                    : {pkt[2], pkt[3], pkt[4]};
											rd_left <= {pkt[8], pkt[9], r_wdata[7:0]};
											buf_full <= 1'b0; dma_w <= 8'd0;
											status <= 8'h80;                 // BSY while the drive reads
											gst <= features[0] ? G_DMA : G_RD;
											if ({pkt[8], pkt[9], r_wdata[7:0]} == 24'd0) fin(1'b0);
										end
										else begin sns_key <= 4'd2; sns_asc <= 8'h3A; fin(1'b1); end
									8'h31, 8'h20, 8'h21, 8'h22:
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
		if (rst)
		begin
			gst <= G_CMD;
			status <= 8'h00;                    // not ready yet (the spin-up)
			busy <= 1'b1; spin <= 27'd0; after_rst <= 1'b1; has_disc <= 1'b0; dstate <= S_PAUSE;
			error <= 8'h00; ireason <= 8'h00; seccnt <= 8'h00; features <= 8'h00; drvsel <= 8'h00;
			bytecnt <= 16'd0; pk <= 3'd0; dcmd <= 8'h00; dpos <= 12'd0; dend <= 12'd0; dbase <= 10'd0; dw <= 2'd0;
			sns_key <= 4'd2; sns_asc <= 8'h04; rs_key <= 4'd0; rs_asc <= 8'h00;   // not ready, becoming ready
			irq <= 1'b0; r_ack <= 1'b0; rq_q <= 1'b0; gd_done <= 1'b0;
			rd_left <= '0; rd_fad <= '0; cur_fad <= '0; buf_full <= 1'b0; fetch <= 1'b0; sec_rd <= 1'b0;
			sec_lba <= '0; dma_on <= 1'b0; dma_w <= 8'd0; dph <= 2'd0; m_we <= 1'b0;
		end
	end

	assign m_addr = MAIN_BASE + {5'd0, dma_dst[23:3]};
	assign m_burst = 8'd1;
	assign m_be = 8'hFF;
endmodule
`default_nettype wire
