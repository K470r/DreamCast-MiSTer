// png_writer.h: PNG RGB de 8 bits por canal con zlib (sin dependencias externas fuera de zlib).
#pragma once
#include <cstdint>
#include <cstdio>
#include <cstring>
#include <string>
#include <vector>
#include <zlib.h>

static inline void png_be32(std::vector<uint8_t>& v, uint32_t x)
{
	v.push_back(x >> 24); v.push_back(x >> 16); v.push_back(x >> 8); v.push_back(x);
}
static inline void png_chunk(FILE* f, const char* type, const std::vector<uint8_t>& data)
{
	std::vector<uint8_t> hdr; png_be32(hdr, (uint32_t)data.size());
	fwrite(hdr.data(), 1, 4, f);
	uLong crc = crc32(0, (const Bytef*)type, 4);
	if (!data.empty()) crc = crc32(crc, data.data(), (uInt)data.size());
	fwrite(type, 1, 4, f);
	if (!data.empty()) fwrite(data.data(), 1, data.size(), f);
	std::vector<uint8_t> c; png_be32(c, (uint32_t)crc);
	fwrite(c.data(), 1, 4, f);
}
// rgb: w*h*3 bytes, fila a fila
static inline bool png_write(const std::string& name, int w, int h, const uint8_t* rgb, int level = 3)
{
	FILE* f = fopen(name.c_str(), "wb");
	if (!f) return false;
	static const uint8_t sig[8] = {0x89, 'P', 'N', 'G', 13, 10, 26, 10};
	fwrite(sig, 1, 8, f);
	std::vector<uint8_t> ihdr; png_be32(ihdr, w); png_be32(ihdr, h);
	ihdr.push_back(8); ihdr.push_back(2); ihdr.push_back(0); ihdr.push_back(0); ihdr.push_back(0);
	png_chunk(f, "IHDR", ihdr);
	std::vector<uint8_t> raw((size_t)(w * 3 + 1) * h);
	for (int y = 0; y < h; y++) { raw[(size_t)y * (w * 3 + 1)] = 0; memcpy(&raw[(size_t)y * (w * 3 + 1) + 1], rgb + (size_t)y * w * 3, w * 3); }
	uLongf zl = compressBound((uLong)raw.size());
	std::vector<uint8_t> z(zl);
	compress2(z.data(), &zl, raw.data(), (uLong)raw.size(), level);
	z.resize(zl);
	png_chunk(f, "IDAT", z);
	png_chunk(f, "IEND", {});
	fclose(f);
	return true;
}
