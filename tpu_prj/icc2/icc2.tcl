#===============================================================================
# ICC2 (IC Compiler II) Place & Route — TPU Top
# Target  : TSMC 40nm LP (tcbn40lpbwp)
# Clock   : 200 MHz (5 ns period)
# Usage   : icc2_shell -f icc2.tcl | tee icc2.log
#===============================================================================

#------------------------------------------------------------------------------
# Paths
#------------------------------------------------------------------------------
set LIB_BASE    "/home/ic_libs/TSMC40NM/TSMCHOME/digital"
set MW_PATH     "$LIB_BASE/Back_End/milkyway/tcbn40lpbwp_200a"
set TLUP_PATH   "$MW_PATH/techfiles/tluplus"
set TECH_PATH   "$MW_PATH/techfiles"
set HVH_PATH    "$MW_PATH/techfiles/HVH_0d5_0"
set DB_PATH     "$LIB_BASE/Front_End/timing_power_noise/NLDM/tcbn40lpbwp_200a"

# Inputs from synthesis
set NETLIST     "/home/EDA/ic_prjs/tpu/syn/outputs/tpu_top_syn.v"
set SDC_FILE    "/home/EDA/ic_prjs/tpu/syn/outputs/tpu_top_syn.sdc"

# Design name
set DESIGN_NAME "tpu_top"

# Metal stack: 9lm 7X1Z RDL (cln40lp_1p09m+alrdl_7x1z)
set METAL_STACK "9M"

# TLUPlus files
set TLUP_MAX    "$TLUP_PATH/cln40lp_1p09m+alrdl_7x1z_cworst.tluplus"
set TLUP_MIN    "$TLUP_PATH/cln40lp_1p09m+alrdl_7x1z_cbest.tluplus"

# ITF-to-TLUPlus layer mapping
set MAP_FILE    "$TLUP_PATH/star.map_$METAL_STACK"

# Technology file (HVH = Horizontal-Vertical-Horizontal routing)
set TF_FILE     "$HVH_PATH/tsmcn40_9lm7X1ZRDL.tf"

# Milkyway reference libraries (standard cells)
set MW_REF_LIBS [list $MW_PATH]

#------------------------------------------------------------------------------
# Library & design setup
#------------------------------------------------------------------------------
set_app_var search_path       [list . $DB_PATH $MW_PATH $TECH_PATH]
set target_library             [list tcbn40lpbwpwc.db tcbn40lpbwpbc.db]
set_app_var link_library      "* $target_library /opt/synopsys/syn_2022.03/T-2022.03-SP2/libraries/syn/dw_foundation.sldb"

# Create Milkyway design library (ICC2 manual page 600)
set MW_DESIGN_LIB  "mw_design_lib"
file delete -force $MW_DESIGN_LIB

create_mw_lib \
    -technology           $TF_FILE \
    -mw_reference_library $MW_REF_LIBS \
    -open \
    $MW_DESIGN_LIB

#------------------------------------------------------------------------------
# Read design
#------------------------------------------------------------------------------
read_verilog $NETLIST

current_design $DESIGN_NAME
link

#------------------------------------------------------------------------------
# TLU+ parasitics
#------------------------------------------------------------------------------
set_tlu_plus_files \
    -max_tluplus   $TLUP_MAX \
    -min_tluplus   $TLUP_MIN \
    -tech2itf_map  $MAP_FILE

#------------------------------------------------------------------------------
# Read SDC
#------------------------------------------------------------------------------
read_sdc $SDC_FILE

#------------------------------------------------------------------------------
# MCMM scenarios
#------------------------------------------------------------------------------
create_scenario func_wc
set_scenario func_wc
set_operating_conditions -library tcbn40lpbwpwc WCCOM

create_scenario func_bc
set_scenario func_bc
set_operating_conditions -library tcbn40lpbwpbc BCCOM

#------------------------------------------------------------------------------
# Power / Ground
#------------------------------------------------------------------------------
derive_pg_connection -power_net VDD -ground_net VSS -tie

# If your design uses different PG net names, change VDD/VSS above

#------------------------------------------------------------------------------
# Floorplan
#------------------------------------------------------------------------------
initialize_floorplan \
    -core_utilization   0.70 \
    -row_core_ratio     0.90 \
    -left_io2core       10.0 \
    -right_io2core      10.0 \
    -top_io2core        10.0 \
    -bottom_io2core     10.0

# Power planning — customise for your design:
# create_rectilinear_rings -nets {VDD VSS} -width {2.0 2.0} ...
# create_power_straps -nets {VDD VSS} -layer M7 -width 2.0 -direction vertical ...
# set_pnet_options -complete {METAL3 METAL4}

#------------------------------------------------------------------------------
# Placement
#------------------------------------------------------------------------------
place_opt

# Quick check after placement
redirect -file reports/place_opt.timing { report_timing -nosplit }
report_congestion -grc_based -by_layer

#------------------------------------------------------------------------------
# Clock Tree Synthesis
#------------------------------------------------------------------------------
# Remove clock uncertainty before CTS (real skew replaces estimate)
remove_clock_uncertainty [all_clocks]
set_fix_hold [all_clocks]

set_delay_calculation -clock_arnoldi

clock_opt

# Post-CTS: remove ideal network
remove_ideal_network [get_nets -of [all_clocks]]

derive_pg_connection -power_net VDD -ground_net VSS -tie

#------------------------------------------------------------------------------
# Routing
#------------------------------------------------------------------------------
route_opt -effort medium

# Post-route PG
derive_pg_connection -power_net VDD -ground_net VSS -tie

#------------------------------------------------------------------------------
# Reports
#------------------------------------------------------------------------------
file mkdir reports

redirect -file reports/timing_setup.rpt     { report_timing -delay max -nosplit -nworst 10 }
redirect -file reports/timing_hold.rpt      { report_timing -delay min -nosplit -nworst 10 }
redirect -file reports/area.rpt             { report_area -hierarchy }
redirect -file reports/power.rpt            { report_power }
redirect -file reports/clock_timing.rpt     { report_clock_timing -type skew }
redirect -file reports/congestion.rpt       { report_congestion -grc_based -by_layer }
redirect -file reports/constraint.rpt       { report_constraint -all_violators -scenario [all_active_scenarios] }
redirect -file reports/design_physical.rpt  { report_design -physical }

#------------------------------------------------------------------------------
# Output
#------------------------------------------------------------------------------
file mkdir outputs

# GDSII stream
write_stream -format gds -lib_name $MW_DESIGN_LIB -cells $DESIGN_NAME \
    outputs/${DESIGN_NAME}.gds

# Verilog netlist (for LVS)
write_verilog outputs/${DESIGN_NAME}.v

# SPEF (for STA signoff — use StarRC for production)
write_parasitics -output outputs/${DESIGN_NAME}

# SDF
write_sdf outputs/${DESIGN_NAME}.sdf

puts ""
puts "======================================================"
puts " ICC2 P&R complete @ [clock format [clock seconds]]"
puts "======================================================"

exit
