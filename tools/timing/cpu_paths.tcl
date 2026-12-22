# Lists the CPU clock's worst setup paths from the last compilation, without compiling again (about a minute).
# Run it in the project's folder after a full compilation:
#   quartus_sta -t tools/timing/cpu_paths.tcl
# It writes three text files in output_files/:
#   cpu_peores_rutas.txt     the 100 worst paths, one line each (from, to, slack)
#   cpu_rutas_negativas.txt  every endpoint with negative slack, its worst path only
#   cpu_rutas_detalle.txt    the 5 worst paths cell by cell
project_open Dreamcast -revision Dreamcast
create_timing_netlist
read_sdc
update_timing_netlist
set clk [get_clocks {*u_cpuclk*general[0]*divclk}]
report_timing -setup -from_clock $clk -to_clock $clk -npaths 100 -detail summary -file output_files/cpu_peores_rutas.txt
report_timing -setup -from_clock $clk -to_clock $clk -npaths 5000 -nworst 1 -less_than_slack 0 -detail summary -file output_files/cpu_rutas_negativas.txt
report_timing -setup -from_clock $clk -to_clock $clk -npaths 5 -detail full_path -file output_files/cpu_rutas_detalle.txt
delete_timing_netlist
project_close
