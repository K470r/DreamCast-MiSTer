// wav_writer.h: WAV PCM 16 bits estéreo; la cabecera se completa al cerrar.
#pragma once
#include <cstdint>
#include <cstdio>
#include <cstring>
#include <string>
struct WavWriter
{
	FILE* f = nullptr; uint32_t frames = 0, rate = 44100;
	bool open(const std::string& n, uint32_t r)
	{
		rate = r; f = fopen(n.c_str(), "wb"); if (!f) return false;
		uint8_t h[44] = {0}; fwrite(h, 1, 44, f); return true;
	}
	void put(int16_t l, int16_t r) { if (!f) return; int16_t s[2] = {l, r}; fwrite(s, 2, 2, f); frames++; }
	static void le32(uint8_t* p, uint32_t v) { p[0] = v; p[1] = v >> 8; p[2] = v >> 16; p[3] = v >> 24; }
	static void le16(uint8_t* p, uint16_t v) { p[0] = v; p[1] = v >> 8; }
	void close()
	{
		if (!f) return;
		uint8_t h[44]; memcpy(h, "RIFF", 4); le32(h + 4, 36 + frames * 4); memcpy(h + 8, "WAVEfmt ", 8); le32(h + 16, 16);
		le16(h + 20, 1); le16(h + 22, 2); le32(h + 24, rate); le32(h + 28, rate * 4); le16(h + 32, 4); le16(h + 34, 16);
		memcpy(h + 36, "data", 4); le32(h + 40, frames * 4);
		fseek(f, 0, SEEK_SET); fwrite(h, 1, 44, f); fclose(f); f = nullptr;
	}
};
