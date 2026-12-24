// dc_disc.cpp: see dc_disc.h. Own code (GPL-3).
#include "dc_disc.h"
#include <cstdio>
#include <cstring>
#include <fstream>
#include <sstream>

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

bool DcDisc::open_gdi(const std::string& path, std::string* err)
{
	tracks.clear();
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
		tracks.push_back(t);
	}
	if ((int)tracks.size() != count || count == 0) { if (err) *err = "track count"; tracks.clear(); return false; }
	// a GD-ROM: a track in the high density area (from LBA 45000)
	is_gd = false;
	for (const DcTrack& t : tracks) if (t.fad >= 45150) is_gd = true;
	return true;
}

uint32_t DcDisc::leadout() const
{
	return tracks.empty() ? 150 : tracks.back().fad + tracks.back().sectors;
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
		entry(toc + 101 * 4, 4, tracks[last].fad + tracks[last].sectors);   // the lead-out: control 4 (as the drive answers)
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

bool DcDisc::read2048(uint32_t fad, uint8_t* out) const
{
	memset(out, 0, 2048);
	const DcTrack* t = find(fad);
	if (!t) return false;
	uint64_t off = t->offset + (uint64_t)(fad - t->fad) * t->size;
	if (t->size == 2352 && (t->ctrl & 4)) off += 16;    // a raw data sector: sync and header first
	return read_at(t->file, off, out, 2048);
}

bool DcDisc::read2352(uint32_t fad, uint8_t* out) const
{
	memset(out, 0, 2352);
	const DcTrack* t = find(fad);
	if (!t) return false;
	if (t->size == 2352) return read_at(t->file, t->offset + (uint64_t)(fad - t->fad) * 2352, out, 2352);
	return read_at(t->file, t->offset + (uint64_t)(fad - t->fad) * 2048, out + 16, 2048);
}
