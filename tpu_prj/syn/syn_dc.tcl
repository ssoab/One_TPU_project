#===============================================================================
# Design Compiler Synthesis — TPU Top
# Target  : TSMC 40nm LP (tcbn40lpbwp)
# Clock   : 200 MHz (5 ns period)
# Usage   : dc_shell -f syn_dc.tcl | tee syn.log
#===============================================================================

suppress_message {LINT-1 LINT-2 ELAB-300}

#------------------------------------------------------------------------------
# Library setup
#------------------------------------------------------------------------------
set LIB_BASE   "/home/ic_libs/TSMC40NM/TSMCHOME/digital"
set DB_PATH    "$LIB_BASE/Front_End/timing_power_noise/NLDM/tcbn40lpbwp_200a"
set MW_PATH    "$LIB_BASE/Back_End/milkyway/tcbn40lpbwp_200a"

set_app_var search_path [list . $DB_PATH $MW_PATH]

set_app_var target_library   [list tcbn40lpbwpwc.db tcbn40lpbwpbc.db]
set_app_var link_library      "* $target_library /opt/synopsys/syn_2022.03/T-2022.03-SP2/libraries/syn/dw_foundation.sldb"

#------------------------------------------------------------------------------
# Read design from filelist
#------------------------------------------------------------------------------
analyze -format sverilog -vcs "-f filelist.f"
elaborate tpu_top
current_design tpu_top
link

#------------------------------------------------------------------------------
# Timing constraints — 200 MHz
#------------------------------------------------------------------------------
set PERIOD 5.0

create_clock -name clk -period $PERIOD [get_ports clk]

set_false_path -from [get_ports rst_n]

set IN_DLY  [expr $PERIOD * 0.3]
set OUT_DLY [expr $PERIOD * 0.3]

set all_in  [remove_from_collection [all_inputs] [get_ports clk]]
set all_out [all_outputs]

set_input_delay  $IN_DLY  -clock clk $all_in
set_output_delay $OUT_DLY -clock clk $all_out

set_driving_cell -lib_cell BUFV0 -pin Z $all_in
set_load 0.05 $all_out

#------------------------------------------------------------------------------
# Operating conditions
#------------------------------------------------------------------------------
set_operating_conditions -min BCCOM -max WCCOM

#------------------------------------------------------------------------------
# Compile
#------------------------------------------------------------------------------
# Use all available CPU cores and memory
set_host_options -max_cores [expr {[get_host_attribute max_cores] > 0 ? [get_host_attribute max_cores] : 8}]

# Enable distributed / parallel synthesis for better runtime
set_app_var compile_ultra_ungroup_dont_remove_designs true

# Show current host resource usage
report_host_options

compile_ultra -gate_clock -spg

#------------------------------------------------------------------------------
# Reports
#------------------------------------------------------------------------------
file mkdir reports

report_timing  -delay max -nworst 10 > reports/timing_max.rpt
report_timing  -delay min -nworst 10 > reports/timing_min.rpt
report_area    -hierarchy               > reports/area.rpt
report_power                            > reports/power.rpt
report_constraint -all_violators        > reports/constraint.rpt
report_reference                        > reports/references.rpt
report_cell                             > reports/cells.rpt

#------------------------------------------------------------------------------
# Output
#------------------------------------------------------------------------------
file mkdir outputs

write -format verilog -hierarchy -output outputs/tpu_top_syn.v
write_sdc outputs/tpu_top_syn.sdc
write_sdf outputs/tpu_top_syn.sdf

puts ""
puts "======================================================"
puts " Synthesis complete @ [clock format [clock seconds]]"
puts " Clock : 200 MHz (${PERIOD} ns)"
puts "======================================================"

exit
