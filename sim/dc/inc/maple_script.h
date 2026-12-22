// maple_script.h: guion de mandos por campo. Cada línea: "<campo>[-<campo_fin>|+<duración>] <puerto> <botones...>"
//   120 0 START            pulsa START en el puerto 0 durante el campo 120 (y 5 más: ver hold)
//   300+30 0 RIGHT A       mantiene derecha y A desde el campo 300 durante 30 campos
//   500-520 1 0x0010        bits crudos
// Las líneas que empiezan con # se ignoran. Los nombres siguen los bits de holly_maple.sv (pad[b]); cuando el Maple
// propio del Dreamcast cambie el formato, basta con cambiar la tabla de abajo.
#pragma once
#include <cstdint>
#include <cstdio>
#include <cstdlib>
#include <cstring>
#include <string>
#include <vector>

struct MapleEvent { int from, to, port; uint16_t bits; };

static inline uint16_t maple_bit(const char* n)
{
#ifdef DC_MAP_DREAMCAST
	// bits del mando del Dreamcast (holly_maple.sv con DREAMCAST)
	struct { const char* n; uint16_t b; } t[] = {
		{"C", 1 << 0}, {"B", 1 << 1}, {"A", 1 << 2}, {"START", 1 << 3}, {"UP", 1 << 4}, {"DOWN", 1 << 5},
		{"LEFT", 1 << 6}, {"RIGHT", 1 << 7}, {"Z", 1 << 8}, {"Y", 1 << 9}, {"X", 1 << 10}, {"D", 1 << 11}};
#else
	// bits de Atomiswave (modo compatibilidad)
	struct { const char* n; uint16_t b; } t[] = {
		{"X", 1 << 0}, {"B", 1 << 1}, {"A", 1 << 2}, {"START", 1 << 3}, {"UP", 1 << 4}, {"DOWN", 1 << 5},
		{"LEFT", 1 << 6}, {"RIGHT", 1 << 7}, {"Y", 1 << 10}, {"D", 1 << 9}, {"SERVICE", 1 << 13}, {"TEST", 1 << 14}};
#endif
	for (auto& e : t) if (!strcasecmp(n, e.n)) return e.b;
	if (!strncmp(n, "0x", 2)) return (uint16_t)strtoul(n, nullptr, 16);
	fprintf(stderr, "maple: botón desconocido %s\n", n);
	return 0;
}

static inline std::vector<MapleEvent> maple_load(const std::string& file, int defHold = 6)
{
	std::vector<MapleEvent> ev;
	FILE* f = fopen(file.c_str(), "r");
	if (!f) { fprintf(stderr, "maple: no se puede abrir %s\n", file.c_str()); return ev; }
	char line[512];
	while (fgets(line, sizeof line, f))
	{
		if (line[0] == '#' || line[0] == '\n') continue;
		char* save = nullptr;
		char* tok = strtok_r(line, " \t\r\n", &save);
		if (!tok) continue;
		MapleEvent e{};
		char* p = nullptr;
		e.from = (int)strtol(tok, &p, 10);
		if (*p == '-') e.to = (int)strtol(p + 1, nullptr, 10);
		else if (*p == '+') e.to = e.from + (int)strtol(p + 1, nullptr, 10) - 1;
		else e.to = e.from + defHold - 1;
		tok = strtok_r(nullptr, " \t\r\n", &save);
		if (!tok) continue;
		e.port = atoi(tok) & 3;
		while ((tok = strtok_r(nullptr, " \t\r\n", &save))) e.bits |= maple_bit(tok);
		ev.push_back(e);
	}
	fclose(f);
	return ev;
}

static inline uint16_t maple_at(const std::vector<MapleEvent>& ev, int field, int port)
{
	uint16_t b = 0;
	for (auto& e : ev) if (e.port == port && field >= e.from && field <= e.to) b |= e.bits;
	return b;
}
