# Lists the worst setup paths of the CPU clock and of the system clock (emu|pll, 81 MHz) from the last compilation,
# without compiling again (about a minute). Run it in the project's folder after a compilation (or semillas.bat: the
# last seed's placement is the one in the project):
#   quartus_sta -t tools/timing/rutas.tcl
# It writes in output_files/:
#   cpu_peores_rutas.txt, cpu_rutas_negativas.txt, cpu_rutas_detalle.txt   the CPU clock (as cpu_paths.tcl)
#   sys_peores_rutas.txt, sys_rutas_negativas.txt, sys_rutas_detalle.txt   the system clock
#   cpu_detalle_por_destino.txt, sys_detalle_por_destino.txt   the full path of the worst negative path into each of the
#     eight worst destinations (registers with their bits and copies together), so that a second group of failing
#     paths behind the worst one shows its detail too (2026-12-23: the CPU's ifid.inst -> ifid_ptgt behind r_t)
# "a|b|inst_type:inst|name[3]~DUPLICATE" -> "*:inst|name*", a pattern for the register's bits and copies
proc base_of {name} {
	set segs [split $name |]
	set last [lindex $segs end]
	regsub {\[.*$} $last {} last
	regsub {~.*$} $last {} last
	set inst [lindex $segs end-1]
	regsub {^.*:} $inst {} inst
	return "*:${inst}|${last}*"
}
project_open Dreamcast -revision Dreamcast
create_timing_netlist
read_sdc
update_timing_netlist
foreach {tag pat} {cpu {*u_cpuclk*general[0]*divclk} sys {*pll_inst|altera_pll_i*general[0]*divclk}} {
	set clk [get_clocks $pat]
	report_timing -setup -from_clock $clk -to_clock $clk -npaths 100 -detail summary -file output_files/${tag}_peores_rutas.txt
	report_timing -setup -from_clock $clk -to_clock $clk -npaths 5000 -nworst 1 -less_than_slack 0 -detail summary -file output_files/${tag}_rutas_negativas.txt
	report_timing -setup -from_clock $clk -to_clock $clk -npaths 5 -detail full_path -file output_files/${tag}_rutas_detalle.txt
	if {[catch {
		set f output_files/${tag}_detalle_por_destino.txt
		file delete -force $f
		set seen {}
		foreach_in_collection p [get_timing_paths -setup -from_clock $clk -to_clock $clk -npaths 5000 -nworst 1 -less_than_slack 0] {
			set b [base_of [get_node_info -name [get_path_info $p -to]]]
			if {[lsearch -exact $seen $b] >= 0} continue
			if {[llength $seen] >= 8} break
			lappend seen $b
			report_timing -setup -from_clock $clk -to_clock $clk -to [get_keepers $b] -npaths 1 -detail full_path -file $f -append
		}
	} err]} { post_message -type warning "detalle por destino ($tag): $err" }
}
delete_timing_netlist
project_close
