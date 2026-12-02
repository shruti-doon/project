# Build one FPGA design for the RealDigital Urbana board (xc7s50csga324-1).
#   cd fpga
#   vivado -mode batch -source build.tcl -tclargs cla4     (Part I)
#   vivado -mode batch -source build.tcl -tclargs simd     (Part II)
# Creates vivado_<design>/ (open the .xpr in the GUI for screenshots),
# bitstreams/<design>.bit and reports/<design>_{utilization,timing}.rpt.

set design [lindex $argv 0]
if {$design ne "cla4" && $design ne "simd"} {
    error "usage: vivado -mode batch -source build.tcl -tclargs cla4|simd"
}
set here [file normalize [file dirname [info script]]]
set rtl  [file normalize "$here/../verilog"]
set proj "$here/vivado_$design"
file mkdir "$here/reports" "$here/bitstreams"

create_project -force "urbana_$design" $proj -part xc7s50csga324-1
if {$design eq "cla4"} {
    set top fpga_cla4_top
    add_files [list "$rtl/cla_4bit.v" "$rtl/cla_4bit_top.v" \
                    "$here/src/sevenseg8.v" "$here/src/fpga_cla4_top.v"]
} else {
    set top fpga_simd_top
    add_files [list "$rtl/cla_4bit.v" "$rtl/carry_gating_cell.v" "$rtl/simd_cla_8bit.v" \
                    "$here/src/sevenseg8.v" "$here/src/btn_toggle.v" "$here/src/fpga_simd_top.v"]
}
add_files -fileset constrs_1 "$here/constraints/urbana.xdc"
set_property top $top [current_fileset]

launch_runs synth_1 -jobs 4
wait_on_run synth_1
if {[get_property PROGRESS [get_runs synth_1]] ne "100%"} { error "synthesis failed" }

launch_runs impl_1 -to_step write_bitstream -jobs 4
wait_on_run impl_1
if {[get_property PROGRESS [get_runs impl_1]] ne "100%"} { error "implementation failed" }

open_run impl_1
report_utilization    -file "$here/reports/${design}_utilization.rpt"
report_timing_summary -file "$here/reports/${design}_timing.rpt"
file copy -force [glob "$proj/urbana_$design.runs/impl_1/*.bit"] "$here/bitstreams/$design.bit"
puts "DONE: bitstreams/$design.bit"
