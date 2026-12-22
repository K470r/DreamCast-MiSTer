/* ta_scene.c: el camino 3D completo con KallistiOS: el TA recibe por las store queues una lista opaca (un triángulo
   con sombreado Gouraud y un cuadrado de color plano) y una translúcida (un triángulo con alfa 50 %), el ISP/TSP los
   dibuja y el cuadro sale por el conector. ta_scene.check.py lo compara con Flycast si hay una referencia guardada,
   y si no revisa colores en puntos fijos de la imagen. */
#include <kos.h>
#include <stdio.h>

static void vert(pvr_vertex_t *v, int flags, float x, float y, float z, uint32_t argb)
{
	v->flags = flags; v->x = x; v->y = y; v->z = z; v->u = v->v = 0; v->argb = argb; v->oargb = 0;
	pvr_prim(v, sizeof *v);
}
static void header(pvr_list_t list)
{
	pvr_poly_cxt_t cxt; pvr_poly_hdr_t hdr;
	pvr_poly_cxt_col(&cxt, list);
	pvr_poly_compile(&hdr, &cxt);
	pvr_prim(&hdr, sizeof hdr);
}
int main(void)
{
	pvr_init_defaults();
	pvr_set_bg_color(0.0f, 0.0f, 0.25f);
	for (int f = 0; ; f++)   /* sin fin: al volver de main KallistiOS apaga el video */
	{
		pvr_vertex_t v;
		pvr_wait_ready();
		pvr_scene_begin();
		pvr_list_begin(PVR_LIST_OP_POLY);
		header(PVR_LIST_OP_POLY);
		vert(&v, PVR_CMD_VERTEX, 320, 60, 2, 0xFFFF0000);        /* triángulo: rojo arriba, verde y azul abajo */
		vert(&v, PVR_CMD_VERTEX, 560, 420, 2, 0xFF00FF00);
		vert(&v, PVR_CMD_VERTEX_EOL, 80, 420, 2, 0xFF0000FF);
		header(PVR_LIST_OP_POLY);
		vert(&v, PVR_CMD_VERTEX, 40, 40, 1, 0xFFFFFF00);          /* cuadrado amarillo (tira de 4) */
		vert(&v, PVR_CMD_VERTEX, 140, 40, 1, 0xFFFFFF00);
		vert(&v, PVR_CMD_VERTEX, 40, 140, 1, 0xFFFFFF00);
		vert(&v, PVR_CMD_VERTEX_EOL, 140, 140, 1, 0xFFFFFF00);
		pvr_list_finish();
		pvr_list_begin(PVR_LIST_TR_POLY);
		header(PVR_LIST_TR_POLY);
		vert(&v, PVR_CMD_VERTEX, 480, 40, 3, 0x80FFFFFF);         /* triángulo blanco al 50 % sobre el fondo */
		vert(&v, PVR_CMD_VERTEX, 620, 200, 3, 0x80FFFFFF);
		vert(&v, PVR_CMD_VERTEX_EOL, 340, 200, 3, 0x80FFFFFF);
		pvr_list_finish();
		pvr_scene_finish();
		if (f == 5) printf("escena dibujada 6 veces\nDCTEST PASS\n");
	}
	return 0;
}
