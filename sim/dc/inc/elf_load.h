// elf_load.h: carga un ejecutable SH-4 (ELF32 little endian, o binario plano para 0x8C010000) en la RAM principal.
#pragma once
#include <cstdint>
#include <cstdio>
#include <cstring>
#include <functional>
#include <string>
#include <vector>

// put(addr_fisica_29_bits, byte); devuelve el punto de entrada o 0 si falla
static inline uint32_t sh4_load_exe(const std::string& file, const std::function<void(uint32_t, uint8_t)>& put)
{
	FILE* f = fopen(file.c_str(), "rb");
	if (!f) { fprintf(stderr, "exe: no se puede abrir %s\n", file.c_str()); return 0; }
	std::vector<uint8_t> d;
	uint8_t buf[65536]; size_t n;
	while ((n = fread(buf, 1, sizeof buf, f)) > 0) d.insert(d.end(), buf, buf + n);
	fclose(f);
	auto rd16 = [&](size_t o) { return (uint32_t)d[o] | d[o + 1] << 8; };
	auto rd32 = [&](size_t o) { return rd16(o) | rd16(o + 2) << 16; };
	if (d.size() > 52 && !memcmp(d.data(), "\x7f" "ELF", 4))
	{
		if (d[4] != 1 || d[5] != 1 || rd16(18) != 42) { fprintf(stderr, "exe: %s no es ELF32 SH little endian\n", file.c_str()); return 0; }
		const uint32_t entry = rd32(24), phoff = rd32(28), phentsize = rd16(42), phnum = rd16(44);
		for (uint32_t i = 0; i < phnum; i++)
		{
			const size_t ph = phoff + (size_t)i * phentsize;
			if (rd32(ph) != 1) continue;          // PT_LOAD
			const uint32_t off = rd32(ph + 4), paddr = rd32(ph + 12), filesz = rd32(ph + 16), memsz = rd32(ph + 20);
			for (uint32_t k = 0; k < memsz; k++) put((paddr + k) & 0x1FFFFFFF, k < filesz ? d[off + k] : 0);
		}
		return entry;
	}
	for (size_t k = 0; k < d.size(); k++) put((uint32_t)((0x0C010000 + k) & 0x1FFFFFFF), d[k]);
	return 0x8C010000;
}
