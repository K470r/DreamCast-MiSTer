// dreamcast.cpp: see dreamcast.h. Own code (GPL-3).
#include <stdio.h>
#include <string.h>
#include <strings.h>
#include <string>

#include "../../file_io.h"
#include "../../user_io.h"
#include "../../spi.h"
#include "dreamcast.h"
#include "dc_disc.h"

static DcDisc disc;
static uint32_t cached_fad = 0xFFFFFFFF;
static uint8_t cached[2048];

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
	cached_fad = 0xFFFFFFFF;
	if (filename && filename[0])
	{
		std::string err;
		const char* ext = strrchr(filename, '.');
		if (ext && !strcasecmp(ext, ".gdi") && disc.open_gdi(getFullPath(filename), &err))
		{
			disc.info(info);
			printf("Dreamcast: %s, %d tracks, %s\n", filename, (int)disc.track_list().size(), disc.gdrom() ? "GD-ROM" : "CD");
			send_disc(index, info, (uint64_t)disc.leadout() * 2048);
			return;
		}
		printf("Dreamcast: cannot open %s: %s\n", filename, err.c_str());
	}
	// no disc: the block with byte 0x343 = 0, the image's size 0
	disc = DcDisc();
	send_disc(index, info, 0);
}

void dreamcast_read_cd(uint8_t* buffer, uint64_t lba, int n)
{
	for (int i = 0; i < n; i++)
	{
		const uint64_t b = lba + i;
		const uint32_t fad = (uint32_t)(b >> 2);
		if (fad != cached_fad)
		{
			if (!disc.read2048(fad, cached)) memset(cached, 0, sizeof(cached));
			cached_fad = fad;
		}
		memcpy(buffer + 512 * i, cached + 512 * (b & 3), 512);
	}
}
