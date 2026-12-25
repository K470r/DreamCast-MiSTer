// dreamcast.cpp: see dreamcast.h. Own code (GPL-3).
#include <stdio.h>
#include <string.h>
#include <strings.h>
#include <string>
#include <time.h>

#include "../../file_io.h"
#include "../../user_io.h"
#include "../../spi.h"
#include "dreamcast.h"
#include "dc_disc.h"

static DcDisc disc;

// the disc log (2026-12-25): a line for each mount and each run of reads the core asks for, in
// /media/fat/logs/dreamcast_disc.log, for a test on the board to show where a boot stops without rebuilding the core.
// A run: consecutive blocks of the same kind (data: block = FAD * 4 + quarter; audio: bit 31, FAD * 8 + part); its
// line is written when the next read does not follow it, at a mount, or every 256 reads.
static FILE* dlog;
static uint64_t run_lba, run_next;
static uint32_t run_n;
static struct timespec t0;
static double dlog_now()
{
	struct timespec t;
	clock_gettime(CLOCK_MONOTONIC, &t);
	return (t.tv_sec - t0.tv_sec) + (t.tv_nsec - t0.tv_nsec) / 1e9;
}
static void dlog_flush()
{
	if (!dlog || !run_n) return;
	bool audio = run_lba & 0x80000000ULL;
	uint64_t b = run_lba & 0x7FFFFFFFULL;
	fprintf(dlog, "%9.3f %s FAD %llu (%u blocks)\n", dlog_now(), audio ? "audio" : "read ", (unsigned long long)(audio ? b / 8 : b / 4), run_n);
	fflush(dlog);
	run_n = 0;
}
static void dlog_open()
{
	if (dlog) return;
	clock_gettime(CLOCK_MONOTONIC, &t0);
	FileCreatePath("logs");
	dlog = fopen(getFullPath("logs/dreamcast_disc.log"), "a");
	if (dlog) fprintf(dlog, "---- Dreamcast disc log\n");
}

char is_dreamcast()
{
	static int type = 0;
	if (!type && user_io_get_core_name(1)[0])
		type = strcasecmp(user_io_get_core_name(1), "Dreamcast") ? 2 : 1;
	return type == 1;
}

// the information block (index 0x80) and the image's size to the core (as psx.cpp's mount_cd does)
static void send_disc(int index, const uint8_t* info, uint64_t size)
{
	user_io_set_index(0x80);
	user_io_set_download(1);
	user_io_file_tx_data(info, DC_DISC_INFO_SIZE);
	user_io_set_download(0);

	spi_uio_cmd_cont(UIO_SET_SDINFO);
	spi32_w((uint32_t)size);
	spi32_w((uint32_t)(size >> 32));
	DisableIO();
	spi_uio_cmd8(UIO_SET_SDSTAT, (1 << index) | 0x80);
	user_io_bufferinvalidate(1);
}

void dreamcast_mount_cd(int index, const char* filename)
{
	uint8_t info[DC_DISC_INFO_SIZE] = {};
	if (filename && filename[0])
	{
		std::string err;
		if (disc.open(getFullPath(filename), &err))
		{
			disc.info(info);
			printf("Dreamcast: %s, %d tracks, %s\n", filename, (int)disc.track_list().size(), disc.gdrom() ? "GD-ROM" : "CD");
			dlog_open(); dlog_flush();
			if (dlog) { fprintf(dlog, "%9.3f mount %s, %d tracks, %s\n", dlog_now(), filename, (int)disc.track_list().size(), disc.gdrom() ? "GD-ROM" : "CD"); fflush(dlog); }
			send_disc(index, info, (uint64_t)disc.leadout() * 2048);
			return;
		}
		printf("Dreamcast: cannot open %s: %s\n", filename, err.c_str());
	}
	// no disc: the block with byte 0x343 = 0, the image's size 0
	disc.close();
	dlog_open(); dlog_flush();
	if (dlog) { fprintf(dlog, "%9.3f no disc\n", dlog_now()); fflush(dlog); }
	send_disc(index, info, 0);
}

void dreamcast_read_cd(uint8_t* buffer, uint64_t lba, int n)
{
	if (run_n && (lba != run_next || run_n >= 256)) dlog_flush();
	if (!run_n) run_lba = lba;
	run_n++; run_next = lba + n;
	disc.read_blocks(lba, n, buffer);
}
