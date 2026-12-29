#==========================================================================
# SPDX-FileCopyrightText: 2026 Chili.CHIPS
#
# SPDX-License-Identifier: BSD-3-Clause
#
# Build the Tang Nano 9K (GW1NR-LV9QN88PC6/I5) bitstream with Gowin EDA in
# batch mode (gw_sh; SUG100: Tcl commands). Run it in this folder:
#
#   gw_sh run-gowin.tcl
#
# Run "make firmware" in the port's folder first: it makes src/progmem.v.
# The project goes to tetris9k/ (not in git). Output: 3.build/top.fs (load
# it with the Gowin Programmer or openFPGALoader -b tangnano9k); reports:
# tetris9k/impl/pnr/tetris9k.rpt.txt (resources), tetris9k_tr_content.html
# (timing). Fails when a clock misses its timing.
#==========================================================================

set here [file normalize [file dirname [info script]]]
set hw   [file dirname $here]
set src  [file join $hw src]
set name tetris9k

create_project -name $name -dir $here -pn GW1NR-LV9QN88PC6/I5 -device_version C -force

foreach f {
   gowin_rpll/gowin_rpll.v
   ip.cpu/picorv32.v
   ip.cpu/picosoc_noflash.v
   ip.hdmi/fpgatech_lib/GOWIN/fpga_oddr.sv
   ip.hdmi/fpgatech_lib/GOWIN/fpga_olvds.sv
   ip.hdmi/fpgatech_lib/GOWIN/fpga_oser10.sv
   ip.hdmi/fpgatech_lib/GOWIN/fpga_pll.sv
   ip.hdmi/hdmi_pkg.sv
   ip.hdmi/hdmi_tdms_enc.sv
   ip.hdmi/hdmi_backend.sv
   ip.hdmi/hdmi_wrapper.sv
   ip.misc/buttons9k.v
   ip.misc/simpleuart.v
   ip.vga/vga_map_ram.v
   ip.vga/vga_ram.v
   progmem.v
   top.v
} { add_file [file join $src $f] }
add_file [file join $hw constraints pinout.cst]
add_file [file join $hw constraints timing.sdc]

set_option -top_module            top
set_option -output_base_name      $name
set_option -verilog_std           sysv2017
set_option -print_all_synthesis_warning 1
set_option -timing_driven         1
set_option -rpt_auto_place_io_info 1

run all

set pnr [file join $here $name impl pnr]

#--- timing: the Total Negative Slack Summary has a row per clock and
# Setup or Hold: clock, type, TNS, failing endpoints. Every row must have 0.
set rpt [file join $pnr ${name}_tr_content.html]
if {![file exists $rpt]} {
   puts "TIMING CHECK FAILED: no timing report $rpt"
   exit 3
}
set fh [open $rpt r]
set t  [read $fh]
close $fh
regsub -all {<[^>]*>} $t "\n" t
set cells {}
foreach l [split $t "\n"] {
   set l [string trim $l]
   if {$l ne ""} { lappend cells $l }
}

set i [lsearch -exact $cells "Total Negative Slack Summary:"]
if {$i < 0} {
   puts "TIMING CHECK FAILED: no Total Negative Slack Summary in $rpt"
   exit 3
}
set bad 0
set rows 0
for {set k [expr {$i + 5}]} {$k + 3 < [llength $cells]} {incr k 4} {
   set clk [lindex $cells $k]
   set typ [lindex $cells [expr {$k + 1}]]
   if {$typ ne "Setup" && $typ ne "Hold"} { break }
   set n [lindex $cells [expr {$k + 3}]]
   puts "Timing: $clk $typ: $n failing endpoint(s)"
   if {$n != 0} { incr bad }
   incr rows
}
if {$rows == 0} {
   puts "TIMING CHECK FAILED: no clock rows in $rpt"
   exit 4
}
if {$bad > 0} {
   puts "TIMING CHECK FAILED: failing endpoints, see $rpt"
   exit 5
}

# Max Frequency Summary rows: number, clock, constraint, Fmax, logic levels
set f [lsearch -exact $cells "Max Frequency Summary:"]
if {$f >= 0} {
   for {set j [expr {$f + 1}]} {$j + 4 < $i} {incr j} {
      if {[string is integer -strict [lindex $cells $j]] &&
          [string match "*MHz*" [lindex $cells [expr {$j + 3}]]]} {
         puts "Fmax: [lindex $cells [expr {$j + 1}]]: constraint [lindex $cells [expr {$j + 2}]], Fmax [lindex $cells [expr {$j + 3}]]"
      }
   }
}

file copy -force [file join $pnr ${name}.fs] [file join $hw .. 3.build top.fs]
puts "run-gowin.tcl: $name built, timing met: 3.build/top.fs"
