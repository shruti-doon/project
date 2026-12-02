# Program the Urbana board over USB (PROG UART port) with a built bitstream.
#   cd fpga
#   vivado -mode batch -source program.tcl -tclargs cla4     (or simd)
set design [lindex $argv 0]
set here [file normalize [file dirname [info script]]]
set bit  "$here/bitstreams/$design.bit"
if {![file exists $bit]} { error "missing $bit - run build.tcl first" }

open_hw_manager
connect_hw_server
open_hw_target
set dev [lindex [get_hw_devices xc7s50*] 0]
if {$dev eq ""} { error "no xc7s50 found - check USB cable, power switch and power jumper" }
current_hw_device $dev
set_property PROGRAM.FILE $bit $dev
program_hw_devices $dev
puts "PROGRAMMED $dev with $bit"
close_hw_manager
