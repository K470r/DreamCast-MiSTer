// dreamcast.h: Main_MiSTer's support for the Dreamcast core (DreamCast-MiSTer): the disc in the GD-ROM drive.
// Own code (GPL-3). Copy this folder into Main_MiSTer's support/ with hps/dc_disc.{h,cpp} beside it and apply
// hps/main_mister/main_mister.patch (see hps/main_mister/README.md).
#pragma once
#include <cstdint>

char is_dreamcast();
// S0 in the core's menu: mount (or, with an empty name, take out) a disc; index is the image slot (0)
void dreamcast_mount_cd(int index, const char* filename);
// the core's read of image 0: n blocks of 512 bytes from block lba (block FAD * 4 + quarter)
void dreamcast_read_cd(uint8_t* buffer, uint64_t lba, int n);
