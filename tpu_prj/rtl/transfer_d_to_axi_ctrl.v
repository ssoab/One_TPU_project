module transfer_d_to_axi_ctrl #(
 parameter PE_SIZE = 8 ,
 parameter MATRIX_DIM_WIDTH = 8 , // Matrix dimension width
 parameter PRECISION_MODE_WIDTH = 4 , // Precision mode width
 parameter AXI_DATA_WIDTH = 32 ,
 parameter AXI_ADDR_WIDTH = 32 ,
 parameter RAM_ADDR_WIDTH = 5 ,
 parameter RAM_DATA_WIDTH = 32 ,
 parameter MATRIX_D_BASE_ADDR = 32'h0000_C000 
) (
 // Clock and reset
 input wire clk ,
 input wire rst_n ,
 
 // AXI read request interface
 input wire axi_rd_en , // Read enable signal
 input wire [ AXI_ADDR_WIDTH-1:0] axi_rd_addr , // Read request address
 output reg [ AXI_DATA_WIDTH-1:0] axi_rd_data , // Read data
 output reg axi_rd_data_vld , // Read data valid
 
 // CSRRegistersConfiguration
 input wire [ MATRIX_DIM_WIDTH-1:0] matrix_m ,
 input wire [ MATRIX_DIM_WIDTH-1:0] matrix_n ,
 input wire [ PRECISION_MODE_WIDTH-1:0] precision_mode ,
 
 // RAM array D read interface
 output reg [ PE_SIZE-1:0] ram_d_rd_en ,
 output reg [RAM_ADDR_WIDTH*PE_SIZE-1:0] ram_d_rd_addr ,
 input wire [RAM_DATA_WIDTH*PE_SIZE-1:0] ram_d_rd_data ,

 // Transfer control signals
 input wire a_dot_b_add_c_done, // Matrix computation done
 output reg transfer_start , // Start transfer pulse
 output reg [ 15:0] transfer_count , // Transfer data amount
 output reg [ AXI_ADDR_WIDTH-1:0] ram_base_addr , // RAM base address
 output reg [ AXI_ADDR_WIDTH-1:0] axi_target_addr , // AXI target address
 
 // Status signals
 input wire transfer_done , // Transfer done
 input wire [ 1:0] transfer_status // Transfer status
);

 // InternalParameter definitions
 localparam LOG2_PE_SIZE = $clog2(PE_SIZE);
 
 // Precision mode definitions
 localparam PM_INT4_ALL = 4'd0; // ABC Matrix all are INT4
 localparam PM_INT8_ALL = 4'd1; // ABC Matrix all are INT8
 localparam PM_INT4_INT32 = 4'd2; // AB is INT4，C is INT32
 localparam PM_INT8_INT32 = 4'd3; // AB is INT8，C is INT32
 localparam PM_FP16_ALL = 4'd4; // ABC Matrix all are FP16
 localparam PM_BF16_ALL = 4'd5; // ABC Matrix all are BF16
 localparam PM_FP32_ALL = 4'd6; // ABC Matrix all are FP32
 localparam PM_FP16_MIX = 4'd7; // AB is FP16, C is FP32
 localparam PM_BF16_MIX = 4'd8; // AB is BF16, C is FP32

 // Data width type definitions
 localparam DATA_WIDTH_HALF_BYTE = 2'd0;
 localparam DATA_WIDTH_ONE_BYTE = 2'd1;
 localparam DATA_WIDTH_TWO_BYTE = 2'd2;
 localparam DATA_WIDTH_FOUR_BYTE = 2'd3;
 
 // State machine definitions
 localparam IDLE = 2'b00;
 localparam PREPARE = 2'b01;
 localparam WAIT_DONE = 2'b10;
 
 reg [1:0] curr_state;
 reg [1:0] next_state;
 
 // DefinitionLog2 computation function
 function [3:0] get_log2;
 input [7:0] value;
 begin
 case (value)
 8'd1: get_log2 = 4'd0;
 8'd2: get_log2 = 4'd1;
 8'd4: get_log2 = 4'd2;
 8'd8: get_log2 = 4'd3;
 8'd16: get_log2 = 4'd4;
 8'd32: get_log2 = 4'd5;
 8'd64: get_log2 = 4'd6;
 8'd128: get_log2 = 4'd7;
 default: get_log2 = 4'd0;
 endcase
 end
 endfunction

 reg [2:0] data_width_d;
 reg [3:0] log2_n_div_epw_d;
 
 // Compute log2 of matrix dimensions
 wire [3:0] log2_matrix_n = get_log2(matrix_n);
 
 // ComputerowcolIndex
 wire [7:0] row_idx = axi_rd_addr >> log2_n_div_epw_d; // linear_index / matrix_n
 wire [7:0] col_idx = axi_rd_addr & ((1 << log2_n_div_epw_d) - 1); // linear_index % matrix_n
 
 // Compute RAM number and internal address
 wire [LOG2_PE_SIZE-1:0] ram_index = row_idx[LOG2_PE_SIZE-1:0]; // row_idx % PE_SIZE
 wire [RAM_ADDR_WIDTH-1:0] ram_addr = ((row_idx >> LOG2_PE_SIZE) << log2_n_div_epw_d) + col_idx; // (row_idx / PE_SIZE) * matrix_n + col_idx
 
 // Save RAM number for data selection
 reg [LOG2_PE_SIZE-1:0] selected_ram;
 reg [PE_SIZE-1:0] ram_d_rd_data_vld;


 always @(*) begin
 case (precision_mode)
 PM_INT8_ALL, PM_INT4_INT32, PM_INT8_INT32, PM_FP32_ALL, PM_FP16_MIX, PM_BF16_MIX: begin
 data_width_d = DATA_WIDTH_FOUR_BYTE;
 end

 PM_INT4_ALL, PM_FP16_ALL, PM_BF16_ALL: begin
 data_width_d = DATA_WIDTH_TWO_BYTE;
 end

 default: begin
 data_width_d = DATA_WIDTH_FOUR_BYTE;
 end
 endcase
 end
 
 always @(*) begin
 case (data_width_d)
 DATA_WIDTH_TWO_BYTE: begin
 log2_n_div_epw_d = (log2_matrix_n > 2) ? (log2_matrix_n - 2) : 0;
 end
 DATA_WIDTH_FOUR_BYTE: begin
 log2_n_div_epw_d = (log2_matrix_n > 1) ? (log2_matrix_n - 1) : 0;
 end
 default: begin
 log2_n_div_epw_d = (log2_matrix_n > 1) ? (log2_matrix_n - 1) : 0;
 end
 endcase
 end
 
 // State machine implementation
 always @(posedge clk or negedge rst_n) begin
 if (!rst_n)
 curr_state <= IDLE;
 else
 curr_state <= next_state;
 end
 
 // State transition logic
 always @(*) begin
 next_state = curr_state;
 
 case (curr_state)
 IDLE: begin
 if (a_dot_b_add_c_done)
 next_state = PREPARE;
 end
 
 PREPARE: begin
 next_state = WAIT_DONE;
 end
 
 WAIT_DONE: begin
 if (transfer_done)
 next_state = IDLE;
 end
 
 default: next_state = IDLE;
 endcase
 end
 
 // Transfer control signalsGenerate
 always @(posedge clk or negedge rst_n) begin
 if (!rst_n) begin
 transfer_start <= 1'b0;
 transfer_count <= 16'b0;
 axi_target_addr <= 32'b0;
 ram_base_addr <= 32'b0;
 end else begin
 // Default value
 transfer_start <= 1'b0;
 
 case (curr_state)
 IDLE: begin
 // Idle state，Keep default value
 end
 
 PREPARE: begin
 // Compute done, prepare transfer
 transfer_start <= 1'b1; // Trigger transfer start
 transfer_count <= matrix_m << log2_n_div_epw_d; // SettransfertransportCount(MatrixbusElementnum)
 axi_target_addr <= MATRIX_D_BASE_ADDR; // SetTarget address
 ram_base_addr <= 32'b0;
 end
 
 WAIT_DONE: begin
 // Wait for transfer done，No operation
 end
 endcase
 end
 end
 
 // Read request processing
 always @(posedge clk or negedge rst_n) begin
 if (!rst_n) begin
 selected_ram <= {LOG2_PE_SIZE{1'b0}};
 end else if (axi_rd_en) begin
 selected_ram <= ram_index; // Record selected RAM
 end
 end

 always @(posedge clk) begin
 if (|ram_d_rd_en) begin
 ram_d_rd_data_vld <= (1'b1 << ram_index);
 end else begin
 ram_d_rd_data_vld <= {PE_SIZE{1'b0}}; // Clear valid flag
 end
 end
 
 // Address reverse mapping and RAM read control
 integer i;
 always @(*) begin
 // Disable all RAM reads by default
 ram_d_rd_en = {PE_SIZE{1'b0}};
 ram_d_rd_addr = {(RAM_ADDR_WIDTH*PE_SIZE){1'b0}};
 
 // If read request, enable corresponding RAM
 if (axi_rd_en) begin
 ram_d_rd_en = (1'b1 << ram_index); // Only enable corresponding RAM
 
 // SetCorrespondingRAMAddress
 for (i = 0; i < PE_SIZE; i = i + 1) begin
 if (i == ram_index) begin
 ram_d_rd_addr[i*RAM_ADDR_WIDTH +: RAM_ADDR_WIDTH] = ram_addr;
 end
 end
 end
 end
 
 // Data select and output logic
 always @(posedge clk or negedge rst_n) begin
 if (!rst_n) begin
 axi_rd_data <= {AXI_DATA_WIDTH{1'b0}};
 axi_rd_data_vld <= 1'b0;
 end else begin
 // Default invalid
 axi_rd_data_vld <= 1'b0;
 
 // Detect RAM data valid signal
 if (ram_d_rd_data_vld[selected_ram]) begin
 // Select corresponding RAM data
 axi_rd_data <= ram_d_rd_data[selected_ram*RAM_DATA_WIDTH +: RAM_DATA_WIDTH];
 axi_rd_data_vld <= 1'b1;
 end
 end
 end

endmodule