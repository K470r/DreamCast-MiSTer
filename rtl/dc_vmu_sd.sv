// dc_vmu_sd.sv: the VMU of pad A kept on the SD card, as dc_flash_sd.sv keeps the flash: games/Dreamcast/boot2.vhd
// (128 KB, a VMU's flash as a file), which Main_MiSTer mounts as image 2 when the core starts (docs/fase3-vmu.md).
//   - the mount: the image's 256 sectors (512 bytes) read one by one into a sector buffer, then into the VMU's memory in
//     DDR3 (holly_maple.sv reads and writes it there) 8 bytes at a time through a memory port of its own (m_*, shared
//     with holly_maple's: aw_sys.sv gives it to this module only while Maple is idle, `own`). The VMU is in its slot
//     (`present`) once the whole image is in; a VMU the console finds later is one put in, as on a Dreamcast.
//   - the saving: each block write of holly_maple (mark, mark_sec) marks its sector's group of 8 (4 KB). When the
//     OSD opens, or 2^28 clocks (3.3 s) after the last write, each marked group's sectors are read back from DDR3 into
//     the buffer and written to the image, one by one; the mark is cleared as the group's first sector's reading
//     starts (a write in between marks it again).
// Without the file there is no VMU. A read-only file is loaded and not saved.
`default_nettype none
module dc_vmu_sd #(parameter int IDLE_W = 28) (
	input  logic        clk,
	input  logic        osd,            // the OSD is open (hps_io's OSD_STATUS)
	// hps_io's image 2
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
	// the VMU's memory: 64-bit words, the sector in 13:6
	output logic        m_req,          // the port is wanted (aw_sys.sv grants it with own while Maple is idle)
	input  logic        own,
	output logic        m_rd,
	output logic        m_we,
	output logic [13:0] m_word,
	output logic [63:0] m_wdata,
	input  logic        m_busy,
	input  logic        m_rvalid,
	input  logic [63:0] m_rdata,
	// holly_maple's block writes into the VMU
	input  logic        mark,
	input  logic  [7:0] mark_sec,
	output logic        present
);
	// the sector buffer, as dc_flash_sd.sv's: hps_io writes it while loading and reads it while saving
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

	typedef enum logic [3:0] {S_IDLE, S_RD, S_RDACK, S_LD_A, S_LD_D, S_LD_W, S_SV_R, S_SV_RW, S_SV_B, S_WR, S_WRACK} st_t;
	st_t         st = S_IDLE;
	logic        mounted = 1'b0;        // an image is there to save to
	logic [7:0]  sec;                   // the sector being moved
	logic [5:0]  w;                     // its word
	logic [2:0]  k;                     // the word's byte
	logic [63:0] word;
	logic [31:0] dirty = '0;            // a mark a group of 8 sectors (4 KB), as dc_flash_sd.sv's (the fit, 2026-12-24)
	logic        any_dirty = 1'b0;
	logic [4:0]  first_dirty = '0;      // the first marked group
	logic [1:0]  g_any;
	logic [3:0]  g_idx [0:1];
	logic [IDLE_W-1:0] idle = '0;
	logic        osd_d = 1'b0, save_req = 1'b0, ack_d = 1'b0;
	logic        mark_q = 1'b0;
	logic  [7:0] mark_sq = '0;

	// the first marked sector, in two registered steps as dc_flash_sd.sv's, with its lowest-bit encoder (x & -x and ORs:
	// a loop of ifs had come out 16 levels deep, 2026-12-24)
	function automatic logic [3:0] low16(input logic [15:0] x);
		logic [15:0] o;
		o = x & (~x + 16'd1);
		return {|(o & 16'hFF00), |(o & 16'hF0F0), |(o & 16'hCCCC), |(o & 16'hAAAA)};
	endfunction
	always_ff @(posedge clk) begin
		for (int g = 0; g < 2; g++) begin
			g_any[g] <= |dirty[16 * g +: 16];
			g_idx[g] <= low16(dirty[16 * g +: 16]);
		end
		any_dirty <= |g_any;
		first_dirty <= g_any[0] ? {1'b0, g_idx[0]} : {1'b1, g_idx[1]};
	end

	assign sd_lba = {24'd0, sec};
	assign m_word = {sec, w};
	assign m_req = (st == S_LD_W) || (st == S_SV_R) || (st == S_SV_RW);
	assign m_we = own && st == S_LD_W;
	assign m_rd = own && st == S_SV_R;
	assign m_wdata = word;

	always_ff @(posedge clk) begin
		ack_d <= sd_ack;
		osd_d <= osd;
		bwe <= 1'b0;
		mark_q <= mark;
		mark_sq <= mark_sec;
		if (mark_q) idle <= '0;
		else if (any_dirty && !(&idle)) idle <= idle + 1'b1;
		if (mounted && any_dirty && ((osd && !osd_d) || (&idle))) save_req <= 1'b1;

		case (st)
			S_IDLE:
				if (img_mounted) begin
					present <= 1'b0;
					if (img_size >= 64'd131072) begin
						mounted <= !img_readonly; loading <= 1'b1; sec <= 8'd0; dirty <= '0; save_req <= 1'b0; st <= S_RD;
					end
					else mounted <= 1'b0;
				end
				else if (save_req && mounted && any_dirty) begin
					save_req <= 1'b0; sec <= {first_dirty, 3'd0}; dirty[first_dirty] <= 1'b0; w <= 6'd0; st <= S_SV_R;
				end
				else if (!any_dirty) save_req <= 1'b0;
			// the load: a sector from the image ...
			S_RD: begin sd_rd <= 1'b1; if (sd_ack) begin sd_rd <= 1'b0; st <= S_RDACK; end end
			S_RDACK: if (ack_d && !sd_ack) begin w <= 6'd0; k <= 3'd0; ba <= 9'd0; st <= S_LD_A; end
			// ... its bytes gathered into words, each written to the VMU's memory
			S_LD_A: st <= S_LD_D;                   // (the buffer's read)
			S_LD_D: begin
				word[8 * k +: 8] <= bq; ba <= ba + 9'd1; k <= k + 3'd1;
				st <= (k == 3'd7) ? S_LD_W : S_LD_A;
			end
			S_LD_W: if (own && !m_busy) begin
				if (w == 6'd63) begin
					if (sec == 8'd255) begin loading <= 1'b0; present <= 1'b1; st <= S_IDLE; end
					else begin sec <= sec + 8'd1; st <= S_RD; end
				end
				else begin w <= w + 6'd1; st <= S_LD_A; end
			end
			// the saving: a sector's words from the VMU's memory into the buffer ...
			S_SV_R: if (own && !m_busy) st <= S_SV_RW;
			S_SV_RW: if (m_rvalid) begin word <= m_rdata; k <= 3'd0; st <= S_SV_B; end
			S_SV_B: begin
				ba <= {w, k}; bwd <= word[8 * k +: 8]; bwe <= 1'b1; k <= k + 3'd1;
				if (k == 3'd7) begin
					if (w == 6'd63) st <= S_WR;
					else begin w <= w + 6'd1; st <= S_SV_R; end
				end
			end
			// ... then the sector to the image, the group's next sector, and the next marked group
			S_WR: begin sd_wr <= 1'b1; if (sd_ack) begin sd_wr <= 1'b0; st <= S_WRACK; end end
			S_WRACK: if (ack_d && !sd_ack) begin
				if (sec[2:0] != 3'd7) begin sec <= sec + 8'd1; w <= 6'd0; st <= S_SV_R; end
				else if (any_dirty) begin sec <= {first_dirty, 3'd0}; dirty[first_dirty] <= 1'b0; w <= 6'd0; st <= S_SV_R; end
				else st <= S_IDLE;
			end
			default: st <= S_IDLE;
		endcase
		if (mark_q) dirty[mark_sq[7:3]] <= 1'b1;   // last: a write wins over its group's clear
	end
	initial begin present = 1'b0; sd_rd = 1'b0; sd_wr = 1'b0; end
endmodule
`default_nettype wire
