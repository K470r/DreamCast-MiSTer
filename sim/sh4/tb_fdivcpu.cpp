// tb_fdivcpu.cpp: the new divider (rtl/sh4/sh4_fdiv.sv) inside the SH-4 core (trace_top, built with SH4_FDIV_AB: sh4_fdiv_ab.sv)
// against the old one, on random programs. Each program is a few thousand FPU instructions, half of them FDIV, FSQRT or
// FSRRA, packed together with what can collide with a result arriving (arithmetic, FIPR, FTRV, moves, loads and stores of
// the same registers, compares, FPUL, bank switches), in either rounding mode, run from the caches; interrupts arrive at random
// clocks. It runs with the old divider and with the new one: every stored word and every register at the end must be equal,
// whatever the clocks. usage: [-n programs] [-len instructions] [-seed n] [-gap min max] [-lat n]
#include "Vtrace_top.h"
#include "Vtrace_top___024root.h"
#include "verilated.h"
#include "busmodel.h"
#include <cstdio>
#include <cstdlib>
#include <cstring>
#include <vector>
typedef uint32_t u32;
static std::vector<uint8_t> prog(0x1000), ram(0x200000);		// phys 0x00E00000 (reset) and 0x0C000000 (RAM, 2 MB)
static uint8_t *at(u32 a)
{
	const u32 p = a & 0x1FFFFFFF;
	if (p >= 0x0C000000 && p < 0x0C000000 + ram.size()) return &ram[p - 0x0C000000];
	if (p >= 0x00E00000 && p < 0x00E00000 + prog.size()) return &prog[p - 0x00E00000];
	return nullptr;
}
static void put16(u32 a, u32 op) { uint8_t *q = at(a); q[0] = (uint8_t)op; q[1] = (uint8_t)(op >> 8); }
static void put32(u32 a, u32 v) { put16(a, v & 0xFFFF); put16(a + 2, v >> 16); }
static u32 rd32(u32 a) { const uint8_t *q = at(a & ~3u); return q ? q[0] | q[1] << 8 | q[2] << 16 | (u32)q[3] << 24 : 0x00090009; }
static void wr32(u32 a, u32 d, u32 strb) { uint8_t *q = at(a & ~3u); if (q) for (int i = 0; i < 4; i++) if (strb >> i & 1) q[i] = (uint8_t)(d >> 8 * i); }
static uint64_t rs = 0x9e3779b97f4a7c15ull;
static u32 rnd() { rs ^= rs << 13; rs ^= rs >> 7; rs ^= rs << 17; return (u32)(rs >> 16); }
static const u32 P = 0xA0E00000, VBR = 0x8C001000, CODE = 0x8C010000, DATA = 0x8C080000, OUT = 0x8C1F0000;
static std::vector<u32> gen(int len)
{
	std::vector<u32> c;
	for (int i = 0; i < 16; i++) c.push_back(0xF019 | i << 8);          // FMOV.S @R1+,FRi
	c.push_back(0xFBFD);                                               // FRCHG
	for (int i = 0; i < 16; i++) c.push_back(0xF019 | i << 8);
	int span = 16;                                                     // few registers at times: more collisions
	for (int i = 0; i < len; i++) {
		if (rnd() % 64 == 0) span = 2 << rnd() % 4;
		const u32 n = (rnd() % span) << 8, m = (rnd() % span) << 4;
		const u32 k = rnd() % 32;
		if (k < 6) c.push_back(0xF003 | n | m);                        // FDIV
		else if (k < 14) {                                             // FSQRT, FSRRA: mostly of a positive number
			if (rnd() % 4) c.push_back(0xF05D | n);
			c.push_back((k < 11 ? 0xF06D : 0xF07D) | n);
		}
		else switch (k) {
		case 14: c.push_back(0xF000 | n | m); break;                   // FADD
		case 15: c.push_back(0xF001 | n | m); break;                   // FSUB
		case 16: case 17: c.push_back(0xF002 | n | m); break;          // FMUL
		case 18: c.push_back(0xF00E | n | m); break;                   // FMAC
		case 19: case 20: c.push_back(0xF00C | n | m); break;          // FMOV
		case 21: case 22: case 23: c.push_back(0xF019 | n); if (rnd() & 1) c.push_back(0xF019 | (rnd() % span) << 8); break;  // FMOV.S @R1+,FRn
		case 24: case 25: c.push_back(0xF20B | m); break;     // FMOV.S FRm,@-R2
		case 26: c.push_back((rnd() & 1 ? 0xF004 : 0xF005) | n | m); c.push_back(0x0329); c.push_back(0x2236); break;  // FCMP, MOVT R3, MOV.L R3,@-R2
		case 27: c.push_back(0xF03D | n); c.push_back(rnd() & 1 ? 0xF02D | (rnd() % span) << 8 : 0x035A); break;       // FTRC; FLOAT, or STS FPUL,R3
		case 28: c.push_back((rnd() & 1 ? 0xF04D : 0xF05D) | n); break; // FNEG, FABS
		case 29: c.push_back(rnd() & 1 ? 0xF0ED | (rnd() & 15) << 8 : 0xF1FD | (rnd() & 3) << 10); break;              // FIPR, FTRV
		case 30: c.push_back(0xFBFD); break;                           // FRCHG
		default: c.push_back(rnd() & 1 ? 0xF01D | n : 0xF00D | n); break; // FLDS, FSTS
		}
	}
	for (int b = 0; b < 2; b++) { for (int i = 0; i < 16; i++) c.push_back(0xF20B | i << 4); c.push_back(0xFBFD); }
	c.push_back(0x0009); c.push_back(0xAFFE); c.push_back(0x0009);      // NOP (the end), BRA itself
	return c;
}
static int lat = 1; static u32 gapMin = 5, gapMax = 300;
static bool run(bool old, u32 endPc, uint64_t seed, uint64_t &clk, u32 &irqs)
{
	rs = seed;
	Vtrace_top *top = new Vtrace_top;
	BusModel bus; bus.lat = lat;
	bus.read = [](u32 a, u32) { return rd32(a); };
	bus.write = [](u32 a, u32 dd, u32 s, u32) { wr32(a, dd, s); };
	top->clk = 0; top->rst_n = 0; top->req_ready = 0; top->rsp_valid = 0; top->hold_d = 0; top->int_valid = 0;
	top->rsp_fault = 0; top->rsp_two = 0; top->int_level = 0; top->int_code = 0;
	for (int i = 0; i < 4; i++) { top->clk = !top->clk; top->eval(); }
	top->rootp->trace_top__DOT__u_core__DOT__u_int_pipe__DOT__u_fdiv__DOT__want = old;
	top->rst_n = 1; top->req_ready = 1;
	u32 gap = gapMin + rnd() % (gapMax - gapMin + 1); int tail = -1; bool started = false; uint64_t c = 0;
	while (tail && c < 3000000) {
		const bool bValid = top->req_valid, bWrite = top->req_write, bBurst = top->req_burst, bReady = top->rsp_ready;
		const u32 bAddr = top->req_addr, bData = top->req_wdata, bStrb = top->req_wstrb, bSize = top->req_size;
		const bool ack = top->int_valid && top->int_ack;
		top->clk = 1; top->eval(); c++;
		if (tail > 0) tail--;
		if (top->ret_valid && !top->ret_part) {
			if (top->ret_pc == CODE) started = true;
			if (top->ret_pc == endPc && tail < 0) { tail = 400; started = false; }
			if (started || tail >= 0) clk++;
		}
		bus.edge(bValid, bWrite, bBurst, bAddr, bData, bStrb, bSize, bReady);
		top->rsp_valid = bus.rspValid; top->rsp_rdata = bus.rdata;
		if (ack) { top->int_valid = 0; irqs++; gap = gapMin + rnd() % (gapMax - gapMin + 1); }
		else if (started && !top->int_valid && gap > 0 && --gap == 0) { top->int_valid = 1; top->int_level = 8; top->int_code = 0x320; }
		top->clk = 0; top->eval();
		top->req_ready = bus.reqReady; top->eval();
	}
	clk = c; const bool ok = tail == 0;
	top->final(); delete top;
	return ok;
}
int main(int argc, char **argv)
{
	Verilated::commandArgs(argc, argv);
	int n = 200, len = 3000; u32 seed = 1;
	for (int i = 1; i < argc; i++) {
		if (!strcmp(argv[i], "-n")) n = atoi(argv[++i]);
		else if (!strcmp(argv[i], "-len")) len = atoi(argv[++i]);
		else if (!strcmp(argv[i], "-seed")) seed = atoi(argv[++i]);
		else if (!strcmp(argv[i], "-gap")) { gapMin = atoi(argv[++i]); gapMax = atoi(argv[++i]); }
		else if (!strcmp(argv[i], "-lat")) lat = atoi(argv[++i]);
	}
	static const u32 sp[] = { 0, 0x80000000, 0x7f800000, 0xff800000, 0x7fbfffff, 1, 0x007fffff, 0x00800000, 0x7f7fffff, 0x3f800000, 0xbf800000, 0x40000000 };
	uint64_t clkO = 0, clkN = 0, words = 0, fin = 0; u32 irq = 0; int bad = 0;
	for (int t = 0; t < n; t++) {
		rs = 0x9e3779b97f4a7c15ull ^ (uint64_t)(seed * 100003u + t) * 0x2545F4914F6CDD1Dull;
		for (auto &b : ram) b = 0;
		const u32 rz = rnd() & 1;
		const u32 boot[] = {
			0xD10F, 0xD210, 0x2122, 0x0009, 0xD00F, 0x402E,             // CCR, VBR
			0xDF0F, 0xD010, 0x400E,                                     // R15, SR (FD clear)
			0xD010, 0x406A,                                             // FPSCR
			0xD110, 0xD210, 0xD311, 0x432B, 0x0009 };                   // R1 data, R2 out, JMP code
		for (u32 i = 0; i < 16; i++) put16(P + 2 * i, boot[i]);
		put32(P + 0x40, 0xFF00001C); put32(P + 0x44, 0x0000090B); put32(P + 0x48, VBR); put32(P + 0x4C, 0x8C008000);
		put32(P + 0x50, 0x40000000); put32(P + 0x54, 0x00040000 | rz); put32(P + 0x58, DATA); put32(P + 0x5C, OUT); put32(P + 0x60, CODE);
		// the handler divides too, at once (the division it interrupted was cancelled or still runs), and gives FR4 back
		const u32 h[] = {0xFF4B, 0xF453, 0xF46D, 0xF4F9, 0x002B, 0x0009};   // FMOV.S FR4,@-R15; FDIV FR5,FR4; FSQRT FR4; FMOV.S @R15+,FR4; RTE
		for (u32 i = 0; i < 6; i++) put16(VBR + 0x600 + 2 * i, h[i]);
		const std::vector<u32> c = gen(len);
		for (size_t i = 0; i < c.size(); i++) put16(CODE + 2 * i, c[i]);
		for (int i = 0; i < 8192; i++) {
			const u32 r = rnd(), e = 127 - 12 + rnd() % 24;
			put32(DATA + 4 * i, rnd() % 24 == 0 ? sp[rnd() % 12] : rnd() % 16 == 0 ? r : (r & 0x807fffff) | e << 23);
			if (rnd() % 3) put32(DATA + 4 * i, rd32(DATA + 4 * i) & 0x7fffffff);
		}
		const u32 endPc = CODE + 2 * (u32)(c.size() - 3);
		const std::vector<uint8_t> ram0 = ram; const uint64_t s = rs; uint64_t ca = 0, cb = 0;
		const bool oa = run(true, endPc, s, ca, irq); const std::vector<uint8_t> a = ram;
		ram = ram0; const bool ob = run(false, endPc, s, cb, irq);
		clkO += ca; clkN += cb;
		for (u32 x = 0; x < 0x8000; x += 4) { const u32 v = rd32(OUT - 4 - x); if (v) words++; if (v && (v & 0x7f800000) != 0x7f800000) fin++; }
		if (!oa || !ob) { printf("programa %d: no termina (antes %d, nueva %d)\n", t, oa, ob); bad++; continue; }
		if (memcmp(&a[OUT - 0x8C010000], &ram[OUT - 0x8C010000], 0x10000)) {     // the stored words (the handler's stack depends on the clocks)
			bad++;
			for (u32 x = 0; x < 0x10000; x += 4) {
				const u32 o = OUT - 4 - x - 0x8C000000; u32 v; memcpy(&v, &a[o], 4);
				if (v != rd32(OUT - 4 - x)) { printf("programa %d (rz %u): palabra guardada %u: nueva %08x, antes %08x\n", t, rz, x / 4, rd32(OUT - 4 - x), v); break; }
			}
		}
	}
	printf("%s: %d programas, %d distintos; %llu palabras guardadas (%llu números finitos), %u interrupciones; %llu relojes, antes %llu\n", bad ? "FALLA" : "PASA", n, bad,
	       (unsigned long long)words, (unsigned long long)fin, irq, (unsigned long long)clkN, (unsigned long long)clkO);
	return bad != 0;
}
