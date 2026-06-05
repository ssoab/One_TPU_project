// TPU RTL Source File List for VCS Simulation
// Excludes system_pro modules (UART-based FPGA wrapper, not needed for AXI testbench)

// Core TPU top
/home/EDA/ic_prjs/tpu/rtl/tpu_top.v

// AXI Interface
/home/EDA/ic_prjs/tpu/rtl/axi4_full_slave.v
/home/EDA/ic_prjs/tpu/rtl/axi4_full_master.v
/home/EDA/ic_prjs/tpu/rtl/axi4_lite_slave.v
/home/EDA/ic_prjs/tpu/rtl/axi4_lite_master.v

// CSR and Control
/home/EDA/ic_prjs/tpu/rtl/csr_bank.v

// Memory Subsystem
/home/EDA/ic_prjs/tpu/rtl/matrix_mem_mapper.v
/home/EDA/ic_prjs/tpu/rtl/sdp_ram.v
/home/EDA/ic_prjs/tpu/rtl/ram_array.v
/home/EDA/ic_prjs/tpu/rtl/ram_array_pingpong.v
/home/EDA/ic_prjs/tpu/rtl/sync_fifo.v
/home/EDA/ic_prjs/tpu/rtl/fifo_array.v

// Data Flow
/home/EDA/ic_prjs/tpu/rtl/data_flow_load.v
/home/EDA/ic_prjs/tpu/rtl/data_flow_load_c.v
/home/EDA/ic_prjs/tpu/rtl/data_delay.v
/home/EDA/ic_prjs/tpu/rtl/delay_array.v
/home/EDA/ic_prjs/tpu/rtl/demux.v

// Systolic Array
/home/EDA/ic_prjs/tpu/rtl/systolic_array.v
/home/EDA/ic_prjs/tpu/rtl/PE_row.v
/home/EDA/ic_prjs/tpu/rtl/PE.v

// Multiplier
/home/EDA/ic_prjs/tpu/rtl/mulit_precision_multiplier/multi_precision_multiplier.v
/home/EDA/ic_prjs/tpu/rtl/mulit_precision_multiplier/int_channel.v
/home/EDA/ic_prjs/tpu/rtl/mulit_precision_multiplier/fp16_channel.v
/home/EDA/ic_prjs/tpu/rtl/mulit_precision_multiplier/bf16_channel.v
/home/EDA/ic_prjs/tpu/rtl/mulit_precision_multiplier/fp32_channel.v
/home/EDA/ic_prjs/tpu/rtl/mulit_precision_multiplier/mux4to1_mul.v
/home/EDA/ic_prjs/tpu/rtl/precision_convert.v

// Accumulator and Adder
/home/EDA/ic_prjs/tpu/rtl/accumulator_array.v
/home/EDA/ic_prjs/tpu/rtl/accumulator.v
/home/EDA/ic_prjs/tpu/rtl/accumulator_control.v
/home/EDA/ic_prjs/tpu/rtl/tree_adder.v
/home/EDA/ic_prjs/tpu/rtl/adder_array_8.v
/home/EDA/ic_prjs/tpu/rtl/multi_precision_adder.v

// Result Processing
/home/EDA/ic_prjs/tpu/rtl/c_matrix_adder.v

// Result Transfer
/home/EDA/ic_prjs/tpu/rtl/transfer_d_to_axi_ctrl.v

// Testbench
/home/EDA/ic_prjs/tpu/tb/tb_tpu_top.v
