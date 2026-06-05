# 设置相对路径的基准目录
set origin_dir [file dirname [file normalize [info script]]]

# 设置项目名称
set _xil_proj_name_ "system_pro"

# 帮助信息函数
proc print_help {} {
  variable script_file
  puts "\nDescription:"
  puts "Recreate a Vivado project from this script."
  puts "Syntax:"
  puts "$script_file"
  puts "$script_file -tclargs \[--origin_dir <path>\]"
  puts "$script_file -tclargs \[--project_name <name>\]"
  puts "$script_file -tclargs \[--help\]\n"
  exit 0
}

# 处理命令行参数
if { $::argc > 0 } {
  for {set i 0} {$i < $::argc} {incr i} {
    set option [string trim [lindex $::argv $i]]
    switch -regexp -- $option {
      "--origin_dir"   { incr i; set origin_dir [lindex $::argv $i] }
      "--project_name" { incr i; set _xil_proj_name_ [lindex $::argv $i] }
      "--help"         { print_help }
      default {
        if { [regexp {^-} $option] } {
          puts "ERROR: Unknown option '$option' specified, please type '$script_file -tclargs --help' for usage info.\n"
          return 1
        }
      }
    }
  }
}

# 创建项目
create_project ${_xil_proj_name_} ./${_xil_proj_name_} -part xc7vx485tffg1761-2

# 设置项目属性
set obj [current_project]
set_property -name "board_part" -value "xilinx.com:vc707:part0:1.4" -objects $obj
set_property -name "default_lib" -value "xil_defaultlib" -objects $obj
set_property -name "xpm_libraries" -value "XPM_CDC XPM_MEMORY" -objects $obj
set_property -name "simulator_language" -value "Mixed" -objects $obj

# 创建'sources_1'文件集(如果不存在)
if {[string equal [get_filesets -quiet sources_1] ""]} {
  create_fileset -srcset sources_1
}

# 设置'sources_1'文件集对象
set obj [get_filesets sources_1]

# 递归扫描并添加所有Verilog源文件
puts "INFO: Scanning RTL source files..."
set rtl_dir [file normalize [file join $origin_dir "../rtl"]]
set verilog_files [list]

# 递归扫描函数
proc scan_verilog_files {dir file_list_var} {
    upvar $file_list_var file_list
    
    # 获取目录中的所有.v文件
    foreach file [glob -nocomplain -directory $dir "*.v"] {
        lappend file_list $file
    }
    
    # 递归处理所有子目录
    foreach subdir [glob -nocomplain -directory $dir "*"] {
        if {[file isdirectory $subdir]} {
            scan_verilog_files $subdir file_list
        }
    }
}

# 扫描所有Verilog文件
scan_verilog_files $rtl_dir verilog_files
puts "INFO: Found [llength $verilog_files] Verilog files"

# 添加所有扫描到的文件
add_files -norecurse -fileset $obj $verilog_files

# 设置'sources_1'文件集属性
set_property -name "top" -value "system_pro" -objects $obj
set_property -name "top_auto_set" -value "0" -objects $obj

# 创建'constrs_1'文件集(如果不存在)
if {[string equal [get_filesets -quiet constrs_1] ""]} {
  create_fileset -constrset constrs_1
}

# 设置'constrs_1'文件集对象
set obj [get_filesets constrs_1]
set xdc_file [file normalize "$origin_dir/system_pro.xdc"]
if {[file exists $xdc_file]} {
  add_files -norecurse -fileset $obj [list $xdc_file]
  set_property -name "file_type" -value "XDC" -objects [get_files -of_objects [get_filesets constrs_1] [list "*$xdc_file"]]
} else {
  puts "WARNING: XDC file not found: $xdc_file"
}

# 创建'sim_1'文件集(如果不存在)
if {[string equal [get_filesets -quiet sim_1] ""]} {
  create_fileset -simset sim_1
}

# 设置'sim_1'文件集对象
set obj [get_filesets sim_1]
set tb_file [file normalize "${origin_dir}/../tb/tb_system_pro.v"]
if {[file exists $tb_file]} {
  add_files -norecurse -fileset $obj [list $tb_file]
  set_property -name "top" -value "tb_system_pro" -objects $obj
  set_property -name "top_auto_set" -value "0" -objects $obj
  set_property -name "top_lib" -value "xil_defaultlib" -objects $obj
}

# 创建'synth_1'运行(如果不存在)
if {[string equal [get_runs -quiet synth_1] ""]} {
  create_run -name synth_1 -part xc7vx485tffg1761-2 -flow {Vivado Synthesis 2018} -strategy "Vivado Synthesis Defaults" -report_strategy {No Reports} -constrset constrs_1
} else {
  set_property strategy "Vivado Synthesis Defaults" [get_runs synth_1]
  set_property flow "Vivado Synthesis 2018" [get_runs synth_1]
}

# 设置当前综合运行
current_run -synthesis [get_runs synth_1]

# 创建'impl_1'运行(如果不存在)
if {[string equal [get_runs -quiet impl_1] ""]} {
  create_run -name impl_1 -part xc7vx485tffg1761-2 -flow {Vivado Implementation 2018} -strategy "Vivado Implementation Defaults" -report_strategy {No Reports} -constrset constrs_1 -parent_run synth_1
} else {
  set_property strategy "Vivado Implementation Defaults" [get_runs impl_1]
  set_property flow "Vivado Implementation 2018" [get_runs impl_1]
}

# 设置当前实现运行
current_run -implementation [get_runs impl_1]

# ===============================================================
# IP核创建部分 - 在这里添加所有IP核
# ===============================================================
puts "INFO: Creating IP cores..."

##################################################################
# CREATE IP clk_wiz_0
##################################################################

set clk_wiz clk_wiz_0
create_ip -name clk_wiz -vendor xilinx.com -library ip -version 6.0 -module_name $clk_wiz

set_property -dict { 
  CONFIG.PRIMITIVE {MMCM}
  CONFIG.PRIM_IN_FREQ {200.000}
  CONFIG.CLKIN1_JITTER_PS {50.0}
  CONFIG.CLKOUT1_REQUESTED_OUT_FREQ {100.000}
  CONFIG.PRIM_SOURCE {Differential_clock_capable_pin}
  CONFIG.USE_RESET {true}
  CONFIG.RESET_PORT {resetn}
  CONFIG.MMCM_DIVCLK_DIVIDE {1}
  CONFIG.MMCM_CLKFBOUT_MULT_F {5.000}
  CONFIG.MMCM_CLKIN1_PERIOD {5.000}
  CONFIG.MMCM_CLKIN2_PERIOD {10.0}
  CONFIG.RESET_TYPE {ACTIVE_LOW}
  CONFIG.CLK_IN1_BOARD_INTERFACE {sys_diff_clock}
  CONFIG.CLKOUT1_JITTER {112.316}
  CONFIG.CLKOUT1_PHASE_ERROR {89.971}
} [get_ips $clk_wiz]

##################################################################

##################################################################
# CREATE IP axi_to_uart
##################################################################

set axi_uartlite axi_to_uart
create_ip -name axi_uartlite -vendor xilinx.com -library ip -version 2.0 -module_name $axi_uartlite

set_property -dict { 
  CONFIG.C_DATA_BITS {8}
  CONFIG.C_BAUDRATE {115200}
  CONFIG.C_S_AXI_ACLK_FREQ_HZ {100000000}
  CONFIG.C_USE_PARITY {0}
  CONFIG.UARTLITE_BOARD_INTERFACE {rs232_uart}
} [get_ips $axi_uartlite]

##################################################################

puts "INFO: Project ${_xil_proj_name_} created successfully!"