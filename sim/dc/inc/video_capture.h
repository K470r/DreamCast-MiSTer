// video_capture.h: captura la salida de video como la vería un monitor/CRT: cuenta pixeles con ce_pix fuera del
// blanking, líneas entre vblanks, y arma cada campo (240 líneas) y el cuadro entrelazado (480 líneas, por el bit de
// campo). Así se ve lo que de verdad sale por el conector, no solo lo que hay en el frame buffer.
#pragma once
#include <cstdint>
#include <cstring>
#include <algorithm>
#include <vector>
struct VideoCapture
{
	static const int W = 720, H = 576;          // margen sobrado; el tamaño activo se mide
	std::vector<uint8_t> fieldBuf = std::vector<uint8_t>(W * H * 3), frameBuf = std::vector<uint8_t>(W * H * 2 * 3);
	int x = 0, y = 0, maxX = 0, maxY = 0, actW = 0, actH = 0;
	bool hbPrev = true, vbPrev = true, inLine = false, interlaced = false, fieldBit = false;
	uint64_t fields = 0, hsyncs = 0, pixClocks = 0, lastFieldClk = 0, fieldPeriodClk = 0, lineCount = 0;
	int lastLines = 0;
	bool pfld = false; int alt = 0;          // para detectar si el bit de campo alterna (entrelazado)
	// llamar en cada flanco del reloj del sistema; devuelve true cuando termina un campo
	bool clock(uint64_t clk, bool ce, bool hb, bool vb, bool fld, uint32_t rgb)
	{
		bool done = false;
		if (!vb && vbPrev) { y = 0; lineCount = 0; fieldBit = fld; }
		if (vb && !vbPrev)
		{
			actH = maxY; maxY = 0; fields++;
			if (lastFieldClk) fieldPeriodClk = clk - lastFieldClk;
			lastFieldClk = clk; lastLines = (int)lineCount;
			// entrelazado si el bit de campo alterna
			alt = (fieldBit != pfld) ? std::min(alt + 1, 4) : 0; pfld = fieldBit; interlaced = alt >= 2;
			// tejer el cuadro
			for (int r = 0; r < actH && r < H; r++)
			{
				const int fr = interlaced ? 2 * r + (fieldBit ? 1 : 0) : r;
				if (fr < 2 * H) memcpy(&frameBuf[(size_t)fr * W * 3], &fieldBuf[(size_t)r * W * 3], W * 3);
			}
			done = true;
		}
		if (ce)
		{
			pixClocks++;
			if (!hb && !vb)
			{
				if (x < W && y < H) { uint8_t* p = &fieldBuf[((size_t)y * W + x) * 3]; p[0] = rgb >> 16; p[1] = rgb >> 8; p[2] = rgb; }
				x++; inLine = true;
			}
			if (hb && !hbPrev) { if (inLine) { if (x > maxX) maxX = x; actW = maxX; if (!vb) { y++; if (y > maxY) maxY = y; } } x = 0; inLine = false; lineCount++; }
			hbPrev = hb;
		}
		vbPrev = vb;
		return done;
	}
	template <class S> void state(S& st)
	{
		st.io(fieldBuf); st.io(frameBuf); st.io(x); st.io(y); st.io(maxX); st.io(maxY); st.io(actW); st.io(actH);
		st.io(hbPrev); st.io(vbPrev); st.io(inLine); st.io(interlaced); st.io(fieldBit); st.io(fields); st.io(hsyncs);
		st.io(pixClocks); st.io(lastFieldClk); st.io(fieldPeriodClk); st.io(lineCount); st.io(lastLines); st.io(pfld); st.io(alt);
	}
	int frameH() const { return interlaced ? actH * 2 : actH; }
	// copia compacta del cuadro (w x h)
	void frame(std::vector<uint8_t>& out, int& w, int& h) const
	{
		w = actW ? actW : 640; h = frameH() ? frameH() : 480;
		out.resize((size_t)w * h * 3);
		for (int r = 0; r < h; r++) memcpy(&out[(size_t)r * w * 3], &frameBuf[(size_t)r * W * 3], (size_t)w * 3);
	}
};
