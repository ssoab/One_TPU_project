##################################################################
# CHECK VIVADO VERSION
##################################################################

set scripts_vivado_version 2024.2
set current_vivado_version [version -short]

if { [string first $scripts_vivado_version $current_vivado_version] == -1 } {
  catch {common::send_msg_id "IPS_TCL-100" "ERROR" "This script was generated using Vivado <$scripts_vivado_version> and is being run in <$current_vivado_version> of Vivado. Please run the script in Vivado <$scripts_vivado_version> then open the design in Vivado <$current_vivado_version>. Upgrade the design by running \"Tools => Report => Report IP Status...\", then run write_ip_tcl to create an updated script."}
  return 1
}

##################################################################
# START
##################################################################

# To test this script, run the following commands from Vivado Tcl console:
# source config_data_ram.tcl
# If there is no project opened, this script will create a
# project, but make sure you do not have an existing project
# <./system/system.xpr> in the current working folder.

set list_projs [get_projects -quiet]
if { $list_projs eq "" } {
  create_project system system -part xc7vx485tffg1761-2
  set_property BOARD_PART xilinx.com:vc707:part0:1.4 [current_project]
  set_property target_language Verilog [current_project]
  set_property simulator_language Mixed [current_project]
}

##################################################################
# CHECK IPs
##################################################################

set bCheckIPs 1
set bCheckIPsPassed 1
if { $bCheckIPs == 1 } {
  set list_check_ips { xilinx.com:ip:blk_mem_gen:8.4 }
  set list_ips_missing ""
  common::send_msg_id "IPS_TCL-1001" "INFO" "Checking if the following IPs exist in the project's IP catalog: $list_check_ips ."

  foreach ip_vlnv $list_check_ips {
  set ip_obj [get_ipdefs -all $ip_vlnv]
  if { $ip_obj eq "" } {
    lappend list_ips_missing $ip_vlnv
    }
  }

  if { $list_ips_missing ne "" } {
    catch {common::send_msg_id "IPS_TCL-105" "ERROR" "The following IPs are not found in the IP Catalog:\n  $list_ips_missing\n\nResolution: Please add the repository containing the IP(s) to the project." }
    set bCheckIPsPassed 0
  }
}

if { $bCheckIPsPassed != 1 } {
  common::send_msg_id "IPS_TCL-102" "WARNING" "Will not continue with creation of design due to the error(s) above."
  return 1
}

##################################################################
# config_data_ram FILES
##################################################################

proc write_blk_mem_gen_config { blk_mem_gen_config_filepath } {
  set blk_mem_gen_config [open $blk_mem_gen_config_filepath  w+]

  puts $blk_mem_gen_config {memory_initialization_radix=16;}
  puts $blk_mem_gen_config {memory_initialization_vector=00082010 00000005 00000001;}

  flush $blk_mem_gen_config
  close $blk_mem_gen_config
}

##################################################################
# CREATE IP config_data_ram
##################################################################

set blk_mem_gen config_data_ram
create_ip -name blk_mem_gen -vendor xilinx.com -library ip -version 8.4 -module_name $blk_mem_gen

write_blk_mem_gen_config  [file join [get_property IP_DIR [get_ips $blk_mem_gen]] config.coe]
set_property -dict { 
  CONFIG.Memory_Type {Single_Port_RAM}
  CONFIG.Use_Byte_Write_Enable {false}
  CONFIG.Byte_Size {9}
  CONFIG.Write_Width_A {32}
  CONFIG.Write_Depth_A {16}
  CONFIG.Read_Width_A {32}
  CONFIG.Enable_A {Use_ENA_Pin}
  CONFIG.Read_Width_B {32}
  CONFIG.Enable_B {Always_Enabled}
  CONFIG.Register_PortA_Output_of_Memory_Primitives {false}
  CONFIG.Register_PortB_Output_of_Memory_Primitives {false}
  CONFIG.Load_Init_File {true}
  CONFIG.Coe_File {config.coe}
  CONFIG.Fill_Remaining_Memory_Locations {true}
  CONFIG.Port_B_Clock {0}
  CONFIG.Port_B_Enable_Rate {0}
} [get_ips $blk_mem_gen]

##################################################################

