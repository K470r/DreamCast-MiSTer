// dc_gdrom.sv: the Dreamcast's GD-ROM drive as the SH-4 sees it on G1 (0x005F7000-0x005F70FF, aw_bus device 1), for
// now with no disc in it: enough of its ATA registers and of Sega's packet commands (SPI) for the BIOS to find an
// empty drive and go on to its menu. Written from the drive's documented behaviour, checked against what Flycast's
// gdromv3.cpp does (no code taken from it).
//
// Registers (byte addresses in the block; each read is the register in the low bits):
//   0x18 alternate status (read) / device control (write, ignored)
//   0x80 data (16 bits)
//   0x84 error (read) / features (write)
//   0x88 interrupt reason (read) / sector count (write)
//   0x8C sector number (read: the drive's state, 7 = no disc, in bits 3:0; the disc's format in 7:4)
//   0x90, 0x94 byte count, low and high
//   0x98 drive select
//   0x9C status (read: clears the interrupt) / command (write)
// Status: 7 BSY, 6 DRDY, 5 DF, 4 DSC, 3 DRQ, 0 CHECK. Interrupt reason: 1 IO, 0 CoD.
//
// ATA commands: A0 packet (then 12 bytes of an SPI command through the data register), A1 identify (80 bytes),
// EF set features, 08 soft reset, 90 diagnostics, EC identify (aborted, the ATAPI signature), anything else aborted.
// SPI commands: 00 test unit, 10 status, 11 mode, 12 set mode (its bytes taken and dropped), 13 sense, 14 TOC (all
// FF: no tracks), 15 session, 70 (no data); the rest (reading, playing, 71) end with sense 5 / 0x20 (no disc yet: 2 /
// 0x3A for the reads). A command with data sets the byte count, DRQ and IO and interrupts; the last word read
// ends it: status DRDY, IO and CoD, and a second interrupt.
//
// The G1 DMA (SB_GDST): with no disc nothing is sent; a transfer the software starts anyway ends at once (gd_done).
//
// After a reset the drive is busy for BUSY_CLKS (one second), as a drive spinning up after power-on, then empty
// (2026-12-24): the state reads 0 (busy) and the status 0x00 (not even DRDY), the sense 2 / 0x04 (not ready, becoming
// ready); then the state 7 (no disc) and the sense 6 / 0x29 (power-on reset). The BIOS plays its boot animation and
// music while the drive is busy; with the drive ready and empty at once it skipped both (the first board test: the
// logo complete at once, no music). Flycast does the same (imgread/common.cpp initDrive and discSwapCallback, a second
// at the SH-4's 200 MHz): with the owner's BIOS and flash and no disc it reads the status 0x00 and the state 0 at
// about 0.08 s, sets its features (EF) and plays the animation for about 8 s.
`default_nettype none
module dc_gdrom #(parameter int BUSY_CLKS = 81_000_000) (
	input  logic        clk,
	input  logic        rst,

	input  logic        r_req,
	input  logic        r_we,
	input  logic [7:0]  r_addr,
	input  logic [15:0] r_wdata,
	output logic        r_ack,
	output logic [31:0] r_rdata,

	output logic        irq,            // Holly's ISTEXT bit 0, a level: until the status register is read

	input  logic        gd_start,       // the G1 DMA (holly_sb)
	output logic        gd_done
);
	typedef enum logic [2:0] { G_CMD, G_PKT, G_DIN, G_DOUT } gst_t;
	gst_t        gst;
	logic [7:0]  status, error, ireason, seccnt, features, drvsel;
	logic [15:0] bytecnt;
	logic [7:0]  pkt [0:11];
	logic [2:0]  pk;                    // packet words taken
	logic [7:0]  dcmd;                  // the data's source: an SPI command, or A1 for identify
	logic [8:0]  dpos, dend;            // the next byte, the end
	logic [3:0]  sns_key;
	logic [7:0]  sns_asc;
	logic [3:0]  rs_key;                // the sense as REQ_ERROR answers it (taken when it comes)
	logic [7:0]  rs_asc;
	logic        rq_q;
	logic        ack_q;

	localparam logic [7:0] ST_NODISC = 8'h07;   // sector number: no disc, format 0
	logic        busy;                  // spinning up after a reset
	logic [26:0] spin;
	wire  [7:0]  drv_st = busy ? 8'h00 : ST_NODISC;   // the drive's state: busy (0), then no disc

	// the response bytes (i: from the start of the command's data)
	function automatic logic [7:0] rbyte(input logic [7:0] c, input logic [8:0] i, input logic [3:0] key,
	                                     input logic [7:0] asc, input logic [7:0] st);
		logic [7:0] b;
		b = 8'h00;
		case (c)
			8'hA1:  // identify: the drive's name and firmware
				if (i == 9'd0 || i == 9'd1 || i == 9'd2) b = 8'h20;
				else if (i >= 9'd16 && i < 9'd32) b = (i == 9'd16) ? "S" : (i == 9'd17) ? "E" : 8'h20;
				else if (i >= 9'd32 && i < 9'd48)
					case (i[3:0])
						4'd0: b = "C"; 4'd1: b = "D"; 4'd2: b = "-"; 4'd3: b = "R"; 4'd4: b = "O"; 4'd5: b = "M";
						4'd6: b = " "; 4'd7: b = "D"; 4'd8: b = "R"; 4'd9: b = "I"; 4'd10: b = "V"; 4'd11: b = "E";
						default: b = 8'h20;
					endcase
				else if (i == 9'd48) b = "6";
				else if (i == 9'd49) b = ".";
				else if (i == 9'd50) b = "4";
				else if (i == 9'd51) b = "3";
			8'h10:  // status: the drive's state, index 1
				if (i == 9'd0) b = st;
				else if (i == 9'd4) b = 8'h01;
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
			8'h14: b = 8'hFF;                   // the TOC: no tracks
			8'h15: if (i == 9'd0) b = st;  // session
			default: b = 8'h00;
		endcase
		return b;
	endfunction

	wire [8:0] rpos = dpos + {1'b0, (dcmd == 8'hA1) ? 8'd0 : pkt[2]};   // an SPI command's data from its offset
	wire [7:0] rd_lo = rbyte(dcmd, rpos, rs_key, rs_asc, drv_st);
	wire [7:0] rd_hi = rbyte(dcmd, rpos + 9'd1, rs_key, rs_asc, drv_st);

	// a command with data: n bytes from source c
	// (chk: the status's CHECK bit from here on)
	task automatic din(input logic [7:0] c, input logic [8:0] n, input logic chk);
		dcmd <= c;
		dpos <= 9'd0;
		dend <= n;
		if (n == 9'd0) fin(chk);
		else
		begin
			bytecnt <= {7'd0, n};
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
	wire sns_chk = (sns_key != 4'd0) && (sns_key != 4'hB);

	always_ff @(posedge clk)
	begin
		gd_done <= gd_start;
		// the spin-up: when it ends, the drive reports itself empty (the sense: power-on reset)
		if (busy)
		begin
			spin <= spin + 27'd1;
			if (spin == 27'(BUSY_CLKS - 1)) begin busy <= 1'b0; sns_key <= 4'd6; sns_asc <= 8'h29; end
		end
		rq_q <= r_req;
		r_ack <= 1'b0;
		// a register access: one each request (held until the ack)
		if (r_req && !rq_q)
		begin
			r_ack <= 1'b1;
			r_rdata <= 32'd0;
			if (!r_we)
				case (r_addr)
					8'h18: r_rdata <= {24'd0, status};
					8'h80:
						if (gst == G_DIN)
						begin
							r_rdata <= {16'd0, rd_hi, rd_lo};
							dpos <= dpos + 9'd2;
							bytecnt <= bytecnt - 16'd2;
							if (dpos + 9'd2 >= dend) fin(status[0]);
						end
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
								// the SPI command (its bytes 0, 2 and 4 already in, but for the last word's)
								case (pkt[0])
									8'h00, 8'h70: fin(1'b0);
									8'h10: din(8'h10, 9'(pkt[4]), sns_chk);
									8'h11: din(8'h11, 9'(pkt[4]), sns_chk);
									8'h12:
									begin
										// set mode: its bytes come in, then the end
										dpos <= 9'd0;
										dend <= 9'(pkt[4]);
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
										din(8'h13, 9'(pkt[4]), 1'b0);
										rs_key <= sns_key; rs_asc <= sns_asc; sns_key <= 4'd0; sns_asc <= 8'h00;
									end
									8'h14: din(8'h14, ({pkt[3], pkt[4]} > 16'd408) ? 9'd408 : 9'({pkt[3], pkt[4]}), sns_chk);
									8'h15: din(8'h15, 9'(pkt[4]), sns_chk);
									8'h30, 8'h31, 8'h20, 8'h21, 8'h22:
									begin
										sns_key <= 4'd2; sns_asc <= 8'h3A;  // not ready: no disc
										fin(1'b1);
									end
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
							dpos <= dpos + 9'd2;
							if (dpos + 9'd2 >= dend) fin(status[0]);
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
								8'hA1: din(8'hA1, 9'd80, sns_chk && sns_key != 4'd6);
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
			busy <= 1'b1; spin <= 27'd0;
			error <= 8'h00; ireason <= 8'h00; seccnt <= 8'h00; features <= 8'h00; drvsel <= 8'h00;
			bytecnt <= 16'd0; pk <= 3'd0; dcmd <= 8'h00; dpos <= 9'd0; dend <= 9'd0;
			sns_key <= 4'd2; sns_asc <= 8'h04; rs_key <= 4'd0; rs_asc <= 8'h00;   // not ready, becoming ready
			irq <= 1'b0; r_ack <= 1'b0; rq_q <= 1'b0; gd_done <= 1'b0;
		end
	end
endmodule
`default_nettype wire
