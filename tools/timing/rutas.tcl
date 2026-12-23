# Lists the worst setup paths of the CPU clock and of the system clock (emu|pll, 81 MHz) from the last compilation,
# without compiling again (about a minute). Run it in the project's folder after a compilation (or semillas.bat: the
# last seed's placement is the one in the project):
#   quartus_sta -t tools/timing/rutas.tcl
# It writes in output_files/:
#   cpu_peores_rutas.txt, cpu_rutas_negativas.txt, cpu_rutas_detalle.txt   the CPU clock (as cpu_paths.tcl)
#   sys_peores_rutas.txt, sys_rutas_negativas.txt, sys_rutas_detalle.txt   the system clock
project_open Dreamcast -revision Dreamcast
create_timing_netlist
read_sdc
update_timing_netlist
foreach {tag pat} {cpu {*u_cpuclk*general[0]*divclk} sys {*pll_inst|altera_pll_i*general[0]*divclk}} {
	set clk [get_clocks $pat]
	report_timing -setup -from_clock $clk -to_clock $clk -npaths 100 -detail summary -file output_files/${tag}_peores_rutas.txt
	report_timing -setup -from_clock $clk -to_clock $clk -npaths 5000 -nworst 1 -less_than_slack 0 -detail summary -file output_files/${tag}_rutas_negativas.txt
	report_timing -setup -from_clock $clk -to_clock $clk -npaths 5 -detail full_path -file output_files/${tag}_rutas_detalle.txt
}
delete_timing_netlist
project_close
