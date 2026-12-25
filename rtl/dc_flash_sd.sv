// dc_flash_sd.sv: the flash kept on the SD card, as a console keeps its own: games/Dreamcast/boot1.vhd (a copy of the
// owner's 128 KB flash dump, made once), which Main_MiSTer mounts as image 1 when the core starts. What the BIOS
// writes into the flash (the date, the language, the sound, games' settings) is written back into that file, so the
// next power-up starts from it, as a Dreamcast's flash keeps it. Without the file the flash comes from boot1.rom and
// nothing is saved.
//   - the mount: the image's 256 sectors (512 bytes each) read one by one into a sector buffer, then each byte into
//     the flash's copy in DDR3 through aw_nvram.sv's download side (dl/wr, waiting while stall), the machine held. It
//     replaces what boot1.rom put there.
//   - the saving: each write into the flash's copy (aw_sys: sram_wr, sram_wa the 64-bit word) marks its group of 8
//     sectors (4 KB). When the OSD opens, or 2^28 clocks (3.3 s) after the last write, each marked group's sectors are
//     read back through aw_nvram.sv's upload side (ul, the byte there when !stall) into the buffer and written to the
//     image, one by one. A group's mark is cleared as its first sector's reading starts: a write in between marks it
//     again. sram_wr and sram_wa come in through a register (wr_q,
//     wa_q) and the mark is the block's last word, so it wins over that clear: in da20a06's build (seed 4) the 81 MHz
//     clock's worst paths ran from the PVR's requests through the arbiter and aw_bus into sram_wr and the 256 marks.
//     Which sector is marked comes two clocks after its mark (any_dirty, first_dirty: registered, below).
// hold: the machine is held while the image loads, and from the end of the flash's download (boot1.rom) for up to 2^25
// clocks (0.4 s) while the mount may still come (Main_MiSTer mounts the image right after the ROMs).
`default_nettype none
module dc_flash_sd #(parameter int WAIT_W = 25, parameter int IDLE_W = 28) (
	input  logic        clk,
	input  logic        flash_dl,       // boot1.rom is being loaded
	input  logic        osd,            // the OSD is open (hps_io's OSD_STATUS)
	// hps_io's image 1
	input  logic        img_mounted,
	input  logic        img_readonly,
	input  logic [63:0] img_size,
	output logic [31:0] sd_lba,
	output logic        sd_rd,
	output logic        sd_wr,
	input  logic        sd_ack,
	input  logic [13:0] sd_buff_addr,
	input  logic  [7:0] sd_buff_dout,
	output logic  [7:0] sd_buff_din,
	input  logic        sd_buff_wr,
	// aw_nvram.sv
	output logic        nv_dl,
	output logic        nv_wr,
	output logic        nv_ul,
	output logic [16:0] nv_addr,
	output logic  [7:0] nv_wdata,
	input  logic  [7:0] nv_rdata,
	input  logic        nv_stall,
	// the flash's writes (aw_sys)
	input  logic        sram_wr,
	input  logic [13:0] sram_wa,
	// what the image's load looks like to dc_flash_time.sv (a byte at a time, as boot1.rom's)
	output logic        ld_on,
	output logic        ld_wr,
	output logic [16:0] ld_addr,
	output logic  [7:0] ld_din,
	output logic        hold
);
	// the sector buffer, one block RAM with a write and a read port, turned around between the two directions: while
	// the image loads hps_io writes it and this module reads it, while a sector is saved the other way round
	logic [7:0] buf_m [0:511];
	logic [8:0] ba;
	logic [7:0] bq;
	logic       bwe;
	logic [7:0] bwd;
	logic       loading = 1'b0;
	wire        b_we = loading ? (sd_buff_wr && sd_ack) : bwe;
	wire  [8:0] b_wa = loading ? sd_buff_addr[8:0] : ba;
	wire  [7:0] b_wd = loading ? sd_buff_dout : bwd;
	wire  [8:0] b_ra = loading ? ba : sd_buff_addr[8:0];
	always_ff @(posedge clk) begin
		if (b_we) buf_m[b_wa] <= b_wd;
		bq <= buf_m[b_ra];
	end
	assign sd_buff_din = bq;

	typedef enum logic [3:0] {S_IDLE, S_RD, S_RDACK, S_CP_A, S_CP_D, S_CP_W, S_FL_A, S_FL_D, S_WR, S_WRACK} st_t;
	st_t         st = S_IDLE;
	logic        mounted = 1'b0;        // an image is there to save to
	logic [7:0]  sec;                   // the sector being moved
	logic [9:0]  i;                     // its byte
	logic [31:0] dirty = '0;            // marks a group of 8 sectors (4 KB): the fit, 2026-12-24 (256 marks, one a
	                                    // sector, took about 1,400 ALUTs with their decoders and the choice)
	logic        any_dirty = 1'b0;      // (registered, below)
	logic [4:0]  first_dirty = '0;      // the first marked group
	logic [IDLE_W-1:0] idle = '0;
	logic        osd_d = 1'b0, save_req = 1'b0;
	logic [WAIT_W-1:0] mw = '0;         // the wait for the mount
	logic        mw_on = 1'b0, fdl_d = 1'b0;
	logic        ack_d = 1'b0;
	logic        wr_q = 1'b0;           // sram_wr, sram_wa's sector, a clock later
	logic [7:0]  wa_q = '0;

	// any marked group and the first, in two registered steps (two halves of 16, then the first half): in 8bf4eea's
	// build (seed 4) the 81 MHz clock's worst path ran from the (then 256) marks through their OR and the priority
	// encoder into the choice of the sector, its clear and i (+0.082 ns). Two clocks late is harmless: a group is chosen
	// at most once every few thousand clocks (its 4 KB in between), and marks are only set meanwhile, except by that
	// choice.
	// The lowest set bit of 16 by its isolation (x & -x, a carry chain) and ORs of it, not a chain of 16 choices: a loop
	// of ifs had come out 16 levels deep (Yosys, LUT6; 2026-12-24).
	function automatic logic [3:0] low16(input logic [15:0] x);
		logic [15:0] o;
		o = x & (~x + 16'd1);
		return {|(o & 16'hFF00), |(o & 16'hF0F0), |(o & 16'hCCCC), |(o & 16'hAAAA)};
	endfunction
	logic [1:0]  g_any;
	logic [3:0]  g_idx [0:1];
	always_ff @(posedge clk) begin
		for (int g = 0; g < 2; g++) begin
			g_any[g] <= |dirty[16 * g +: 16];
			g_idx[g] <= low16(dirty[16 * g +: 16]);
		end
		any_dirty <= |g_any;
		first_dirty <= g_any[0] ? {1'b0, g_idx[0]} : {1'b1, g_idx[1]};
	end

	assign hold = loading || mw_on;
	assign sd_lba = {24'd0, sec};
	assign nv_addr = {sec, i[8:0]};
	assign ld_on = loading;
	assign ld_addr = {sec, i[8:0]};
	assign ld_din = bq;

	always_ff @(posedge clk) begin
		ack_d <= sd_ack;
		osd_d <= osd;
		fdl_d <= flash_dl;
		nv_wr <= 1'b0;
		ld_wr <= 1'b0;
		bwe <= 1'b0;

		// the wait for the mount after boot1.rom
		if (fdl_d && !flash_dl && !mounted) begin mw_on <= 1'b1; mw <= '0; end
		if (mw_on) begin mw <= mw + 1'b1; if (&mw) mw_on <= 1'b0; end

		// the flash's writes mark their sectors; the saving waits for the OSD or a quiet while
		wr_q <= sram_wr;
		wa_q <= sram_wa[13:6];
		if (wr_q) idle <= '0;
		else if (any_dirty && !(&idle)) idle <= idle + 1'b1;
		if (mounted && any_dirty && ((osd && !osd_d) || (&idle))) save_req <= 1'b1;

		case (st)
			S_IDLE: begin
				nv_dl <= 1'b0; nv_ul <= 1'b0;
				if (img_mounted) begin
					if (img_size >= 64'd131072) begin
						mounted <= !img_readonly; loading <= 1'b1; mw_on <= 1'b0;
						sec <= 8'd0; dirty <= '0; save_req <= 1'b0; st <= S_RD;
					end
					else mounted <= 1'b0;
				end
				else if (save_req && mounted && any_dirty) begin
					save_req <= 1'b0; sec <= {first_dirty, 3'd0}; dirty[first_dirty] <= 1'b0; i <= 10'd0;
					nv_ul <= 1'b1; st <= S_FL_A;
				end
				else if (!any_dirty) save_req <= 1'b0;
			end
			// the load: a sector from the image ...
			S_RD: begin sd_rd <= 1'b1; if (sd_ack) begin sd_rd <= 1'b0; st <= S_RDACK; end end
			S_RDACK: if (ack_d && !sd_ack) begin i <= 10'd0; ba <= 9'd0; nv_dl <= 1'b1; st <= S_CP_A; end
			// ... then its bytes into the flash's copy
			S_CP_A: st <= S_CP_D;                   // (the buffer's read)
			S_CP_D: if (!nv_stall) begin nv_wdata <= bq; nv_wr <= 1'b1; ld_wr <= 1'b1; st <= S_CP_W; end
			S_CP_W: if (!nv_wr && !nv_stall) begin
				if (i == 10'd511) begin
					if (sec == 8'd255) begin loading <= 1'b0; nv_dl <= 1'b0; st <= S_IDLE; end
					else begin sec <= sec + 8'd1; st <= S_RD; end
				end
				else begin i <= i + 10'd1; ba <= ba + 9'd1; st <= S_CP_A; end
			end
			// the saving: a sector's bytes from the flash's copy into the buffer ...
			S_FL_A: st <= S_FL_D;                   // (nv_addr settles; stall is from it)
			S_FL_D: if (!nv_stall) begin
				ba <= i[8:0]; bwd <= nv_rdata; bwe <= 1'b1;
				if (i == 10'd511) begin nv_ul <= 1'b0; st <= S_WR; end
				else begin i <= i + 10'd1; st <= S_FL_A; end
			end
			// ... then the sector to the image, the group's next sector, and the next marked group
			S_WR: begin sd_wr <= 1'b1; if (sd_ack) begin sd_wr <= 1'b0; st <= S_WRACK; end end
			S_WRACK: if (ack_d && !sd_ack) begin
				if (sec[2:0] != 3'd7) begin sec <= sec + 8'd1; i <= 10'd0; nv_ul <= 1'b1; st <= S_FL_A; end
				else if (any_dirty) begin
					sec <= {first_dirty, 3'd0}; dirty[first_dirty] <= 1'b0; i <= 10'd0; nv_ul <= 1'b1; st <= S_FL_A;
				end
				else st <= S_IDLE;
			end
			default: st <= S_IDLE;
		endcase
		if (wr_q) dirty[wa_q[7:3]] <= 1'b1;  // last: a write wins over its group's clear
	end
endmodule
`default_nettype wire
