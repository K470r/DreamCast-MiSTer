// dcsim.cpp: simulador de la máquina entera del core (rtl/aw_sys.sv por tb_dc_top.sv) sin el MiSTer, con Verilator.
//
// Qué modela fuera del RTL:
//   - DDR3 del HPS (sim/common/ddr3port.h): latencia de lectura, ocupación aleatoria y ráfagas de tráfico del ARM
//     (--hps-traffic), memoria dispersa de 4 GB.
//   - SDRAM del módulo (sim/common/sdram_model.h) cuando la RAM de sonido o la principal van allí (build SND/MAIN).
//   - El lado HPS / Main_MiSTer: carga de BIOS, flash, imagen o ejecutable, ya sea instantánea (--load prefill) o por
//     el puerto del cargador palabra a palabra mientras rst está activo (--load hps), como lo hace el ARM real.
//   - Un monitor: captura la salida de video del conector (rgb, ce_pix, blanking, campo) y arma campos y cuadros.
//
// Qué produce (todo dentro de --out <dir>):
//   frames/f_<campo>.png  (cada --every campos; --fb además vuelca el frame buffer de la DDR3)
//   video.mp4             (--video, por ffmpeg)            audio.wav (--wav, 44,1 kHz estéreo)
//   scif.log              (lo que el programa imprime por el puerto serie del SH-4; también a la consola)
//   pc.trace              (--trace-pc: cada instrucción retirada, en la ventana de campos dada)
//   regs.trace            (--trace-regs: cada acceso a registro con su zona: SB, PVR, TA, AICA, GDROM, MAPLE...)
//   exc.log               (excepciones del SH-4)        mem_<zona>_<campo>.bin (--dump)
//   wave.fst              (build con TRACE=1 y --fst desde-hasta, para GTKWave)
//   stats.json            (velocidad de la simulación, ciclos, instrucciones, cuadros, tráfico de memoria)
//
// Uso: ver sim/dc/README.md o ./dcsim --help
#include "Vtb_dc_top.h"
#ifdef DC_FDIV_AB
#include "Vtb_dc_top___024root.h"
#endif
#include "verilated.h"
#ifdef DC_TRACE
#include "verilated_fst_c.h"
#endif
// (el estado privado de Ddr3Port y SdramModel se guarda en los estados: se abren solo aquí)
#define private public
#include "ddr3port.h"
#undef private
#include "verilated_save.h"
#include "savestate.h"
#include "dcmap.h"
#ifdef DC_MAP_DREAMCAST
#include "dc_disc.h"
#endif
#include "elf_load.h"
#include "maple_script.h"
#include "png_writer.h"
#include "video_capture.h"
#include "wav_writer.h"
#if defined(AW_MAIN_SDRAM) || defined(AW_SND_SDRAM)
#include "sdram_model.h"
#define DC_SDRAM_PINS
#endif
#include <chrono>
#include <cstdio>
#include <cstdlib>
#include <cstring>
#include <map>
#include <string>
#include <sys/stat.h>
#include <unistd.h>
#include <climits>
#include <vector>

typedef uint8_t u8; typedef uint16_t u16; typedef uint32_t u32; typedef uint64_t u64;
using namespace dcmap;

static Vtb_dc_top* t;
struct VideoCapture;
static Ddr3Port ddr;
#ifdef DC_SDRAM_PINS
static SdramModel sdm;
#endif
#ifdef DC_TRACE
static VerilatedFstC* fstw;
#endif
static u64 sysClocks, cpuClocks, simPs, nextCpu, nextSys, pCpu = 13889, pSys = 12346;   // 72 MHz y 81 MHz
static u64 retired, excCount;
static int hpsPct = 0, hpsLen = 0, hpsLeft = 0;    // ráfagas de tráfico del ARM: % del tiempo, largo en relojes
static int field;
static std::string stopOn;      // --until: termina cuando una línea del SCIF contiene este texto
static bool stopNow;
static bool flashTime = false;
static int resetAt = -1;           // --reset-at: el reset del OSD en ese campo (la máquina retenida, la DDR3 y el reloj siguen)   // --flash-time: la hora también en la flash (la opción del OSD)
static long long rtcSet = -1;       // --rtc: segundos desde 1950 (o "now") para el reloj del AICA, como lo carga MiSTer
static u64 maxExc = 0;          // --max-exc n: termina si el SH-4 toma más de n excepciones (bucles de error)
static int stopAfter = 0;      // --after n: campos que sigue corriendo después de --until
// salidas
static std::string outDir = "dcsim_out";
static FILE *fScif, *fPc, *fRegs, *fExc;
static int pcFrom = -1, pcTo = -1, regFrom = -1, regTo = -1, fstFrom = -1, fstTo = -1;

#ifdef DC_MEDIR
// la versión para medir (rtl/dc_medir.sv): la misma cuenta hecha aquí, aparte, con las sondas del banco, y comparada
// con los números del RTL al cerrar cada ventana. Una sonda leída tras el flanco k es lo que el RTL toma en el k+1.
static u64 mdCnt[3] = {0, 0, 0}, mdDraw = 0, mdPic = 0, mdCw = 0, mdSw = 0;
static u32 mdEv = 0, mdLast = 0, mdSLast = 0, mdILast = 0, mdDr = 0, mdPc = 0;
static int mdBad = 0, mdWin = 0, mdCwN = 0, mdSwN = 0;   // (la primera ventana empieza con el reset: su largo no se mira)
// Tras --restore el RTL sigue la ventana que llevaba al guardar y la cuenta aparte empieza en 0: la primera ventana de
// cada medida queda a medias y no se compara (se imprime "a medias").
static bool mdPart[3] = {false, false, false};   // {CPU, sistema, imágenes}
static u32 bcd3(u64 v) { if (v > 999) v = 999; return (u32)((v / 100) << 8 | (v / 10 % 10) << 4 | (v % 10)); }
static void medirCpu()
{
	if (mdLast)
	{
		const u32 want[3] = {bcd3(mdCnt[0] >> 19), bcd3(mdCnt[1] >> 19), bcd3(mdCnt[2] >> 19)};
		const u64 cl = t->med_cl;
		const u32 got[3] = {(u32)(cl >> 24) & 0xFFF, (u32)cl & 0xFFF, (u32)(cl >> 12) & 0xFFF};   // {ipc, ta, mem}
		const bool part = mdPart[0];
		const bool ok = want[0] == got[0] && want[1] == got[1] && want[2] == got[2] && (mdCwN++ == 0 || mdCw == 100ull << 19);
		mdPart[0] = false;
		if (!part) { if (!ok) mdBad++; mdWin++; }
		printf("medir CPU [campo %d]: ventana de %llu relojes; RTL IPC %03X MEM %03X TA %03X; cuenta aparte %llu %llu %llu -> %03X %03X %03X %s\n",
			field, (unsigned long long)mdCw, got[0], got[1], got[2], (unsigned long long)mdCnt[0], (unsigned long long)mdCnt[1],
			(unsigned long long)mdCnt[2], want[0], want[1], want[2], part ? "a medias (tras el estado guardado)" : ok ? "IGUAL" : "DISTINTO");
		mdCnt[0] = mdCnt[1] = mdCnt[2] = 0; mdCw = 0;
	}
	else for (int k = 0; k < 3; k++) if (mdEv >> k & 1) mdCnt[k]++;
	mdCw++;
	mdEv = t->med_cev; mdLast = t->med_clast;
}
static void medirSys()
{
	const u64 v = t->med_v;
	if (mdSLast)
	{
		const u32 want = bcd3(mdDraw >> 19), got = (u32)(v >> 36) & 0xFFF;
		const bool part = mdPart[1];
		const bool ok = want == got && (mdSwN++ == 0 || mdSw == 100ull << 19);
		mdPart[1] = false;
		if (!part) { if (!ok) mdBad++; mdWin++; }
		printf("medir sistema [campo %d]: ventana de %llu relojes; RTL DIB %03X; dibujando %llu -> %03X %s\n", field,
			(unsigned long long)mdSw, got, (unsigned long long)mdDraw, want, part ? "a medias (tras el estado guardado)" : ok ? "IGUAL" : "DISTINTO");
		mdDraw = 0; mdSw = 0;
	}
	else if (mdDr) mdDraw++;
	mdSw++;
	if (mdILast)
	{
		const u32 want = bcd3(mdPic), got = (u32)(v >> 48) & 0xFFF;
		const bool part = mdPart[2];
		mdPart[2] = false;
		if (!part) { if (want != got) mdBad++; mdWin++; }
		printf("medir imágenes [campo %d]: RTL IMG %03X; STARTRENDER contados %llu %s; en pantalla IMG %03X DIB %03X MEM %03X TA %03X IPC %03X\n",
			field, got, (unsigned long long)mdPic, part ? "a medias (tras el estado guardado)" : want == got ? "IGUAL" : "DISTINTO", got, (u32)(v >> 36) & 0xFFF,
			(u32)(v >> 24) & 0xFFF, (u32)(v >> 12) & 0xFFF, (u32)v & 0xFFF);
		mdPic = 0;
	}
	else if (mdPc) mdPic++;
	mdSLast = t->med_slast; mdILast = t->med_ilast; mdDr = t->med_draw; mdPc = t->med_pic;
}
#endif
static void sysEdge()
{
	ddr.before();
	if (hpsPct)
	{	// el ARM ocupa el puerto en ráfagas (Linux, el OSD, la carga de archivos): encima de la ocupación aleatoria
		if (hpsLeft > 0) { hpsLeft--; ddr.busy = true; }
		else if ((int)(ddr.rnd() % 10000) < hpsPct * 100 / std::max(1, hpsLen)) hpsLeft = hpsLen;
	}
	t->ddr_busy = ddr.busy; t->ddr_dout_ready = ddr.doutReady; t->ddr_dout = ddr.dout;
	t->clk = 0; t->eval();
#ifdef DC_TRACE
	if (fstw) fstw->dump(simPs);
#endif
	ddr.after(t->ddr_rd, t->ddr_we, t->ddr_addr, t->ddr_burst, t->ddr_din, t->ddr_be);
	t->clk = 1; t->eval();
#ifdef DC_SDRAM_PINS
	t->sd_dq_i = sdm.edge(t->sd_cmd, t->sd_ba, t->sd_a, t->sd_dq_o, t->sd_dq_oe);
#endif
#ifdef DC_TRACE
	if (fstw) fstw->dump(simPs + pSys / 2);
#endif
#ifdef DC_MEDIR
	medirSys();
#endif
	sysClocks++;
}
static void cpuEdge()
{
	t->clk_cpu = 0; t->eval();
	t->clk_cpu = 1; t->eval();
	cpuClocks++;
#ifdef DC_MEDIR
	medirCpu();
#endif
	if (t->dbg_ret_valid)
	{
		retired++;
		if (fPc && field >= pcFrom && field < pcTo) fprintf(fPc, "%d %llu %08X\n", field, (unsigned long long)cpuClocks, t->dbg_ret_pc);
	}
	if (t->dbg_exc_valid)
	{
		excCount++;
		if (maxExc && excCount == maxExc) { printf("SH-4: %llu excepciones, se corta la corrida (--max-exc)\n", (unsigned long long)excCount); stopNow = true; stopAfter = 0; }
		if (fExc && excCount < 100000)
			fprintf(fExc, "campo %d reloj %llu: excepción EXPEVT %03X en PC %08X, dirección %08X\n", field, (unsigned long long)cpuClocks, t->dbg_exc_ev, t->dbg_exc_pc, t->dbg_exc_aa);
	}
	if (t->dbg_scif_valid)
	{
		const char c = (char)t->dbg_scif_data;
		static std::string line;
		if (fScif) fputc(c, fScif);
		if (c == '\n') { printf("SCIF [campo %d]: %s\n", field, line.c_str()); if (!stopOn.empty() && line.find(stopOn) != std::string::npos) stopNow = true; line.clear(); } else if (c != '\r') line += c;
	}
}
// avanza un flanco; devuelve true si fue del reloj del sistema
#ifdef DC_MAP_DREAMCAST
// el disco (--gdi): lo que hará Main_MiSTer con hps/dc_disc.cpp: el bloque de información una vez (como un ioctl) y
// cada pedido de bloques de hps_io (DcDisc::read_blocks: datos o audio de CD) tras una espera, un byte por reloj
static DcDisc disc;
static std::vector<u8> discInfo;
static int discSt = 0, discIdx = 0, discWait = 0, discReads = 0;
static int discAt = 0;                   // --gdi-at: el campo en que se mete el disco (0: desde el encendido)
static u8 discBuf[64 * 512];
static int discLen = 0;
static const int DISC_WAIT = 20000;      // relojes del sistema entre el pedido y los datos (unos 0,25 ms)
static void discTick()
{
	if (discInfo.empty()) return;
	if (field < discAt) return;           // (sin disco todavía: como "Load disc" con la consola ya andando)
	t->disc_info_we = 0; t->disc_bwr = 0;
	switch (discSt)
	{
	case 0:     // el bloque de información, byte a byte
		t->disc_info_we = 1; t->disc_info_addr = discIdx; t->disc_info_data = discInfo[discIdx];
		if (++discIdx == DC_DISC_INFO_SIZE) { discSt = 1; t->disc_in = 1; }
		break;
	case 1:
		if (t->disc_rd) { discLen = (t->disc_cnt + 1) * 512; disc.read_blocks(t->disc_lba, t->disc_cnt + 1, discBuf); discReads++; discWait = DISC_WAIT; discSt = 2; }
		break;
	case 2:
		if (--discWait == 0) { t->disc_ack = 1; discIdx = 0; discSt = 3; }
		break;
	case 3:
		t->disc_bwr = 1; t->disc_baddr = discIdx; t->disc_bdata = discBuf[discIdx];
		if (++discIdx == discLen) discSt = 4;
		break;
	default:
		t->disc_ack = 0; discSt = 1;
		break;
	}
}
#endif

static bool step()
{
	if (nextCpu < nextSys) { simPs = nextCpu; cpuEdge(); nextCpu += pCpu; return false; }
	simPs = nextSys; sysEdge(); nextSys += pSys;
#ifdef DC_MAP_DREAMCAST
	discTick();
#endif
	return true;
}

static bool readFile(const std::string& n, std::vector<u8>& d)
{
	FILE* f = fopen(n.c_str(), "rb");
	if (!f) return false;
	fseek(f, 0, SEEK_END); d.resize(ftell(f)); fseek(f, 0, SEEK_SET);
	const bool ok = fread(d.data(), 1, d.size(), f) == d.size();
	fclose(f);
	return ok;
}

// lo que el HPS deja en la DDR3 antes de soltar la máquina: (dirección de byte, contenido)
struct Blob { u64 at; std::vector<u8> d; std::string what; };
static std::vector<Blob> blobs;

// carga por el puerto del cargador (ld_*), como Main_MiSTer por ioctl: una palabra de 64 bits por reloj libre
static void hpsLoad()
{
	u64 words = 0;
	for (auto& b : blobs)
	{
		const u64 n = (b.d.size() + 7) / 8;
		for (u64 w = 0; w < n; w++)
		{
			u64 v = 0; u8 be = 0;
			for (int k = 0; k < 8; k++) { const u64 o = w * 8 + k; if (o < b.d.size()) { v |= (u64)b.d[o] << (8 * k); be |= 1 << k; } }
			t->ld_addr = (u32)((b.at >> 3) + w) & 0x3FFFFFF; t->ld_data = v; t->ld_be = be; t->ld_we = 1;
			do { while (!step()) {} } while (t->ld_busy);
			words++;
		}
	}
	t->ld_we = 0;
	for (int i = 0; i < 200; i++) step();
	printf("HPS: %llu palabras cargadas por el puerto del cargador en %llu relojes\n", (unsigned long long)words, (unsigned long long)sysClocks);
}

static void writeFbPng(const std::string& n)
{
	std::vector<u8> img(640 * 480 * 3);
	for (int y = 0; y < 480; y++)
		for (int x = 0; x < 640; x++)
		{
			const u32 p = ddr.rd32(FB_AT + (u64)y * 4096 + 4 * x);
			u8* q = &img[(y * 640 + x) * 3]; q[0] = p >> 16; q[1] = p >> 8; q[2] = p;
		}
	png_write(n, 640, 480, img.data());
}

static void dumpRegion(const std::string& name, u64 at, u64 len)
{
	FILE* f = fopen(name.c_str(), "wb");
	if (!f) return;
	for (u64 a = 0; a < len; a += 8) { const u64 w = ddr.word((u32)((at + a) >> 3)); fwrite(&w, 8, 1, f); }
	fclose(f);
	printf("campo %d: %s escrito\n", field, name.c_str());
}

// estado del banco (todo lo que no es el RTL); el RTL va aparte con VerilatedSave/Restore
static int stateField(StateFile& st, VideoCapture& vc, WavWriter& ww, u64& nextSample)
{
	st.tag("dcsim-1");
	st.io(sysClocks); st.io(cpuClocks); st.io(simPs); st.io(nextCpu); st.io(nextSys); st.io(pCpu); st.io(pSys);
	st.io(retired); st.io(excCount); st.io(hpsPct); st.io(hpsLen); st.io(hpsLeft); st.io(field); st.io(nextSample);
	st.tag("ddr3");
	st.io(ddr.lat); st.io(ddr.busyPct); st.io(ddr.rng); st.io(ddr.rdBeats); st.io(ddr.wrBeats); st.io(ddr.pages);
	st.io(ddr.busy); st.io(ddr.doutReady); st.io(ddr.dout); st.io(ddr.wleft); st.io(ddr.waddr);
	{
		uint64_t n = ddr.rq.size(); st.io(n);
		if (!st.writing) ddr.rq.resize(n);
		for (auto& r : ddr.rq) { st.io(r.data); st.io(r.left); st.io(r.wait); st.io(r.at); }
	}
#ifdef DC_SDRAM_PINS
	st.tag("sdram");
	st.io(sdm.rdcap); st.io(sdm.bl); st.io(sdm.refFirst); st.io(sdm.refRun); st.io(sdm.mem); st.io(sdm.cyc); st.io(sdm.modeOk);
	st.io(sdm.initRefs); st.io(sdm.errors); st.io(sdm.firstErr); st.io(sdm.nAct); st.io(sdm.nRd); st.io(sdm.nWr); st.io(sdm.nPre);
	st.io(sdm.nRef); st.io(sdm.bank); st.io(sdm.tRef); st.io(sdm.tMrs); st.io(sdm.tRw); st.io(sdm.lastRef); st.io(sdm.rq);
	st.io(sdm.rdBusFrom); st.io(sdm.rdBusTo); st.io(sdm.wLeft); st.io(sdm.wBank); st.io(sdm.wRow); st.io(sdm.wCol); st.io(sdm.rdFirst);
#endif
	st.tag("video");
	vc.state(st);
	(void)ww;
	st.tag("fin");
	return st.ok;
}
static bool saveState(const std::string& n, VideoCapture& vc, WavWriter& ww, u64& ns)
{
#ifdef DC_SAVABLE
	VerilatedSave os; os.open((n + ".rtl").c_str()); os << *t; os.close();
#else
	fprintf(stderr, "este binario se compiló sin SAVABLE: no puede guardar estados\n"); return false;
#endif
	StateFile st; if (!st.open(n + ".banco", true)) return false;
	const bool ok = stateField(st, vc, ww, ns); st.close();
	printf("campo %d: estado guardado en %s.rtl y %s.banco\n", field, n.c_str(), n.c_str());
	return ok;
}
static bool loadState(const std::string& n, VideoCapture& vc, WavWriter& ww, u64& ns)
{
#ifdef DC_SAVABLE
	VerilatedRestore is; is.open((n + ".rtl").c_str()); is >> *t; is.close();
#else
	fprintf(stderr, "este binario se compiló sin SAVABLE: no puede cargar estados\n"); return false;
#endif
	StateFile st; if (!st.open(n + ".banco", false)) { fprintf(stderr, "no se puede abrir %s.banco\n", n.c_str()); return false; }
	const bool ok = stateField(st, vc, ww, ns); st.close();
	if (ok) printf("estado %s cargado: campo %d, reloj %llu\n", n.c_str(), field, (unsigned long long)sysClocks);
	return ok;
}

static void usage()
{
	puts(
"dcsim: simulador del core de Dreamcast para MiSTer (Verilator)\n"
"Carga (el HPS):\n"
"  --bios f          BIOS (volcado propio; nunca va al repo)     --flash f   flash de 128 KB\n"
"  --image f         imagen cruda de DDR3 desde 0x24000000 (en el mapa de Dreamcast: BIOS y flash; en el de\n"
"                    compatibilidad: cabecera AWG1 + BIOS + cartucho)\n"
"  --exe f           programa SH-4 (.elf o .bin en 0x8C010000) con el arranque mínimo (--stub stub.bin)\n"
"  --load hps|prefill  por el puerto del cargador (como el ARM) o directo en la DDR3 (por defecto prefill)\n"
"Corrida:\n"
"  --fields n        campos de video a simular (por defecto 120)   --clocks n   tope de relojes del sistema\n"
"  --cpu-mhz f       reloj del SH-4 (72)    --sys-mhz f   reloj del sistema (81)\n"
"  --ddr-lat n       latencia de lectura DDR3 en relojes (20)   --ddr-busy pct  ocupación aleatoria (10)\n"
"  --hps-traffic pct len   ráfagas del ARM ocupando la DDR3: pct %% del tiempo, len relojes cada una\n"
"  --spg-fast        acelera las esperas del generador de sincronía hasta que el renderizador dibuje\n"
"  --maple f         guion de mandos por campo (ver inc/maple_script.h)\n"
"  --rtc s|now       hora del reloj del AICA al arrancar (segundos desde 1950, o la del equipo), como MiSTer;\n"
"  --fdiv antes|nueva  con FDIV_AB=1 en build.sh: de cuál de las dos divisiones toma la CPU el resultado (la nueva)\n"
"  --flash-time      con --rtc: la hora también en la configuración del sistema de la flash (lo que hacía la opción\n"
"                    del OSD \"MiSTer time to flash\", quitada del core en la v0.3)\n"
"  --reset-at n      el reset del OSD al empezar el campo n (como Dreamcast.sv: rst unos 5000 relojes; DDR3 y reloj siguen)\n"
"  --cable vga|rgb|compuesto  lo que el puerto A le dice a la BIOS (por defecto compuesto)\n"
"  --vmu             un VMU en la ranura 1 del mando del puerto A (holly_maple.sv; su memoria en la DDR3 empieza en ceros)\n"
"  --vmu-file f      lo mismo, con su memoria cargada de f (128 KB, como boot2.vhd; tools/vmu_blank.py hace uno vacío)\n"
"  +vmusd=f          el VMU del puerto A desde la SD como en la placa: dc_vmu_sd.sv monta f (boot2.vhd en hexadecimal,\n"
"                    un byte por línea) por el puerto prestado de Maple y guarda lo escrito en f.out (tb_dc_top.sv)\n"
"Salidas (en --out dir, por defecto dcsim_out):\n"
"  --every n         PNG de la salida de video cada n campos     --fb   además PNG del frame buffer\n"
"  --video           video.mp4 de la salida de video (ffmpeg)    --wav  audio.wav\n"
"  --trace-pc a b    cada PC retirado en los campos [a,b)        --trace-regs a b  accesos a registros en [a,b)\n"
"  --fst a b         ondas FST en los campos [a,b) (solo binario dcsim_trace)\n"
"  --dump n zona     vuelca main|vram|snd|flash|all en el campo n\n"
"  --gdi f           un disco GDI o CHD en el lector (hps/dc_disc.cpp hace de Main_MiSTer)\n"
"  --gdi-at n        con --gdi: el disco entra al empezar el campo n (como \"Load disc\" con la BIOS ya andando)\n"
"  --stats n         informe de velocidad cada n campos (30)\n"
"  --until texto     termina cuando el SCIF imprime una línea con ese texto (pruebas)\n"
"  --after n         con --until: sigue n campos más (para ver la imagen que queda)\n"
"  --max-exc n       termina si el SH-4 toma n excepciones (un programa atascado en errores)\n"
"Estados (para no repetir lo lento):\n"
"  --save-at n pref  guarda el estado completo al terminar el campo n en pref.rtl y pref.banco\n"
"  --restore pref    arranca desde un estado guardado (la carga del HPS se omite); --fields cuenta desde allí\n");
}

int main(int argc, char** argv)
{
	Verilated::commandArgs(argc, argv);
	int fields = 120, every = 0, statsEvery = 30;
	u64 maxClocks = ~0ull;
	bool hpsMode = false, fbPng = false, video = false, wav = false, spgFast = false;
	bool fdivOld = false;       // --fdiv antes|nueva (FDIV_AB=1 en build.sh)
	std::string biosF, flashF, imageF, exeF, stubF, mapleF, savePref, loadPref, gdiF;
	int saveAt = -1;
	int cable = 3;                            // compuesto, como la mayoría de las consolas
	int vmuMask = 0;                          // --vmu
	std::string vmuF;                         // --vmu-file
	std::vector<std::pair<int, std::string>> dumps;
	for (int i = 1; i < argc; i++)
	{
		const std::string a = argv[i];
		auto nx = [&]() -> const char* { if (i + 1 >= argc) { fprintf(stderr, "falta el valor de %s\n", a.c_str()); exit(2); } return argv[++i]; };
		if (a == "--help" || a == "-h") { usage(); return 0; }
		else if (a == "--bios") biosF = nx();
		else if (a == "--flash") flashF = nx();
		else if (a == "--image") imageF = nx();
		else if (a == "--gdi") gdiF = nx();
		else if (a == "--gdi-at") discAt = atoi(nx());
		else if (a == "--exe") exeF = nx();
		else if (a == "--stub") stubF = nx();
		else if (a == "--load") hpsMode = !strcmp(nx(), "hps");
		else if (a == "--fields") fields = atoi(nx());
		else if (a == "--clocks") maxClocks = strtoull(nx(), nullptr, 0);
		else if (a == "--cpu-mhz") pCpu = (u64)(1e6 / atof(nx()));
		else if (a == "--sys-mhz") pSys = (u64)(1e6 / atof(nx()));
		else if (a == "--ddr-lat") ddr.lat = atoi(nx());
		else if (a == "--ddr-busy") ddr.busyPct = atoi(nx());
		else if (a == "--hps-traffic") { hpsPct = atoi(nx()); hpsLen = atoi(nx()); }
		else if (a == "--spg-fast") spgFast = true;
		else if (a == "--maple") mapleF = nx();
		else if (a == "--out") outDir = nx();
		else if (a == "--every") every = atoi(nx());
		else if (a == "--fb") fbPng = true;
		else if (a == "--video") video = true;
		else if (a == "--wav") wav = true;
		else if (a == "--trace-pc") { pcFrom = atoi(nx()); pcTo = atoi(nx()); }
		else if (a == "--trace-regs") { regFrom = atoi(nx()); regTo = atoi(nx()); }
		else if (a == "--fst") { fstFrom = atoi(nx()); fstTo = atoi(nx()); }
		else if (a == "--dump") { const int f = atoi(nx()); dumps.push_back({f, nx()}); }
		else if (a == "--stats") statsEvery = atoi(nx());
		else if (a == "--until") stopOn = nx();
		else if (a == "--after") stopAfter = atoi(nx());
		else if (a == "--max-exc") maxExc = strtoull(nx(), nullptr, 0);
		else if (a == "--save-at") { saveAt = atoi(nx()); savePref = nx(); }
		else if (a == "--fdiv") fdivOld = !strcmp(nx(), "antes");
		else if (a == "--restore")
		{
			loadPref = nx();
#ifdef DC_MEDIR
			mdPart[0] = mdPart[1] = mdPart[2] = true;
#endif
		}
		else if (a == "--flash-time") flashTime = true;
		else if (a == "--reset-at") resetAt = std::stoi(nx());
		else if (a == "--rtc") { const std::string c = nx(); rtcSet = c == "now" ? (long long)time(nullptr) + 631152000LL : std::stoll(c); }
		else if (a == "--vmu") vmuMask = 1;
		else if (a == "--vmu-file") { vmuMask = 1; vmuF = nx(); }
		else if (a == "--cable") { const std::string c = nx(); cable = c == "vga" ? 0 : c == "rgb" ? 2 : 3; }
		else if (a[0] == '+') ;   // argumentos de Verilator
		else { fprintf(stderr, "opción desconocida %s (--help)\n", a.c_str()); return 2; }
	}
	mkdir(outDir.c_str(), 0755);
	mkdir((outDir + "/frames").c_str(), 0755);
	fScif = fopen((outDir + "/scif.log").c_str(), "wb");
	fExc = fopen((outDir + "/exc.log").c_str(), "w");
	if (pcFrom >= 0) fPc = fopen((outDir + "/pc.trace").c_str(), "w");
	if (regFrom >= 0) fRegs = fopen((outDir + "/regs.trace").c_str(), "w");
	std::vector<MapleEvent> maple;
	if (!mapleF.empty()) maple = maple_load(mapleF);

	// ---- lo que el HPS deja en la DDR3
	std::vector<u8> hdr(0x40, 0);
	memcpy(hdr.data(), "AWG1", 4);   // cabecera del modo de compatibilidad (aw_sys.sv): "AWG1", clave, tamaño
	std::vector<u8> d;
#ifdef DC_MAP_DREAMCAST
	if (!gdiF.empty())
	{
		std::string e;
		if (!disc.open(gdiF, &e)) { fprintf(stderr, "disco: %s\n", e.c_str()); return 2; }
		discInfo.resize(DC_DISC_INFO_SIZE); disc.info(discInfo.data());
		for (auto& tr : disc.track_list()) printf("disco: pista %d FAD %u, %u sectores de %d bytes%s\n", tr.number, tr.fad, tr.sectors, tr.size, tr.ctrl & 4 ? "" : " (audio)");
	}
#endif
	if (!imageF.empty())
	{
		if (!readFile(imageF, d)) { fprintf(stderr, "no se puede leer %s\n", imageF.c_str()); return 2; }
		blobs.push_back({HDR_AT, d, "imagen"});
	}
	else if (HAS_HDR) blobs.push_back({HDR_AT, hdr, "cabecera"});
	if (!biosF.empty() || !stubF.empty())
	{
		const std::string& bf = biosF.empty() ? stubF : biosF;
		if (!readFile(bf, d)) { fprintf(stderr, "no se puede leer %s\n", bf.c_str()); return 2; }
		if (d.size() > BIOS_LEN) { fprintf(stderr, "aviso: %s mide %zu bytes y la región de BIOS de este mapa %llu; se recorta\n",
			bf.c_str(), d.size(), (unsigned long long)BIOS_LEN); d.resize(BIOS_LEN); }
		std::vector<u8> bios = d;
		if (!exeF.empty() && biosF.empty())
		{	// el programa: en la RAM principal; su entrada en el arranque mínimo (offset 0x1FC)
			std::vector<u8> mainRam;
			u32 lo = ~0u, hi = 0;
			std::map<u32, u8> bytes;
			const u32 entry = sh4_load_exe(exeF, [&](u32 a, u8 v) { bytes[a] = v; lo = std::min(lo, a); hi = std::max(hi, a); });
			if (!entry) return 2;
			if (bios.size() < 0x200) bios.resize(0x200);
			for (int k = 0; k < 4; k++) bios[0x1FC + k] = (u8)(entry >> (8 * k));   // ENTRY del arranque mínimo
			mainRam.assign(hi - lo + 1, 0);
			for (auto& kv : bytes) mainRam[kv.first - lo] = kv.second;
			blobs.push_back({MAIN_AT + (lo & 0xFFFFFF), mainRam, "programa"});
			printf("programa %s: %u bytes en %08X, entrada %08X\n", exeF.c_str(), hi - lo + 1, lo | 0x80000000, entry);
		}
		blobs.push_back({BIOS_AT, bios, biosF.empty() ? "arranque mínimo" : "BIOS"});
	}
	if (!flashF.empty())
	{
		if (!readFile(flashF, d)) { fprintf(stderr, "no se puede leer %s\n", flashF.c_str()); return 2; }
		// con --flash-time, la hora en la configuración del sistema, como dc_flash_time.sv con su opción del OSD
		if (flashTime && rtcSet >= 0 && d.size() >= 0x20000)
		{
			auto crc = [](const u8* b) { unsigned n = 0xFFFF; for (int i = 0; i < 62; i++) { n ^= b[i] << 8; for (int k = 0; k < 8; k++) n = ((n & 0x8000) ? (n << 1) ^ 0x1021 : n << 1) & 0xFFFF; } return (~n) & 0xFFFF; };
			int last = -1;
			for (int i = 0; i < 256; i++) { const u8* b = &d[0x1C000 + i * 64]; if ((b[0] | b[1] << 8) == 5 && crc(b) == (unsigned)(b[62] | b[63] << 8)) last = i; }
			if (last >= 0)
			{
				u8* b = &d[0x1C000 + last * 64]; const u32 t = (u32)rtcSet;
				b[2] = t; b[3] = t >> 8; b[4] = t >> 16; b[5] = t >> 24;
				const unsigned c = crc(b); b[62] = c; b[63] = c >> 8;
				printf("flash: la hora %u en el bloque %d de la configuración del sistema\n", t, last);
			}
		}
		blobs.push_back({FLASH_AT, d, "flash"});
	}
	for (auto& b : blobs) printf("HPS: %s, %zu bytes en DDR3 %08llX\n", b.what.c_str(), b.d.size(), (unsigned long long)b.at);

	// la tabla de FSCA (rtl/fsca_quarter.hex) se lee con $readmemh desde la carpeta actual: enlazarla si no está
	if (access("fsca_quarter.hex", R_OK))
	{
		char exe[PATH_MAX]; const ssize_t n = readlink("/proc/self/exe", exe, sizeof exe - 1);
		if (n > 0) { exe[n] = 0; std::string d = exe; d = d.substr(0, d.rfind('/')) + "/fsca_quarter.hex"; if (symlink(d.c_str(), "fsca_quarter.hex")) {} }
	}
	t = new Vtb_dc_top;
#ifdef AW_SND_SDRAM
	// rtl/aica_sdram.sv programa ráfagas de una sola palabra (modo 0x220); con el valor por defecto del modelo (4, el de
	// rtl/sdram_main.sv) cada WRITE escribía cuatro medias palabras y la RAM de sonido quedaba con la mitad alta
	// repetida (la BIOS de Sega fallaba al cargar el programa del ARM). Empieza en ceros, como la DDR3 del modelo.
	sdm.bl = 1; sdm.clear();
#endif
#ifdef DC_TRACE
	Verilated::traceEverOn(true);
#endif
	t->pad_present = 0x1; t->spg_fast = spgFast; t->p240 = 0; t->audio_att = 0;
#ifdef DC_MAP_DREAMCAST
#ifdef DC_MEDIR
	t->med_on = 1;
#endif
	t->cable = cable; t->vmu = vmuMask; t->rtc_ld = 0; t->rtc_ld_val = rtcSet >= 0 ? (u32)rtcSet : 0; t->axis0 = t->axis1 = t->axis2 = t->axis3 = 0x80808080u;
#endif
	VideoCapture vc;
	WavWriter ww;
	u64 nextSample = 0;
	nextCpu = pCpu; nextSys = pSys;
	if (!loadPref.empty())
	{
		t->eval();      // los initial del modelo (tablas que el estado de un modelo anterior no trae)
		if (!loadState(loadPref, vc, ww, nextSample)) return 2;
		fields += field;
	}
	else
	{
		t->rst_mem = 1; t->rst = 1;
		for (int i = 0; i < 40; i++) step();
		t->rst_mem = 0;
		for (int i = 0; i < 40; i++) step();
		if (hpsMode) hpsLoad();
		else for (auto& b : blobs) for (size_t k = 0; k < b.d.size(); k++) ddr.wr8(b.at + k, b.d[k]);
		// el VMU del puerto A, como lo deja dc_vmu_sd.sv en la DDR3 (aw_pkg.sv CART_BASE, byte 0x24400000)
		if (!vmuF.empty())
		{
			std::vector<u8> v;
			if (!readFile(vmuF, v) || v.size() != 0x20000) { fprintf(stderr, "%s: no es un VMU de 128 KB\n", vmuF.c_str()); return 2; }
			for (size_t k = 0; k < v.size(); k++) ddr.wr8(0x24400000u + k, v[k]);
			printf("VMU: %s en DDR3 24400000\n", vmuF.c_str());
		}
		// la hora de MiSTer, como la manda Main_MiSTer al arrancar el core (Dreamcast.sv: dc_rtc.sv)
		if (rtcSet >= 0) { t->rtc_ld = 1; for (int i = 0; i < 4; i++) step(); t->rtc_ld = 0; for (int i = 0; i < 4; i++) step(); }
		t->rst = 0;
	}
#ifdef DC_FDIV_AB
	t->rootp->tb_dc_top__DOT__u_sys__DOT__u_cpu__DOT__u_core__DOT__u_int_pipe__DOT__u_fdiv__DOT__want = fdivOld;
	if (!loadPref.empty()) t->rootp->tb_dc_top__DOT__u_sys__DOT__u_cpu__DOT__u_core__DOT__u_int_pipe__DOT__u_fdiv__DOT__old = 1;  // termina la que iba
	printf("división de la CPU: la %s\n", fdivOld ? "de antes" : "nueva");
#else
	if (fdivOld) { fprintf(stderr, "--fdiv antes pide un simulador compilado con FDIV_AB=1\n"); return 2; }
#endif
	if (wav) ww.open(outDir + "/audio.wav", 44100);
	FILE* ff = nullptr;
	auto t0 = std::chrono::steady_clock::now(), tLast = t0;
	u64 lastSys = sysClocks, lastRet = retired;
	const int field0 = field;
	const u64 samplePs = 1000000000000ull / 44100;
	std::map<std::string, u64> regCount;
	u64 fieldClk0 = 0;
	printf("arranque: %d campos, SH-4 %.2f MHz, sistema %.2f MHz, DDR3 latencia %d ocupación %d%%%s\n", fields, 1e6 / pCpu, 1e6 / pSys,
		ddr.lat, ddr.busyPct, hpsMode ? ", carga por el HPS" : "");
	while (field < fields && sysClocks < maxClocks)
	{
		if (stopNow) { if (!stopAfter) break; fields = std::min(fields, field + stopAfter); stopAfter = 0; stopNow = false; stopOn.clear(); }
		if (!step()) continue;
		// el reset del OSD
		if (field == resetAt) { resetAt = -1; printf("reset del OSD en el campo %d\n", field); t->rst = 1; for (int i = 0; i < 5000; i++) step(); t->rst = 0; }
		// pads del guion
		t->pad0 = maple_at(maple, field, 0); t->pad1 = maple_at(maple, field, 1);
		t->pad2 = maple_at(maple, field, 2); t->pad3 = maple_at(maple, field, 3);
		if (t->dbg_reg)
		{
			const char* r = region(t->dbg_reg_addr);
			regCount[r]++;
			if (fRegs && field >= regFrom && field < regTo)
				fprintf(fRegs, "%d %llu PC=%08X %s %-5s %08X%s%08X\n", field, (unsigned long long)sysClocks, (u32)(t->dbg[7]),
					t->dbg_reg_we ? "W" : "R", r, t->dbg_reg_addr, t->dbg_reg_we ? " = " : "", t->dbg_reg_we ? t->dbg_reg_wdata : 0);
		}
		if (fRegs && t->dbg_ack && field >= regFrom && field < regTo) fprintf(fRegs, "%d %llu   -> %08X\n", field, (unsigned long long)sysClocks, t->dbg_rdata);
		if (wav && simPs >= nextSample) { ww.put((int16_t)t->audio_l, (int16_t)t->audio_r); nextSample += samplePs; }
		if (spgFast && t->spg_fast && (t->dbg[7] >> 24) == 0x8C) { t->spg_fast = 0; printf("la CPU llegó a la RAM principal: sincronía normal desde aquí\n"); }
		if (!vc.clock(sysClocks, t->ce_pix, t->hblank, t->vblank, t->field, t->rgb)) continue;

		// ---- fin de un campo
		field++;
#ifdef DC_TRACE
		if (field == fstFrom && !fstw)
		{
			fstw = new VerilatedFstC; t->trace(fstw, 99); fstw->open((outDir + "/wave.fst").c_str());
			printf("campo %d: grabando ondas en wave.fst\n", field);
		}
		if (field == fstTo && fstw) { fstw->close(); delete fstw; fstw = nullptr; printf("campo %d: wave.fst cerrado\n", field); }
#endif
		std::vector<u8> fr; int w, h; vc.frame(fr, w, h);
		if (every && field % every == 0)
		{
			char n[64]; snprintf(n, sizeof n, "/frames/f_%05d.png", field);
			png_write(outDir + n, w, h, fr.data());
			if (fbPng) { snprintf(n, sizeof n, "/frames/fb_%05d.png", field); writeFbPng(outDir + n); }
		}
		if (video)
		{
			if (!ff)
			{
				char cmd[512];
				snprintf(cmd, sizeof cmd, "ffmpeg -loglevel error -y -f rawvideo -pix_fmt rgb24 -s %dx%d -r 59.94 -i - -pix_fmt yuv420p -crf 18 '%s/video.mp4'",
					w, h, outDir.c_str());
				ff = popen(cmd, "w");
			}
			static std::vector<u8> fixed; fixed.assign((size_t)640 * 480 * 3, 0);   // tamaño fijo para el video
			for (int y = 0; y < std::min(h, 480); y++) memcpy(&fixed[(size_t)y * 640 * 3], &fr[(size_t)y * w * 3], (size_t)std::min(w, 640) * 3);
			if (ff) fwrite(fixed.data(), 1, fixed.size(), ff);
		}
		for (auto& dp : dumps)
			if (dp.first == field)
			{
				const std::string z = dp.second, base = outDir + "/mem_";
				if (z == "main" || z == "all") dumpRegion(base + "main_" + std::to_string(field) + ".bin", MAIN_AT, MAIN_LEN);
				if (z == "vram" || z == "all") dumpRegion(base + "vram_" + std::to_string(field) + ".bin", VRAM_AT, VRAM_LEN);
#ifdef AW_SND_SDRAM
				// la RAM de sonido vive en el módulo SDRAM (no en la DDR3)
				if (z == "snd" || z == "all")
				{
					const std::string nm = base + "snd_" + std::to_string(field) + ".bin";
					if (FILE* f = fopen(nm.c_str(), "wb"))
					{
						for (u32 a = 0; a < SND_LEN; a++)
						{
							// rtl/aica_sdram.sv: halfword h at bank h[21:20], row h[19:9], column h[8:0]
							const u32 h = a >> 1;
							const uint16_t v = sdm.mem[sdm.idx((int)((h >> 20) & 3), (int)((h >> 9) & 0x7FF), (int)(h & 511))];
							fputc((a & 1) ? (v >> 8) : (v & 0xFF), f);
						}
						fclose(f);
						printf("campo %d: %s escrito (del módulo SDRAM)\n", field, nm.c_str());
					}
				}
#else
				if (z == "snd" || z == "all") dumpRegion(base + "snd_" + std::to_string(field) + ".bin", SND_AT, SND_LEN);
#endif
				if (z == "flash" || z == "all") dumpRegion(base + "flash_" + std::to_string(field) + ".bin", FLASH_AT, FLASH_LEN);
			}
		if (statsEvery && field % statsEvery == 0)
		{
			auto now = std::chrono::steady_clock::now();
			const double dt = std::chrono::duration<double>(now - tLast).count();
			const double sysHz = (sysClocks - lastSys) / dt, mips = (retired - lastRet) / dt / 1e6;
			const double secField = dt / statsEvery, real = (double)(sysClocks - lastSys) * pSys * 1e-12 / dt;
			printf("campo %5d: %dx%d%s, PC %08X, %.0f relojes/s, %.3f MIPS simulados, %.1f s por campo (%.5f%% del tiempo real), "
				   "excepciones %llu, campo de %llu relojes y %d líneas\n", field, w, h, vc.interlaced ? "i" : "p", (u32)t->dbg[7], sysHz, mips,
				secField, real * 100, (unsigned long long)excCount, (unsigned long long)vc.fieldPeriodClk, vc.lastLines);
			printf("    registros:");
			for (auto& kv : regCount) printf(" %s %llu", kv.first.c_str(), (unsigned long long)kv.second);
			printf("\n");
			fflush(stdout);
			tLast = now; lastSys = sysClocks; lastRet = retired; regCount.clear();
		}
		(void)fieldClk0;
		if (field == saveAt) saveState(savePref, vc, ww, nextSample);
	}
	std::vector<u8> fr; int w, h; vc.frame(fr, w, h);
	png_write(outDir + "/frames/last.png", w, h, fr.data());
	if (fbPng) writeFbPng(outDir + "/frames/fb_last.png");
	if (ff) pclose(ff);
	ww.close();
	const double total = std::chrono::duration<double>(std::chrono::steady_clock::now() - t0).count();
	const u64 lastSysAll = 0, lastRetAll = 0;   // (cuentas desde el arranque: un estado cargado trae las suyas)
	FILE* js = fopen((outDir + "/stats.json").c_str(), "w");
	if (js)
	{
		fprintf(js, "{\n  \"campos\": %d,\n  \"relojes_sistema\": %llu,\n  \"relojes_cpu\": %llu,\n  \"instrucciones\": %llu,\n"
			"  \"excepciones\": %llu,\n  \"segundos\": %.2f,\n  \"relojes_por_segundo\": %.0f,\n  \"mips_simulados\": %.4f,\n"
			"  \"segundos_por_campo\": %.3f,\n  \"ddr3_lecturas\": %llu,\n  \"ddr3_escrituras\": %llu,\n  \"video\": \"%dx%d%s\"\n}\n",
			field, (unsigned long long)sysClocks, (unsigned long long)cpuClocks, (unsigned long long)retired, (unsigned long long)excCount,
			total, (sysClocks - lastSysAll) / total, (retired - lastRetAll) / total / 1e6, field > field0 ? total / (field - field0) : 0.0, (unsigned long long)ddr.rdBeats,
			(unsigned long long)ddr.wrBeats, w, h, vc.interlaced ? "i" : "p");
		fclose(js);
	}
#ifdef DC_MAP_DREAMCAST
	if (!discInfo.empty()) printf("disco: %d sectores leídos\n", discReads);
#endif
#ifdef DC_MEDIR
	printf("medir: %d ventanas comparadas, %d distintas\n", mdWin, mdBad);
#endif
	printf("fin: %d campos, %llu relojes del sistema, %llu instrucciones, %.1f s (%.1f s por campo), PC final %08X\n", field,
		(unsigned long long)sysClocks, (unsigned long long)retired, total, field > field0 ? total / (field - field0) : 0.0, (u32)t->dbg[7]);
#ifdef DC_TRACE
	if (fstw) fstw->close();
#endif
	for (FILE* f : {fScif, fPc, fRegs, fExc}) if (f) fclose(f);
	t->final();
	delete t;
	return 0;
}
