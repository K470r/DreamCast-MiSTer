// dc_disc.cpp: see dc_disc.h. Own code (GPL-3).
#include "dc_disc.h"
#include <cstdio>
#include <cstring>
#include <fstream>
#include <sstream>
#include <strings.h>
// CHD with libchdr: asked for (the simulator's build.sh, when libchdr is installed) or inside Main_MiSTer
// (support/dreamcast/, next to Main_MiSTer's lib/libchdr)
#if !defined(DC_DISC_CHD) && defined(__has_include)
#if __has_include("../../lib/libchdr/include/libchdr/chd.h")
#define DC_DISC_CHD
#endif
#endif
#ifdef DC_DISC_CHD
#include <libchdr/chd.h>
#endif

static std::string dir_of(const std::string& p)
{
	const size_t s = p.find_last_of("/\\");
	return s == std::string::npos ? std::string() : p.substr(0, s + 1);
}

static uint64_t file_size(const std::string& p)
{
	FILE* f = fopen(p.c_str(), "rb");
	if (!f) return 0;
	fseek(f, 0, SEEK_END);
	const long n = ftell(f);
	fclose(f);
	return n < 0 ? 0 : (uint64_t)n;
}

bool DcDisc::open(const std::string& path, std::string* err)
{
	const size_t dot = path.find_last_of('.');
	const std::string ext = dot == std::string::npos ? std::string() : path.substr(dot);
	if (!strcasecmp(ext.c_str(), ".gdi")) return open_gdi(path, err);
	if (!strcasecmp(ext.c_str(), ".chd")) return open_chd(path, err);
	if (err) *err = "not a .gdi or .chd";
	return false;
}

void DcDisc::close()
{
#ifdef DC_DISC_CHD
	if (chd) chd_close((chd_file*)chd);
#endif
	chd = nullptr;
	tracks.clear();
	is_gd = false;
	hunk.clear();
	hunk_num = -1;
	blk_fad = 0xFFFFFFFF;
}

bool DcDisc::open_gdi(const std::string& path, std::string* err)
{
	close();
	std::ifstream in(path);
	if (!in) { if (err) *err = "cannot open " + path; return false; }
	int count = 0;
	in >> count;
	std::string line;
	std::getline(in, line);
	const std::string dir = dir_of(path);
	for (int i = 0; i < count && std::getline(in, line); i++)
	{
		std::istringstream ls(line);
		DcTrack t;
		uint32_t lba = 0;
		ls >> t.number >> lba >> t.ctrl >> t.size;
		std::string name;
		ls >> std::ws;
		if (ls.peek() == '"') { ls.get(); std::getline(ls, name, '"'); }
		else ls >> name;
		ls >> t.offset;
		if (!ls && name.empty()) { if (err) *err = "bad line: " + line; tracks.clear(); return false; }
		t.file = dir + name;
		t.fad = lba + 150;
		if (t.size != 2048 && t.size != 2352) { if (err) *err = "sector size " + std::to_string(t.size); tracks.clear(); return false; }
		const uint64_t bytes = file_size(t.file);
		if (!bytes) { if (err) *err = "missing " + t.file; tracks.clear(); return false; }
		t.sectors = (uint32_t)((bytes - (t.offset < bytes ? t.offset : bytes)) / t.size);
		t.end = t.fad + t.sectors;
		tracks.push_back(t);
	}
	if ((int)tracks.size() != count || count == 0) { if (err) *err = "track count"; tracks.clear(); return false; }
	// a GD-ROM: a track in the high density area (from LBA 45000)
	is_gd = false;
	for (const DcTrack& t : tracks) if (t.fad >= 45150) is_gd = true;
	return true;
}

// CHD: the tracks from the CD metadata chdman writes ('CHGD' for a GD-ROM, 'CHT2' or 'CHTR' for a CD). Each track's
// frames lie in the file one after the other, each track padded to a multiple of 4 frames. Its sectors on the disc
// follow from FAD 150 by FRAMES (plus PREGAP when the pregap isn't in the file: PGTYPE without a leading V) and
// POSTGAP. chdman now fills a GDI's gaps (FRAMES then counts the empty sectors up to the next track, as PAD says); an
// older GD-ROM CHD doesn't, so its track 3 is moved to FAD 45150, the start of the high density area.
bool DcDisc::open_chd(const std::string& path, std::string* err)
{
	close();
#ifndef DC_DISC_CHD
	if (err) *err = "built without CHD (DC_DISC_CHD)";
	(void)path;
	return false;
#else
	chd_file* f = nullptr;
	if (chd_open(path.c_str(), CHD_OPEN_READ, nullptr, &f) != CHDERR_NONE) { if (err) *err = "cannot open " + path; return false; }
	chd = f;
	const chd_header* h = chd_get_header(f);
	hunk_bytes = h->hunkbytes;
	hunk_units = h->unitbytes ? h->hunkbytes / h->unitbytes : 0;
	if (h->unitbytes != 2448 || !hunk_units) { if (err) *err = "not a CD CHD"; close(); return false; }
	uint32_t tag = GDROM_TRACK_METADATA_TAG;
	char meta[256];
	uint32_t len = 0;
	if (chd_get_metadata(f, tag, 0, meta, sizeof(meta) - 1, &len, nullptr, nullptr) != CHDERR_NONE)
	{
		tag = CDROM_TRACK_METADATA2_TAG;
		if (chd_get_metadata(f, tag, 0, meta, sizeof(meta) - 1, &len, nullptr, nullptr) != CHDERR_NONE)
		{
			tag = CDROM_TRACK_METADATA_TAG;
			if (chd_get_metadata(f, tag, 0, meta, sizeof(meta) - 1, &len, nullptr, nullptr) != CHDERR_NONE)
			{ if (err) *err = "no track list"; close(); return false; }
		}
	}
	is_gd = tag == GDROM_TRACK_METADATA_TAG;
	uint32_t fad = 150, frame = 0;
	for (uint32_t i = 0; ; i++)
	{
		if (chd_get_metadata(f, tag, i, meta, sizeof(meta) - 1, &len, nullptr, nullptr) != CHDERR_NONE) break;
		meta[len < sizeof(meta) ? len : sizeof(meta) - 1] = 0;
		int num = 0, frames = 0, pad = 0, pregap = 0, postgap = 0;
		char type[256] = {}, sub[256] = {}, pgtype[256] = {}, pgsub[256] = {};   // as long as meta
		int got;
		if (tag == GDROM_TRACK_METADATA_TAG)
			got = sscanf(meta, GDROM_TRACK_METADATA_FORMAT, &num, type, sub, &frames, &pad, &pregap, pgtype, pgsub, &postgap);
		else if (tag == CDROM_TRACK_METADATA2_TAG)
			got = sscanf(meta, CDROM_TRACK_METADATA2_FORMAT, &num, type, sub, &frames, &pregap, pgtype, pgsub, &postgap);
		else
			got = sscanf(meta, CDROM_TRACK_METADATA_FORMAT, &num, type, sub, &frames);
		if (got < 4 || frames <= 0) { if (err) *err = std::string("bad track: ") + meta; close(); return false; }
		DcTrack t;
		t.number = num;
		const bool audio = !strcmp(type, "AUDIO");
		t.ctrl = audio ? 0 : 4;
		t.size = !strcmp(type, "MODE1") || !strcmp(type, "MODE2_FORM1") ? 2048 : 2352;
		if (t.size == 2352 && !audio && strcmp(type, "MODE1_RAW")) { if (err) *err = std::string("track type ") + type; close(); return false; }
		const bool pg_in_file = pgtype[0] == 'V';
		if (is_gd && num == 3 && fad < 45150) fad = 45150;
		t.fad = fad + (uint32_t)pregap;                                   // index 1
		t.chd_frame = frame + (pg_in_file ? (uint32_t)pregap : 0);
		t.sectors = (uint32_t)frames - (pg_in_file ? (uint32_t)pregap : 0);
		// a gap chdman filled up to the next track (its PAD, more than the 4-frame alignment) isn't the track's data
		t.end = t.fad + t.sectors - ((is_gd && pad > 3 && (uint32_t)pad < t.sectors) ? (uint32_t)pad : 0);
		tracks.push_back(t);
		fad = t.fad + t.sectors + (uint32_t)postgap;
		frame += ((uint32_t)frames + 3) & ~3u;
	}
	if (tracks.empty()) { if (err) *err = "no tracks"; close(); return false; }
	for (const DcTrack& t : tracks) if (t.fad >= 45150) is_gd = true;
	hunk.assign(hunk_bytes, 0);
	return true;
#endif
}

uint32_t DcDisc::leadout() const
{
	return tracks.empty() ? 150 : tracks.back().end;
}

static void entry(uint8_t* p, int ctrl, uint32_t fad)
{
	p[0] = (uint8_t)((ctrl << 4) | 1);
	p[1] = (uint8_t)(fad >> 16); p[2] = (uint8_t)(fad >> 8); p[3] = (uint8_t)fad;
}

void DcDisc::info(uint8_t out[DC_DISC_INFO_SIZE]) const
{
	memset(out, 0, DC_DISC_INFO_SIZE);
	memset(out, 0xFF, 0x330);
	if (tracks.empty()) return;
	// the two areas of a GD-ROM: tracks 1..2 (single density) and 3.. (high density); a CD: all in area 0
	for (int area = 0; area < 2; area++)
	{
		uint8_t* toc = out + area * 0x198;
		size_t first = 0, last = tracks.size() - 1;
		if (is_gd)
		{
			if (area == 0) { last = 0; while (last + 1 < tracks.size() && tracks[last + 1].fad < 45150) last++; }
			else { first = 0; while (first < tracks.size() && tracks[first].fad < 45150) first++; }
			if (first > last || first >= tracks.size()) continue;
		}
		else if (area == 1) continue;
		for (size_t i = first; i <= last; i++)
		{
			const int n = tracks[i].number;
			if (n >= 1 && n <= 99) entry(toc + (n - 1) * 4, tracks[i].ctrl, tracks[i].fad);
		}
		entry(toc + 99 * 4, tracks[first].ctrl, (uint32_t)tracks[first].number << 16);
		entry(toc + 100 * 4, tracks[last].ctrl, (uint32_t)tracks[last].number << 16);
		entry(toc + 101 * 4, 4, tracks[last].end);   // the lead-out: control 4 (as the drive answers)
	}
	// sessions: a GD-ROM has two (tracks 1.. at 150, and the high density area); a CD one
	uint8_t* ses = out + 0x330;
	const uint32_t end = leadout();
	const int nses = is_gd ? 2 : 1;
	ses[2] = (uint8_t)nses; ses[3] = (uint8_t)(end >> 16); ses[4] = (uint8_t)(end >> 8); ses[5] = (uint8_t)end;
	for (int s = 1; s <= nses; s++)
	{
		const DcTrack* t = &tracks[0];
		if (s == 2) for (const DcTrack& x : tracks) if (x.fad >= 45150) { t = &x; break; }
		uint8_t* p = ses + s * 6;
		p[2] = (uint8_t)t->number; p[3] = (uint8_t)(t->fad >> 16); p[4] = (uint8_t)(t->fad >> 8); p[5] = (uint8_t)t->fad;
	}
	out[0x342] = is_gd ? 8 : (tracks[0].ctrl & 4) ? 1 : 0;
	out[0x343] = 1;
}

const DcTrack* DcDisc::find(uint32_t fad) const
{
	for (size_t i = tracks.size(); i-- > 0; )
		if (fad >= tracks[i].fad && fad < tracks[i].fad + tracks[i].sectors) return &tracks[i];
	return nullptr;
}

static bool read_at(const std::string& file, uint64_t off, uint8_t* out, size_t n)
{
	FILE* f = fopen(file.c_str(), "rb");
	if (!f) return false;
	const bool ok = fseek(f, (long)off, SEEK_SET) == 0 && fread(out, 1, n, f) == n;
	fclose(f);
	return ok;
}

// n bytes from byte off of the sector fad of track t, as the image keeps it (a GDI's file, or a CHD frame)
bool DcDisc::read_raw(const DcTrack* t, uint32_t fad, uint64_t off, uint8_t* out, size_t n) const
{
	if (!chd) return read_at(t->file, t->offset + (uint64_t)(fad - t->fad) * t->size + off, out, n);
#ifdef DC_DISC_CHD
	const uint32_t unit = t->chd_frame + (fad - t->fad);
	const int64_t hn = unit / hunk_units;
	if (hn != hunk_num)
	{
		if (chd_read((chd_file*)chd, (uint32_t)hn, hunk.data()) != CHDERR_NONE) { hunk_num = -1; return false; }
		hunk_num = hn;
	}
	memcpy(out, hunk.data() + (size_t)(unit % hunk_units) * 2448 + off, n);
	if (!(t->ctrl & 4))                                  // CHD audio: big-endian samples; give them as a GDI has them
		for (size_t i = 0; i + 1 < n; i += 2) { const uint8_t b = out[i]; out[i] = out[i + 1]; out[i + 1] = b; }
	return true;
#else
	return false;
#endif
}

bool DcDisc::read2048(uint32_t fad, uint8_t* out) const
{
	memset(out, 0, 2048);
	const DcTrack* t = find(fad);
	if (!t) return false;
	// a raw data sector: sync and header first
	return read_raw(t, fad, (t->size == 2352 && (t->ctrl & 4)) ? 16 : 0, out, 2048);
}

bool DcDisc::read2352(uint32_t fad, uint8_t* out) const
{
	memset(out, 0, 2352);
	const DcTrack* t = find(fad);
	if (!t) return false;
	if (t->size == 2352) return read_raw(t, fad, 0, out, 2352);
	return read_raw(t, fad, 0, out + 16, 2048);
}

void DcDisc::read_blocks(uint64_t lba, int n, uint8_t* out) const
{
	for (int i = 0; i < n; i++, lba++)
	{
		const bool raw = (lba >> 31) & 1;
		const uint32_t fad = raw ? (uint32_t)((lba & 0x7FFFFFFF) >> 3) : (uint32_t)(lba >> 2);
		const uint32_t q = raw ? (uint32_t)(lba & 7) : (uint32_t)(lba & 3);
		uint8_t* o = out + 512 * i;
		if (lba >> 32 || (raw && q >= 5)) { memset(o, 0, 512); continue; }
		const uint32_t key = fad | (raw ? 0x80000000u : 0);
		if (key != blk_fad)
		{
			memset(blk_buf, 0, sizeof(blk_buf));
			if (raw) read2352(fad, blk_buf);
			else read2048(fad, blk_buf);
			blk_fad = key;
		}
		memcpy(o, blk_buf + 512 * q, 512);
	}
}
