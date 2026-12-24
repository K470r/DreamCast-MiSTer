// dc_flash_time.sv: puts MiSTer's time into the flash's system settings as the flash is loaded, so that the BIOS
// finds them in agreement with its clock and goes straight to its menu.
//
// The BIOS keeps the time last set in the flash's user partition (0x1C000-0x1FFFF, blocks of 64 bytes): the system
// settings block (id 5) holds it at bytes 2-5 (seconds since 1950, the low half first), with a CRC-16 (polynomial
// 0x1021, start 0xFFFF, inverted) of bytes 0-61 at bytes 62-63. Unless that time agrees with the AICA's clock it asks
// for the date (docs/dreamcast.md: with the owner's flash, its time from 1998, or one 30 days old, it asks; with the
// clock's own time it shows the menu). As boot1.rom streams in, the last block with id 5 and a good CRC is noted
// (its place, time and CRC); once the flash has come and dc_rtc.sv has the time, its four time bytes and two CRC
// bytes are written again through the loader. The new CRC needs no second read: the CRC is linear, so the old CRC
// changes by the CRC (start 0, not inverted) of a block holding only the time's change.
//
// This is not what a console does (there only the BIOS writes the flash): the OSD's "MiSTer time to flash" turns
// it on (en), off by default; the faithful way is the flash saved to the SD card (dc_flash_sd.sv), the date set once.
// ready is low only while a patch is still to come (a block found, no time yet, at most about 1.6 s after the
// flash): the machine is held meanwhile. The option is taken as the flash loads (en_q): turned on or off later it
// changes nothing until the next load (2026-12-24: on the first board test, turning it on with the BIOS in its menu
// froze the OSD for good: the patch's six bytes went to the loader while the machine ran, where its port is not
// served, and the loader's wait held hps_io). Each load of the flash (boot1.rom, then boot1.vhd if there is one) is
// looked at afresh; the time is dc_rtc.sv's, taken once per power-up.
`default_nettype none
module dc_flash_time #(parameter int TMO_W = 27) (
	input  logic        clk,
	input  logic        en,             // the OSD's option
	input  logic        flash_dl,       // boot1.rom is being loaded
	input  logic        wr,             // hps_io's byte (ioctl_wr) ...
	input  logic [16:0] addr,           // ... its place in the flash
	input  logic [7:0]  din,
	input  logic        rtc_ld,         // dc_rtc.sv: the time, once
	input  logic [31:0] rtc_secs,
	output logic        pw,             // a byte to write into the flash's copy ...
	output logic [16:0] pw_addr,
	output logic [7:0]  pw_data,
	input  logic        pw_ack,         // ... taken by the loader
	output logic        ready
);
	function automatic logic [15:0] crc_byte(input logic [15:0] c, input logic [7:0] b);
		logic [15:0] n;
		n = c ^ {b, 8'h00};
		for (int k = 0; k < 8; k++) n = n[15] ? {n[14:0], 1'b0} ^ 16'h1021 : {n[14:0], 1'b0};
		return n;
	endfunction

	wire         in_user = addr[16:14] == 3'b111;
	wire  [5:0]  bo = addr[5:0];

	// the block streaming in
	logic [15:0] c;                     // its CRC so far
	logic [15:0] b_id;
	logic [31:0] b_time;
	logic [7:0]  b_crc_lo;
	// the last good settings block
	logic        found = 1'b0;
	logic [7:0]  f_blk;
	logic [31:0] f_time;
	logic [15:0] f_crc;
	// the time
	logic        have = 1'b0;
	logic [31:0] t;
	// the patch
	logic        done = 1'b0, busy = 1'b0, dl_seen = 1'b0;
	logic        en_q = 1'b0;           // the option, as the flash loaded
	logic [5:0]  k;                     // the delta block's byte (0-61), then the byte written (0-5)
	logic        wph = 1'b0;            // writing
	logic [15:0] dc;                    // the delta's CRC
	logic [TMO_W-1:0] tmo = '0;            // after the flash: the wait for the time

	wire  [31:0] dt = f_time ^ t;
	wire  [7:0]  db = (k == 6'd2) ? dt[7:0] : (k == 6'd3) ? dt[15:8] : (k == 6'd4) ? dt[23:16] : (k == 6'd5) ? dt[31:24] : 8'h00;
	wire  [15:0] ncrc = f_crc ^ dc;

	always_comb
	begin
		pw_addr = {3'b111, f_blk, 6'd2};
		pw_data = t[7:0];
		case (k[2:0])
			3'd0: begin pw_addr[5:0] = 6'd2;  pw_data = t[7:0];   end
			3'd1: begin pw_addr[5:0] = 6'd3;  pw_data = t[15:8];  end
			3'd2: begin pw_addr[5:0] = 6'd4;  pw_data = t[23:16]; end
			3'd3: begin pw_addr[5:0] = 6'd5;  pw_data = t[31:24]; end
			3'd4: begin pw_addr[5:0] = 6'd62; pw_data = ncrc[7:0];  end
			default: begin pw_addr[5:0] = 6'd63; pw_data = ncrc[15:8]; end
		endcase
	end
	assign pw = wph;
	assign ready = !en_q || done || !found || flash_dl || (tmo == '1);
	logic        fdl_d = 1'b0;

	always_ff @(posedge clk)
	begin
		if (flash_dl) en_q <= en;
		if (rtc_ld && !have) begin have <= 1'b1; t <= rtc_secs; end

		// the flash streaming in (a new load starts afresh)
		fdl_d <= flash_dl;
		if (flash_dl && !fdl_d) begin found <= 1'b0; done <= 1'b0; end
		if (flash_dl) begin dl_seen <= 1'b1; tmo <= '0; end
		if (flash_dl && wr && in_user)
		begin
			if (bo < 6'd62) c <= crc_byte((bo == 6'd0) ? 16'hFFFF : c, din);   // the CRC covers bytes 0-61
			case (bo)
				6'd0:  b_id[7:0]   <= din;
				6'd1:  b_id[15:8]  <= din;
				6'd2:  b_time[7:0]   <= din;
				6'd3:  b_time[15:8]  <= din;
				6'd4:  b_time[23:16] <= din;
				6'd5:  b_time[31:24] <= din;
				6'd62: b_crc_lo <= din;
				6'd63:
					if (b_id == 16'd5 && {din, b_crc_lo} == ~c)
					begin
						found <= 1'b1; f_blk <= addr[13:6]; f_time <= b_time; f_crc <= {din, b_crc_lo};
					end
				default: ;
			endcase
		end

		// after the flash: the wait, then the delta's CRC (62 bytes, one a clock), then the six bytes
		if (!flash_dl && dl_seen && found && !done && tmo != '1) tmo <= tmo + 1'b1;
		if (en_q && !flash_dl && found && have && !done && !busy && !wph)
		begin
			busy <= 1'b1; k <= 6'd0; dc <= 16'h0000;
		end
		if (busy)
		begin
			dc <= crc_byte(dc, db);
			k <= k + 6'd1;
			if (k == 6'd61) begin busy <= 1'b0; wph <= 1'b1; k <= 6'd0; end
		end
		if (wph && pw_ack)
		begin
			k <= k + 6'd1;
			if (k == 6'd5) begin wph <= 1'b0; done <= 1'b1; end
		end
	end
endmodule
`default_nettype wire
