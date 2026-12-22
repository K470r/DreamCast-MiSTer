// dc_rtc.sv: the Dreamcast's clock from MiSTer's. Main_MiSTer sends the local time to the core (hps_io's RTC, the
// MSM6242B layout: BCD seconds, minutes, hours, day, month, year of the century, weekday; bit 64 toggles with each
// send). The first time that comes after power-up is turned into the AICA RTC's count, seconds since 1950-01-01, and
// handed over once (ld): the BIOS then finds the clock set and does not ask for the date. Later sends are not taken,
// so a time the user sets in the BIOS keeps counting from there.
//
// Years 2000 to 2099: from 1950 every fourth year is a leap year all the way (2000 is one).
`default_nettype none
module dc_rtc (
	input  logic        clk,
	input  logic [64:0] rtc,            // hps_io's RTC
	output logic        ld,             // a pulse: secs is the time to load
	output logic [31:0] secs
);
	function automatic logic [6:0] bcd(input logic [7:0] b);
		return 7'(b[7:4]) * 7'd10 + 7'(b[3:0]);
	endfunction

	logic        tog_q = 1'b0, armed = 1'b0, done = 1'b0;
	logic [2:0]  ph = 3'd0;
	logic [6:0]  yy, mo, dd, hh, mi, ss;
	logic [15:0] days;
	logic [16:0] sod;                   // the seconds of the day
	logic [15:0] mdays;                 // the days before the month (not a leap year)

	always_comb
		case (mo)
			7'd1:  mdays = 16'd0;   7'd2:  mdays = 16'd31;  7'd3:  mdays = 16'd59;  7'd4:  mdays = 16'd90;
			7'd5:  mdays = 16'd120; 7'd6:  mdays = 16'd151; 7'd7:  mdays = 16'd181; 7'd8:  mdays = 16'd212;
			7'd9:  mdays = 16'd243; 7'd10: mdays = 16'd273; 7'd11: mdays = 16'd304; default: mdays = 16'd334;
		endcase

	always_ff @(posedge clk)
	begin
		ld <= 1'b0;
		tog_q <= rtc[64];
		// the first send (a change of bit 64) after power-up
		if (rtc[64] != tog_q && !armed && !done) armed <= 1'b1;
		case (ph)
			3'd0:
				if (armed)
				begin
					ss <= bcd(rtc[7:0]); mi <= bcd(rtc[15:8]); hh <= bcd(rtc[23:16]);
					dd <= bcd(rtc[31:24]); mo <= bcd(rtc[39:32]); yy <= bcd(rtc[47:40]);
					ph <= 3'd1;
				end
			3'd1:
			begin
				// days from 1950-01-01 to the start of the year 2000 + yy: 365 a year and a leap day every four years
				// (1952 ... (1999 + yy)): 12 before 2000, then (yy + 3) / 4
				days <= 16'd18262 + 16'(yy) * 16'd365 + 16'((yy + 7'd3) >> 2);
				sod <= 17'(hh) * 17'd3600 + 17'(mi) * 17'd60 + 17'(ss);
				ph <= 3'd2;
			end
			3'd2:
			begin
				days <= days + mdays + 16'(dd) - 16'd1 + ((mo > 7'd2 && yy[1:0] == 2'd0) ? 16'd1 : 16'd0);
				ph <= 3'd3;
			end
			3'd3:
			begin
				secs <= 32'(days) * 32'd86400 + 32'(sod);
				ph <= 3'd4;
			end
			3'd4:
			begin
				ld <= 1'b1; done <= 1'b1; armed <= 1'b0;
				ph <= 3'd0;
			end
			default: ph <= 3'd0;
		endcase
	end
endmodule
`default_nettype wire
