// dc_disc.h: a Dreamcast disc image as the core's GD-ROM drive (rtl/dc_gdrom.sv) needs it: the disc information
// block the core keeps (the drive's TOC and session answers, built here) and the data of a sector by its FAD.
// Shared by the simulator (sim/dc/dcsim.cpp) and, later, by Main_MiSTer's Dreamcast support. Own code (GPL-3).
//
// Images: GDI (a text list of tracks: number, LBA, type 4 data or 0 audio, sector size 2048 or 2352, file, offset)
// and CHD (chdman createcd of a GDI or a CD; read with libchdr: built in with DC_DISC_CHD, or by itself in Main_MiSTer).
//
// How the core asks (Dreamcast.sv): the disc is hps_io's image 0, blocks of 512 bytes: four from block FAD * 4 are the
// 2048 bytes of FAD (read2048); five from block 0x80000000 + FAD * 8 its whole 2352 bytes and zeros (read2352, CD audio).
// read_blocks answers both. The information block goes once by ioctl, index 0x80, when the disc is
// mounted; the core takes a disc as in from its byte 0x343 (so a Main_MiSTer without this support leaves it empty).
//
// The disc information block (DC_DISC_INFO_SIZE bytes, sent to the core once when the disc is mounted):
//   0x000  the TOC of the single density area as SPI_GET_TOC (0x14, area 0) answers it: 102 entries of 4 bytes
//   0x198  the TOC of the high density area (area 1; all FF on a CD)
//   0x330  SPI_REQ_SES (0x15) for session 0, 1, 2: 6 bytes each (byte 0, the drive's state, is the core's)
//   0x342  the disc's format (the high nibble of the sector number register: 8 GD-ROM, 0 CD-DA, 1 CD-ROM, 2 XA)
//   0x343  1: a disc is in
// A TOC entry: byte 0 = control << 4 | ADR (1), bytes 1..3 = the FAD, high first. Entries 99 and 100: the first and
// the last track (the track number in byte 1); 101: the lead-out.
#pragma once
#include <cstdint>
#include <string>
#include <vector>

constexpr int DC_DISC_INFO_SIZE = 0x400;

struct DcTrack {
	int      number = 0;
	uint32_t fad = 0;           // first sector
	uint32_t sectors = 0;
	uint32_t end = 0;           // where the track's data ends, for the lead-out in the TOC (a CHD's gap fill aside)
	int      ctrl = 4;          // 4 data, 0 audio
	int      size = 2048;       // bytes per sector in the file
	std::string file;
	uint64_t offset = 0;        // bytes before the first sector in the file
	uint32_t chd_frame = 0;     // CHD: the unit of the track's first sector (fad); data sectors with no header when
	                            // size is 2048, raw 2352-byte frames otherwise (audio with its samples big-endian)
};

class DcDisc {
public:
	DcDisc() = default;
	DcDisc(const DcDisc&) = delete;
	DcDisc& operator=(const DcDisc&) = delete;
	~DcDisc() { close(); }
	bool open_gdi(const std::string& path, std::string* err = nullptr);
	bool open_chd(const std::string& path, std::string* err = nullptr);   // false with no DC_DISC_CHD
	// by the name's ending: .gdi or .chd
	bool open(const std::string& path, std::string* err = nullptr);
	void close();
	bool is_open() const { return !tracks.empty(); }
	// the block above
	void info(uint8_t out[DC_DISC_INFO_SIZE]) const;
	// 2048 bytes of data (data tracks: the user data; audio: the first 2048 bytes of the 2352) at FAD; false out of
	// the disc (then zeros)
	bool read2048(uint32_t fad, uint8_t* out) const;
	// a whole 2352 bytes (audio as is; a 2048-byte data sector inside a mode 1 frame with no header or checks)
	bool read2352(uint32_t fad, uint8_t* out) const;
	// n blocks of 512 bytes from block lba, as above (zeros out of the disc)
	void read_blocks(uint64_t lba, int n, uint8_t* out) const;
	const std::vector<DcTrack>& track_list() const { return tracks; }
	bool gdrom() const { return is_gd; }
	uint32_t leadout() const;
private:
	const DcTrack* find(uint32_t fad) const;
	bool read_raw(const DcTrack* t, uint32_t fad, uint64_t off, uint8_t* out, size_t n) const;
	std::vector<DcTrack> tracks;
	bool is_gd = false;
	void* chd = nullptr;                    // chd_file*
	uint32_t hunk_bytes = 0, hunk_units = 0;
	mutable std::vector<uint8_t> hunk;      // the last hunk read
	mutable int64_t hunk_num = -1;
	mutable uint32_t blk_fad = 0xFFFFFFFF;  // read_blocks' last sector (bit 31: its 2352 bytes)
	mutable uint8_t blk_buf[2560];
};
