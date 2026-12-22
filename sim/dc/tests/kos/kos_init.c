/* kos_init.c: KallistiOS completo hasta main(): temporizadores, interrupciones, hilos, el escaneo de Maple, el modo de
   video y el sistema de archivos. Imprime lo que KOS vio del hardware y termina con DCTEST PASS. */
#include <kos.h>
#include <stdio.h>
int main(void)
{
	printf("KallistiOS llegó a main: cable %d, región %d, ticks %llu ms\n", vid_check_cable(), flashrom_get_region(),
		(unsigned long long)timer_ms_gettime64());
	printf("DCTEST PASS\n");
	for (;;) thd_sleep(100);
	return 0;
}
