# Creates the Vivado project for the Basys3, and builds the bitstream if asked.
#
#   vivado -mode batch -source build.tcl                 project only (open it in the GUI afterwards)
#   vivado -mode batch -source build.tcl -tclargs build  project + synthesis + implementation + bitstream
#
# With "build", writes to this folder: cnn_gates.bit, utilization.txt, timing.txt,
# path_dense.txt (real delay of the dense layers + head, 8-cycle multicycle path)
# and path_conv.txt (worst path of the conv blocks, which must fit in 1 cycle).

set do_build [expr {[lsearch $argv build] >= 0}]
set here [file normalize [file dirname [info script]]]
set root [file normalize "$here/.."]

create_project cnn_gates "$here/project" -part xc7a35tcpg236-1 -force
add_files -norecurse [list \
    "$root/rtl/cnn_top.v" \
    "$root/rtl/cnn_gates.v" \
    "$root/rtl/uart_rx.v" \
    "$root/rtl/uart_tx.v" \
    "$root/rtl/test_images.v"]
add_files -fileset constrs_1 -norecurse "$root/constraints/basys3.xdc"
add_files -fileset sim_1 -norecurse "$root/sim/tb_top.v"
set_property include_dirs "$root/sim" [get_filesets sim_1]
set_property top cnn_top [current_fileset]
set_property top tb_top [get_filesets sim_1]
set_property -name {xsim.simulate.runtime} -value {all} -objects [get_filesets sim_1]
update_compile_order -fileset sources_1

if {$do_build} {
    launch_runs synth_1 -jobs 4
    wait_on_run synth_1
    launch_runs impl_1 -to_step write_bitstream -jobs 4
    wait_on_run impl_1
    open_run impl_1
    report_utilization    -file "$here/utilization.txt"
    report_timing_summary -file "$here/timing.txt"
    report_timing -from [get_cells -hier -filter {NAME =~ *u_cnn/rf_reg*}] \
                  -to   [get_cells -hier -filter {NAME =~ *u_cnn/classe_reg* || NAME =~ *u_cnn/scores_reg*}] \
                  -max_paths 1 -file "$here/path_dense.txt"
    report_timing -to [get_cells -hier -filter {NAME =~ *u_cnn/r2_reg* || NAME =~ *u_cnn/rf_reg*}] \
                  -max_paths 1 -file "$here/path_conv.txt"
    file copy -force "$here/project/cnn_gates.runs/impl_1/cnn_top.bit" "$here/cnn_gates.bit"
    puts "=== bitstream: $here/cnn_gates.bit"
}
