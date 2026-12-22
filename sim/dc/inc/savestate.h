// savestate.h: guardar y restaurar el estado completo de la simulación (el modelo de Verilator, compilado con
// --savable, más todo lo que modela el banco: DDR3, SDRAM, relojes, captura de video). Sirve para llegar una vez a un
// punto lento (el logo de la BIOS, el menú de un juego) y repetir desde allí todas las veces que haga falta.
#pragma once
#include <cstdint>
#include <cstdio>
#include <deque>
#include <string>
#include <type_traits>
#include <unordered_map>
#include <vector>

struct StateFile
{
	FILE* f = nullptr;
	bool writing = false, ok = true;
	bool open(const std::string& n, bool w) { writing = w; f = fopen(n.c_str(), w ? "wb" : "rb"); return f != nullptr; }
	void close() { if (f) fclose(f); f = nullptr; }
	void raw(void* p, size_t n)
	{
		if (!n) return;
		if (writing) ok &= fwrite(p, 1, n, f) == n; else ok &= fread(p, 1, n, f) == n;
	}
	template <class T> typename std::enable_if<std::is_trivially_copyable<T>::value>::type io(T& v) { raw(&v, sizeof v); }
	template <class T> void io(std::vector<T>& v)
	{
		uint64_t n = v.size(); io(n);
		if (!writing) v.resize(n);
		if constexpr (std::is_trivially_copyable<T>::value) raw(v.data(), n * sizeof(T)); else for (auto& e : v) io(e);
	}
	template <class T> void io(std::deque<T>& v)
	{
		uint64_t n = v.size(); io(n);
		if (!writing) v.resize(n);
		for (auto& e : v) io(e);
	}
	void io(std::string& s) { uint64_t n = s.size(); io(n); if (!writing) s.resize(n); raw(&s[0], n); }
	template <class K, class V> void io(std::unordered_map<K, V>& m)
	{
		uint64_t n = m.size(); io(n);
		if (writing) for (auto& kv : m) { K k = kv.first; io(k); io(kv.second); }
		else { m.clear(); for (uint64_t i = 0; i < n; i++) { K k; io(k); io(m[k]); } }
	}
	void tag(const char* t)
	{
		uint32_t m = 0; for (const char* p = t; *p; p++) m = m * 31 + (uint8_t)*p;
		uint32_t r = m; io(r);
		if (!writing && r != m) { ok = false; fprintf(stderr, "estado: la sección %s no coincide (¿otro build?)\n", t); }
	}
};
