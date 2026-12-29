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
			send_disc(index, info, (uint64_t)disc.leadout() * 2048);
			return;
		}
		printf("Dreamcast: cannot open %s: %s\n", filename, err.c_str());
	}
	// no disc: the block with byte 0x343 = 0, the image's size 0
	disc.close();
	send_disc(index, info, 0);
}

void dreamcast_read_cd(uint8_t* buffer, uint64_t lba, int n)
{
	disc.read_blocks(lba, n, buffer);
}
