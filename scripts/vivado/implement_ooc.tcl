# Synthesis and implementation of object_detector_axi out of context
# (no pins, no Zynq), to get real resource and timing figures.
#
# Usage, from build/ (Vivado leaves its log folders in the current folder):
#   vivado -mode batch -nojournal -nolog -source ../scripts/vivado/implement_ooc.tcl \
#          -tclargs [part] [clock period in ns] [output folder]
# Defaults: xc7z020clg400-1 (PYNQ-Z1 / PYNQ-Z2), 10.0 ns, <repo>/build/vivado_ooc

set part   [expr {[llength $argv] > 0 ? [lindex $argv 0] : "xc7z020clg400-1"}]
set period [expr {[llength $argv] > 1 ? [lindex $argv 1] : 10.0}]
set out    [expr {[llength $argv] > 2 ? [lindex $argv 2] : ""}]
set here   [file dirname [file normalize [info script]]]
set repo   [file normalize [file join $here .. ..]]
if {$out eq ""} { set out [file join $repo build vivado_ooc] }

file mkdir $out
set_part $part

foreach name {rgb_to_gray box_downscale threshold majority3x3 ccl_bbox object_detector object_detector_axi} {
  read_verilog [file join $repo rtl $name.v]
}

# Clock constraint with the requested period
set xdc [file join $out ooc_constraints.xdc]
set fin [open [file join $here ooc.xdc] r]
set text [read $fin]
close $fin
regsub {create_clock -period [0-9.]+} $text "create_clock -period [format %.3f $period]" text
set fout [open $xdc w]
puts $fout $text
close $fout
read_xdc -mode out_of_context $xdc

synth_design -top object_detector_axi -part $part -mode out_of_context
report_utilization -file [file join $out utilization_synth.rpt]

opt_design
place_design
phys_opt_design
route_design

report_utilization               -file [file join $out utilization.rpt]
report_utilization -hierarchical -file [file join $out utilization_hierarchical.rpt]
report_timing_summary -max_paths 10 -file [file join $out timing_summary.rpt]
report_timing -max_paths 5 -nworst 1 -file [file join $out timing_worst.rpt]
report_drc -file [file join $out drc.rpt]
write_checkpoint -force [file join $out object_detector_axi_routed.dcp]

# Netlist of the routed design for a post-implementation functional
# simulation with the system testbench (tb_object_detector.v)
write_verilog -mode funcsim -force [file join $out object_detector_axi_funcsim.v]

set wns [get_property SLACK [get_timing_paths -max_paths 1 -nworst 1 -setup]]
puts "RESULT part=$part period=$period WNS=$wns"
