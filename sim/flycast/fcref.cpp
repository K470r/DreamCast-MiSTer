// fcref.cpp: frontend libretro sin ventana para Flycast, la referencia contra la que se comparan los cuadros del
// simulador. Carga flycast_libretro.so (compilado aparte, build_flycast.sh), crea un contexto OpenGL sin pantalla con
// EGL (Mesa llvmpipe), corre N cuadros y guarda cada cuadro en PNG y el audio en WAV, con el mismo guion de mandos y
// los mismos nombres de archivo que dcsim, para que tools/compare_flycast.py los empareje.
//
//   fcref --core flycast_libretro.so --content prog.elf|juego.gdi [--system dir_con_dc/] [--frames n] [--every n]
//         [--out dir] [--wav] [--maple guion] [--hle] [--res 640x480]
//   --content - : sin disco (la BIOS propia de --system arranca sola, como la consola con la tapa cerrada y vacía)
// Sin --system (o sin dc_boot.bin dentro de <dir>/dc/) Flycast usa su BIOS HLE (reios), que arranca ELF directo.
// Este programa es propio (GPL-3); Flycast (GPL-2) solo se carga como biblioteca externa, no se copia código suyo.
#include <EGL/egl.h>
#include <EGL/eglext.h>
#include <GL/gl.h>
#include <GL/glext.h>
#include <dlfcn.h>
#include <cstdarg>
#include <cstdio>
#include <cstdlib>
#include <cstring>
#include <map>
#include <string>
#include <sys/stat.h>
#include <vector>
#include "libretro.h"
#include "../dc/inc/maple_script.h"
#include "../dc/inc/png_writer.h"
#include "../dc/inc/wav_writer.h"

static std::map<std::string, std::string> opts;
static std::string sysDir = ".", saveDir = "/tmp", outDir = "fcref_out";
static retro_hw_render_callback hw;
static GLuint fbo, colorTex, depthRb;
static int frameNo, every = 1;
static WavWriter wav;
static std::vector<MapleEvent> maple;
static double fps = 59.94, sampleRate = 44100;
static bool wantWav;
static unsigned fbW = 1280, fbH = 960;

typedef void (*PFNGLGENFRAMEBUFFERS)(GLsizei, GLuint*);
static PFNGLGENFRAMEBUFFERSPROC pGenFramebuffers;
static PFNGLBINDFRAMEBUFFERPROC pBindFramebuffer;
static PFNGLFRAMEBUFFERTEXTURE2DPROC pFramebufferTexture2D;
static PFNGLGENRENDERBUFFERSPROC pGenRenderbuffers;
static PFNGLBINDRENDERBUFFERPROC pBindRenderbuffer;
static PFNGLRENDERBUFFERSTORAGEPROC pRenderbufferStorage;
static PFNGLFRAMEBUFFERRENDERBUFFERPROC pFramebufferRenderbuffer;
static PFNGLCHECKFRAMEBUFFERSTATUSPROC pCheckFramebufferStatus;

static void logcb(enum retro_log_level level, const char* fmt, ...)
{
	if (level < RETRO_LOG_WARN && !getenv("FCREF_VERBOSE")) return;
	va_list ap; va_start(ap, fmt); fprintf(stderr, "[flycast] "); vfprintf(stderr, fmt, ap); va_end(ap);
}
static uintptr_t getFb() { return fbo; }
static retro_proc_address_t getProc(const char* sym) { return (retro_proc_address_t)eglGetProcAddress(sym); }

static bool env(unsigned cmd, void* data)
{
	switch (cmd)
	{
	case RETRO_ENVIRONMENT_GET_LOG_INTERFACE: ((retro_log_callback*)data)->log = logcb; return true;
	case RETRO_ENVIRONMENT_GET_SYSTEM_DIRECTORY: *(const char**)data = sysDir.c_str(); return true;
	case RETRO_ENVIRONMENT_GET_SAVE_DIRECTORY: *(const char**)data = saveDir.c_str(); return true;
	case RETRO_ENVIRONMENT_GET_CORE_ASSETS_DIRECTORY: *(const char**)data = saveDir.c_str(); return true;
	case RETRO_ENVIRONMENT_SET_PIXEL_FORMAT: return *(retro_pixel_format*)data == RETRO_PIXEL_FORMAT_XRGB8888;
	case RETRO_ENVIRONMENT_GET_PREFERRED_HW_RENDER: *(unsigned*)data = RETRO_HW_CONTEXT_OPENGL_CORE; return true;
	case RETRO_ENVIRONMENT_SET_HW_RENDER:
	{
		retro_hw_render_callback* h = (retro_hw_render_callback*)data;
		if (h->context_type != RETRO_HW_CONTEXT_OPENGL_CORE && h->context_type != RETRO_HW_CONTEXT_OPENGL) return false;
		h->get_current_framebuffer = getFb; h->get_proc_address = getProc;
		hw = *h;
		return true;
	}
	case RETRO_ENVIRONMENT_GET_VARIABLE:
	{
		retro_variable* v = (retro_variable*)data;
		auto it = opts.find(v->key);
		v->value = it == opts.end() ? nullptr : it->second.c_str();
		return it != opts.end();
	}
	case RETRO_ENVIRONMENT_GET_VARIABLE_UPDATE: *(bool*)data = false; return true;
	case RETRO_ENVIRONMENT_GET_CAN_DUPE: *(bool*)data = true; return true;
	case RETRO_ENVIRONMENT_GET_INPUT_BITMASKS: return true;
	case RETRO_ENVIRONMENT_GET_CORE_OPTIONS_VERSION: *(unsigned*)data = 0; return true;
	case RETRO_ENVIRONMENT_SET_GEOMETRY: case RETRO_ENVIRONMENT_SET_SYSTEM_AV_INFO: return true;
	default: return false;
	}
}

static int nValid, nSoft, nDupe;
static void videoRefresh(const void* data, unsigned w, unsigned h, size_t pitch)
{
	frameNo++;
	if (data == RETRO_HW_FRAME_BUFFER_VALID) nValid++; else if (data) nSoft++; else nDupe++;
	if (!every || frameNo % every) return;
	std::vector<uint8_t> rgb((size_t)w * h * 3);
	if (data == RETRO_HW_FRAME_BUFFER_VALID)
	{
		std::vector<uint8_t> rgba((size_t)w * h * 4);
		pBindFramebuffer(GL_FRAMEBUFFER, fbo);
		glReadPixels(0, 0, w, h, GL_RGBA, GL_UNSIGNED_BYTE, rgba.data());
		for (unsigned y = 0; y < h; y++)
			for (unsigned x = 0; x < w; x++)
			{
				const uint8_t* s = &rgba[((size_t)(hw.bottom_left_origin ? h - 1 - y : y) * w + x) * 4];
				memcpy(&rgb[((size_t)y * w + x) * 3], s, 3);
			}
	}
	else if (data)
		for (unsigned y = 0; y < h; y++)
			for (unsigned x = 0; x < w; x++)
			{
				const uint32_t p = ((const uint32_t*)((const uint8_t*)data + y * pitch))[x];
				uint8_t* d = &rgb[((size_t)y * w + x) * 3]; d[0] = p >> 16; d[1] = p >> 8; d[2] = p;
			}
	else return;   // cuadro repetido
	char n[64]; snprintf(n, sizeof n, "/frames/f_%05d.png", frameNo);
	png_write(outDir + n, w, h, rgb.data());
}
static void audioSample(int16_t l, int16_t r) { if (wantWav) wav.put(l, r); }
static size_t audioBatch(const int16_t* d, size_t frames) { if (wantWav) for (size_t i = 0; i < frames; i++) wav.put(d[2 * i], d[2 * i + 1]); return frames; }
static void inputPoll() {}
static int16_t inputState(unsigned port, unsigned dev, unsigned idx, unsigned id)
{
	if (dev != RETRO_DEVICE_JOYPAD || port > 3) return 0;
	// los mismos nombres del guion de dcsim (inc/maple_script.h) llevados a los botones de RetroPad
	const uint16_t b = maple_at(maple, frameNo, (int)port);
	auto has = [&](const char* n) { return (b & maple_bit(n)) != 0; };
	if (id == RETRO_DEVICE_ID_JOYPAD_MASK)
	{
		int16_t m = 0;
		for (unsigned k = 0; k < 16; k++) m |= inputState(port, dev, idx, k) ? (1 << k) : 0;
		return m;
	}
	switch (id)
	{
	case RETRO_DEVICE_ID_JOYPAD_A: return has("A"); case RETRO_DEVICE_ID_JOYPAD_B: return has("B");
	case RETRO_DEVICE_ID_JOYPAD_X: return has("X"); case RETRO_DEVICE_ID_JOYPAD_Y: return has("Y");
	case RETRO_DEVICE_ID_JOYPAD_START: return has("START"); case RETRO_DEVICE_ID_JOYPAD_UP: return has("UP");
	case RETRO_DEVICE_ID_JOYPAD_DOWN: return has("DOWN"); case RETRO_DEVICE_ID_JOYPAD_LEFT: return has("LEFT");
	case RETRO_DEVICE_ID_JOYPAD_RIGHT: return has("RIGHT");
	}
	return 0;
}

static bool initGl()
{
	EGLDisplay dpy = EGL_NO_DISPLAY;
	auto getPlat = (PFNEGLGETPLATFORMDISPLAYEXTPROC)eglGetProcAddress("eglGetPlatformDisplayEXT");
	if (getPlat) dpy = getPlat(EGL_PLATFORM_SURFACELESS_MESA, EGL_DEFAULT_DISPLAY, nullptr);
	if (dpy == EGL_NO_DISPLAY) dpy = eglGetDisplay(EGL_DEFAULT_DISPLAY);
	EGLint maj, min;
	if (!eglInitialize(dpy, &maj, &min)) { fprintf(stderr, "EGL: no se pudo iniciar\n"); return false; }
	eglBindAPI(EGL_OPENGL_API);
	const EGLint cfgAttr[] = {EGL_SURFACE_TYPE, EGL_PBUFFER_BIT, EGL_RENDERABLE_TYPE, EGL_OPENGL_BIT, EGL_NONE};
	EGLConfig cfg; EGLint n = 0;
	eglChooseConfig(dpy, cfgAttr, &cfg, 1, &n);
	const EGLint ctxAttr[] = {EGL_CONTEXT_MAJOR_VERSION, (EGLint)(hw.version_major ? hw.version_major : 3),
		EGL_CONTEXT_MINOR_VERSION, (EGLint)hw.version_minor,
		EGL_CONTEXT_OPENGL_PROFILE_MASK, hw.context_type == RETRO_HW_CONTEXT_OPENGL_CORE ? EGL_CONTEXT_OPENGL_CORE_PROFILE_BIT : EGL_CONTEXT_OPENGL_COMPATIBILITY_PROFILE_BIT,
		EGL_NONE};
	EGLContext ctx = eglCreateContext(dpy, n ? cfg : nullptr, EGL_NO_CONTEXT, ctxAttr);
	if (ctx == EGL_NO_CONTEXT) { fprintf(stderr, "EGL: no se pudo crear el contexto OpenGL %d.%d\n", hw.version_major, hw.version_minor); return false; }
	if (!eglMakeCurrent(dpy, EGL_NO_SURFACE, EGL_NO_SURFACE, ctx)) { fprintf(stderr, "EGL: eglMakeCurrent falló\n"); return false; }
#define LD(v, n) v = (decltype(v))eglGetProcAddress(n)
	LD(pGenFramebuffers, "glGenFramebuffers"); LD(pBindFramebuffer, "glBindFramebuffer"); LD(pFramebufferTexture2D, "glFramebufferTexture2D");
	LD(pGenRenderbuffers, "glGenRenderbuffers"); LD(pBindRenderbuffer, "glBindRenderbuffer"); LD(pRenderbufferStorage, "glRenderbufferStorage");
	LD(pFramebufferRenderbuffer, "glFramebufferRenderbuffer"); LD(pCheckFramebufferStatus, "glCheckFramebufferStatus");
	glGenTextures(1, &colorTex); glBindTexture(GL_TEXTURE_2D, colorTex);
	glTexImage2D(GL_TEXTURE_2D, 0, GL_RGBA8, fbW, fbH, 0, GL_RGBA, GL_UNSIGNED_BYTE, nullptr);
	pGenFramebuffers(1, &fbo); pBindFramebuffer(GL_FRAMEBUFFER, fbo);
	pFramebufferTexture2D(GL_FRAMEBUFFER, GL_COLOR_ATTACHMENT0, GL_TEXTURE_2D, colorTex, 0);
	pGenRenderbuffers(1, &depthRb); pBindRenderbuffer(GL_RENDERBUFFER, depthRb);
	pRenderbufferStorage(GL_RENDERBUFFER, GL_DEPTH24_STENCIL8, fbW, fbH);
	pFramebufferRenderbuffer(GL_FRAMEBUFFER, GL_DEPTH_STENCIL_ATTACHMENT, GL_RENDERBUFFER, depthRb);
	if (pCheckFramebufferStatus(GL_FRAMEBUFFER) != GL_FRAMEBUFFER_COMPLETE) { fprintf(stderr, "GL: FBO incompleto\n"); return false; }
	fprintf(stderr, "GL: %s, %s\n", glGetString(GL_RENDERER), glGetString(GL_VERSION));
	return true;
}

int main(int argc, char** argv)
{
	std::string core, content, mapleF;
	int frames = 120;
	std::vector<uint32_t> peeks;   // --peek dir: muestra la palabra de la RAM principal al final (depuración)
	bool hle = true;
	opts["reicast_system"] = "dreamcast";
	opts["reicast_internal_resolution"] = "640x480";
	opts["reicast_threaded_rendering"] = "disabled";   // determinista: un cuadro por retro_run
	opts["reicast_cable_type"] = "TV (Composite)";
	opts["reicast_region"] = "USA";
	opts["reicast_enable_dsp"] = "enabled";
	opts["reicast_emulate_framebuffer"] = "enabled";   // el frame buffer completo, como el chip (y muestra los que llena la CPU)
	opts["reicast_alpha_sorting"] = "per-pixel (accurate)";
	for (int i = 1; i < argc; i++)
	{
		const std::string a = argv[i];
		auto nx = [&]() -> const char* { if (i + 1 >= argc) exit(2); return argv[++i]; };
		if (a == "--core") core = nx();
		else if (a == "--content") content = nx();
		else if (a == "--system") { sysDir = nx(); hle = false; }
		else if (a == "--hle") hle = true;
		else if (a == "--frames") frames = atoi(nx());
		else if (a == "--every") every = atoi(nx());
		else if (a == "--out") outDir = nx();
		else if (a == "--wav") wantWav = true;
		else if (a == "--maple") mapleF = nx();
		else if (a == "--res") opts["reicast_internal_resolution"] = nx();
		else if (a == "--peek") peeks.push_back((uint32_t)strtoul(nx(), nullptr, 16));
		else if (a == "--opt") {   // reicast_<opción>=<valor> (Flycast conserva el prefijo antiguo reicast_)
			 std::string kv = nx(); auto p = kv.find('='); opts[kv.substr(0, p)] = kv.substr(p + 1); }
		else { fprintf(stderr, "opción desconocida %s\n", a.c_str()); return 2; }
	}
	opts["reicast_hle_bios"] = hle ? "enabled" : "disabled";
	if (core.empty() || content.empty() || (content == "-" && hle)) { fprintf(stderr, "uso: fcref --core flycast_libretro.so --content prog.elf [...]\n"); return 2; }
	mkdir(outDir.c_str(), 0755); mkdir((outDir + "/frames").c_str(), 0755);
	if (!mapleF.empty()) maple = maple_load(mapleF);
	void* h = dlopen(core.c_str(), RTLD_NOW | RTLD_LOCAL);
	if (!h) { fprintf(stderr, "no se pudo cargar %s: %s\n", core.c_str(), dlerror()); return 2; }
#define SYM(n) auto n = (decltype(&::n))dlsym(h, #n)
	SYM(retro_set_environment); SYM(retro_set_video_refresh); SYM(retro_set_audio_sample); SYM(retro_set_audio_sample_batch);
	SYM(retro_set_input_poll); SYM(retro_set_input_state); SYM(retro_init); SYM(retro_load_game); SYM(retro_run);
	SYM(retro_get_system_av_info); SYM(retro_unload_game); SYM(retro_deinit); SYM(retro_set_controller_port_device);
	retro_set_environment(env); retro_set_video_refresh(videoRefresh); retro_set_audio_sample(audioSample);
	retro_set_audio_sample_batch(audioBatch); retro_set_input_poll(inputPoll); retro_set_input_state(inputState);
	retro_init();
	retro_game_info gi{}; gi.path = content.c_str();
	if (!retro_load_game(content == "-" ? nullptr : &gi)) { fprintf(stderr, "Flycast no cargó %s\n", content.c_str()); return 1; }
	retro_system_av_info av{}; retro_get_system_av_info(&av);
	fps = av.timing.fps; sampleRate = av.timing.sample_rate;
	if (wantWav) wav.open(outDir + "/audio.wav", (uint32_t)(sampleRate + 0.5));
	if (!initGl()) return 1;
	if (hw.context_reset) hw.context_reset();
	for (unsigned p = 0; p < 4; p++) retro_set_controller_port_device(p, RETRO_DEVICE_JOYPAD);
	fprintf(stderr, "Flycast: %s, %.3f cuadros/s, audio %.0f Hz, %s\n", content.c_str(), fps, sampleRate, hle ? "BIOS HLE" : "BIOS propia");
	for (int f = 0; f < frames; f++) retro_run();
	wav.close();
	fprintf(stderr, "Flycast: %d cuadros (%d dibujados por GL, %d por software, %d repetidos)\n", frameNo, nValid, nSoft, nDupe);
	SYM(retro_get_memory_data);
	if (const uint8_t* ram = (const uint8_t*)retro_get_memory_data(RETRO_MEMORY_SYSTEM_RAM))
		for (uint32_t a : peeks) { uint32_t v; memcpy(&v, ram + (a & 0xFFFFFC), 4); fprintf(stderr, "RAM %08X = %08X\n", a, v); }
	if (hw.context_destroy) hw.context_destroy();
	retro_unload_game(); retro_deinit();
	return 0;
}
