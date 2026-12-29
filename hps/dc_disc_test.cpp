// dc_disc_test.cpp: checks hps/dc_disc.cpp. Own code (GPL-3).
//   dc_disc_test a.gdi            the tracks and the information block's sessions
//   dc_disc_test a.gdi b.chd      also: the two give the same information block and the same 2352 bytes for every
//                                 sector of the first image's tracks (the GDI has only the sectors its files hold), and
//                                 the second's blocks as the core asks for them (read_blocks) hold the first's sectors
// Build: g++ -O2 -std=c++17 -DDC_DISC_CHD hps/dc_disc.cpp hps/dc_disc_test.cpp -lchdr -o dc_disc_test
#include "dc_disc.h"
#include <cstdio>
#include <cstring>

static void show(const DcDisc& d, const char* name)
{
	printf("%s: %s, lead-out FAD %u\n", name, d.gdrom() ? "GD-ROM" : "CD", d.leadout());
	for (const DcTrack& t : d.track_list())
		printf("  pista %d FAD %u, %u sectores, %s, %d bytes\n", t.number, t.fad, t.sectors, t.ctrl & 4 ? "datos" : "audio", t.size);
}

int main(int argc, char** argv)
{
	if (argc < 2) { fprintf(stderr, "uso: dc_disc_test imagen [otra]\n"); return 2; }
	DcDisc a, b;
	std::string e;
	if (!a.open(argv[1], &e)) { fprintf(stderr, "%s: %s\n", argv[1], e.c_str()); return 1; }
	show(a, argv[1]);
	if (argc < 3) return 0;
	if (!b.open(argv[2], &e)) { fprintf(stderr, "%s: %s\n", argv[2], e.c_str()); return 1; }
	show(b, argv[2]);
	uint8_t ia[DC_DISC_INFO_SIZE], ib[DC_DISC_INFO_SIZE];
	a.info(ia); b.info(ib);
	int bad = 0;
	for (int i = 0; i < DC_DISC_INFO_SIZE; i++)
		if (ia[i] != ib[i] && bad++ < 8) printf("bloque: byte %03X %02X / %02X\n", i, ia[i], ib[i]);
	printf("bloque de información: %s\n", bad ? "DISTINTO" : "igual");
	uint8_t sa[2352], sb[2352], da[2048], db[2048];
	unsigned n = 0, diff = 0;
	for (const DcTrack& t : a.track_list())
		for (uint32_t f = t.fad; f < t.fad + t.sectors; f++, n++)
		{
			const bool ok = a.read2352(f, sa) && b.read2352(f, sb) && a.read2048(f, da) && b.read2048(f, db);
			if (!ok || memcmp(sa, sb, 2352) || memcmp(da, db, 2048))
				if (diff++ < 8) printf("sector FAD %u distinto%s\n", f, ok ? "" : " (no se leyó)");
		}
	printf("%u sectores comparados, %u distintos\n", n, diff);
	// read_blocks (lo que pide el core) contra read2048 y read2352
	unsigned bdiff = 0;
	uint8_t blk[8 * 512];
	for (const DcTrack& t : a.track_list())
		for (uint32_t f = t.fad; f < t.fad + t.sectors; f++)
		{
			a.read2048(f, da); a.read2352(f, sa);
			b.read_blocks((uint64_t)f * 4, 4, blk);
			if (memcmp(blk, da, 2048)) bdiff++;
			b.read_blocks(0x80000000ull + (uint64_t)f * 8, 8, blk);
			if (memcmp(blk, sa, 2352)) bdiff++;
			for (int i = 2352; i < 8 * 512; i++) if (blk[i]) { bdiff++; break; }
		}
	printf("bloques: %u distintos\n", bdiff);
	diff += bdiff;
	return bad || diff ? 1 : 0;
}
