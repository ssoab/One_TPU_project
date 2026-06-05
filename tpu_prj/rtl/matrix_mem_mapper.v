module matrix_mem_mapper #(
 parameter PE_SIZE = 8 ,
 parameter MATRIX_DIM_WIDTH = 8 , // Matrix dimension width
 parameter PRECISION_MODE_WIDTH = 4 , // Precision mode width
 parameter AXI_DATA_WIDTH = 64 ,
 parameter AXI_ADDR_WIDTH = 32 ,
 parameter RAM_ADDR_WIDTH = 5 ,
 parameter RAM_C_ADDR_WIDTH = 4 ,
 parameter RAM_DATA_WIDTH = 64 ,
 parameter MATRIX_A_BASE_ADDR = 32'h0000_0000,
 parameter MATRIX_B_BASE_ADDR = 32'h0000_4000,
 parameter MATRIX_C_BASE_ADDR = 32'h0000_8000,
 parameter MATRIX_D_BASE_ADDR = 32'h0000_C000 
) (
 // Clock and reset
 input wire clk ,
 input wire rst_n ,
 
 // AXI RAM write interface
 input wire ram_wr_en ,
 input wire [ AXI_ADDR_WIDTH-1:0] ram_wr_addr ,
 input wire [ AXI_DATA_WIDTH-1:0] ram_wr_data ,
 input wire [ (AXI_DATA_WIDTH/8)-1:0] ram_wr_strb ,
 
 // CSR register configuration
 input wire [ MATRIX_DIM_WIDTH-1:0] matrix_m ,
 input wire [ MATRIX_DIM_WIDTH-1:0] matrix_n ,
 input wire [ MATRIX_DIM_WIDTH-1:0] matrix_k ,
 input wire [ PRECISION_MODE_WIDTH-1:0] precision_mode ,
 input wire sparse_en ,

 // RAM array A write interface
 output reg [ PE_SIZE-1:0] ram_a_wr_en ,
 output reg [ RAM_ADDR_WIDTH*PE_SIZE-1:0] ram_a_wr_addr ,
 output reg [ RAM_DATA_WIDTH*PE_SIZE-1:0] ram_a_wr_data ,
 output reg [(RAM_DATA_WIDTH/8)*PE_SIZE-1:0] ram_a_wr_strb ,

 output reg a_index_wr_en ,
 output reg [ RAM_ADDR_WIDTH-1:0] a_index_wr_addr ,
 output reg [ RAM_DATA_WIDTH-1:0] a_index_wr_data ,
 
 // RAM array B write interface
 output reg [ PE_SIZE-1:0] ram_b_wr_en ,
 output reg [ RAM_ADDR_WIDTH*PE_SIZE-1:0] ram_b_wr_addr ,
 output reg [ RAM_DATA_WIDTH*PE_SIZE-1:0] ram_b_wr_data ,
 output reg [(RAM_DATA_WIDTH/8)*PE_SIZE-1:0] ram_b_wr_strb ,

 // RAM array C write interface
 output reg [ PE_SIZE-1:0] ram_c_wr_en ,
 output reg [ RAM_C_ADDR_WIDTH*PE_SIZE-1:0] ram_c_wr_addr ,
 output reg [ RAM_DATA_WIDTH*PE_SIZE-1:0] ram_c_wr_data ,
 output reg [(RAM_DATA_WIDTH/8)*PE_SIZE-1:0] ram_c_wr_strb ,

 // MatrixWrite done signal
 output reg ram_a_wr_done , // Matrix AWrite done signal
 output reg ram_b_wr_done , // Matrix BWrite done signal 
 output reg ram_c_wr_done // Matrix CWrite done signal
);

 localparam LOG2_PE_SIZE = $clog2(PE_SIZE);
 localparam REL_RAM_ADDR_WIDTH = RAM_ADDR_WIDTH + $clog2(PE_SIZE);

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

 // Elements per AXI word for each data type
 localparam HALF_BYTE_PER_WORD = 5'd16;
 localparam ONE_BYTE_PER_WORD = 5'd8;
 localparam TWO_BYTE_PER_WORD = 5'd4;
 localparam FOUR_BYTE_PER_WORD = 5'd2;

 localparam ADDR_BYTE_SHIFT = 3; // 64bit=8 bytes，need要Shift right3bit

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

 reg [16-1:0] matrix_a_index_base_addr;
 
 // Determine which matrix is being written based on address range
 wire is_matrix_a = (ram_wr_addr >= MATRIX_A_BASE_ADDR && ram_wr_addr < MATRIX_B_BASE_ADDR);
 wire is_matrix_b = (ram_wr_addr >= MATRIX_B_BASE_ADDR && ram_wr_addr < MATRIX_C_BASE_ADDR);
 wire is_matrix_c = (ram_wr_addr >= MATRIX_C_BASE_ADDR && ram_wr_addr < MATRIX_D_BASE_ADDR);
 wire is_matrix_a_index = (sparse_en && is_matrix_a && (ram_wr_addr >= (matrix_a_index_base_addr << ADDR_BYTE_SHIFT)));
 
 // willAXIwordaddress conversion is 相 to wordAddress
 wire [REL_RAM_ADDR_WIDTH-1:0] rel_word_addr_a = is_matrix_a ? (ram_wr_addr - MATRIX_A_BASE_ADDR) >> ADDR_BYTE_SHIFT : 0;
 wire [REL_RAM_ADDR_WIDTH-1:0] rel_word_addr_b = is_matrix_b ? (ram_wr_addr - MATRIX_B_BASE_ADDR) >> ADDR_BYTE_SHIFT : 0;
 wire [REL_RAM_ADDR_WIDTH-1:0] rel_word_addr_c = is_matrix_c ? (ram_wr_addr - MATRIX_C_BASE_ADDR) >> ADDR_BYTE_SHIFT : 0;

 // Data path register
 reg ram_wr_en_r ;
 reg [AXI_DATA_WIDTH-1:0] ram_wr_data_r ;
 reg [(AXI_DATA_WIDTH/8)-1:0] ram_wr_strb_r ;
 reg [REL_RAM_ADDR_WIDTH-1:0] rel_word_addr_a_r ;
 reg [REL_RAM_ADDR_WIDTH-1:0] rel_word_addr_b_r ;
 reg [REL_RAM_ADDR_WIDTH-1:0] rel_word_addr_c_r ;
 reg is_matrix_a_r ;
 reg is_matrix_b_r ;
 reg is_matrix_c_r ;
 reg is_matrix_a_index_r;

 // Compute log2 of matrix dimensions
 wire [3:0] log2_matrix_m = get_log2(matrix_m);
 wire [3:0] log2_matrix_n = get_log2(matrix_n);
 wire [3:0] log2_matrix_k = get_log2(matrix_k);
 // wire [3:0] log2_matrix_k = get_log2(sparse_en ? (matrix_k >> 1) : matrix_k);
 
 reg [3:0] log2_k_div_epw_a;
 reg [3:0] log2_n_div_epw_b;
 reg [3:0] log2_n_div_epw_c;

 // Matrix A index calculation
 wire [7:0] a_axi_row_idx = rel_word_addr_a_r >> log2_k_div_epw_a ; // Row index = AXI addr / (k/elems_per_word)
 wire [7:0] a_axi_col_idx = rel_word_addr_a_r & ((1 << log2_k_div_epw_a) - 1); // Column offset = AXI addr % (k/elems_per_word)
 
 // Matrix B index calculation
 wire [7:0] b_axi_row_idx = rel_word_addr_b_r >> log2_n_div_epw_b ; // Row index = AXI addr / (n/elems_per_word)
 wire [7:0] b_axi_col_idx = rel_word_addr_b_r & ((1 << log2_n_div_epw_b) - 1); // Column offset = AXI addr % (n/elems_per_word)
 
 // Matrix C index calculation
 wire [7:0] c_axi_row_idx = rel_word_addr_c_r >> log2_n_div_epw_c ; // Row index = AXI addr / (n/elems_per_word)
 wire [7:0] c_axi_col_idx = rel_word_addr_c_r & ((1 << log2_n_div_epw_c) - 1); // Column offset = AXI addr % (n/elems_per_word)
 
 // Detect max row/col index of matrix
 wire a_last_row = (a_axi_row_idx == matrix_m - 1);
 wire a_last_col = (a_axi_col_idx == (1 << log2_k_div_epw_a) - 1);
 wire a_last_data = is_matrix_a_r && ram_wr_en_r && a_last_row && a_last_col;

 // wire b_last_row = (b_axi_row_idx == (sparse_en ? (matrix_k >> 1) : (matrix_k - 1)));
 wire b_last_row = (b_axi_row_idx == matrix_k - 1);
 wire b_last_col = (b_axi_col_idx == (1 << log2_n_div_epw_b) - 1);
 wire b_last_data = is_matrix_b_r && ram_wr_en_r && b_last_row && b_last_col;

 wire c_last_row = (c_axi_row_idx == matrix_m - 1);
 wire c_last_col = (c_axi_col_idx == (1 << log2_n_div_epw_c) - 1);
 wire c_last_data = is_matrix_c_r && ram_wr_en_r && c_last_row && c_last_col;

 // Determine per-matrix data type based on precision_mode
 reg [2:0] data_width_a;
 reg [2:0] data_width_b;
 reg [2:0] data_width_c;

 wire [7:0] b_axi_row_idx_temp = rel_word_addr_b >> log2_n_div_epw_b ;
 wire [7:0] b_axi_col_idx_temp = rel_word_addr_b & ((1 << log2_n_div_epw_b) - 1);
 
 reg [63:0] b_buffer1 [0:7]; // AXI data buffer for B matrix
 reg [63:0] b_buffer2 [0:7]; // AXI data buffer for B matrix

 reg ram_b_wr_done_temp;
 reg ram_b_wr_done_temp2;
 reg ram_b_wr_done_temp3;
 reg ram_b_wr_done_temp4;
 reg [2:0] ram_b_wr_done_cnt;

 reg [PE_SIZE-1:0] b_wr_en_i_temp ;
 reg [RAM_ADDR_WIDTH-1:0] b_wr_addr_i_temp [0:PE_SIZE-1] ;
 reg [RAM_DATA_WIDTH-1:0] b_wr_data_i_temp [0:PE_SIZE-1] ;
 reg [(RAM_DATA_WIDTH/8)-1:0] b_wr_strb_i_temp [0:PE_SIZE-1] ; // Write strobe

 // Generate done signal
 always @(posedge clk or negedge rst_n) begin
 if (!rst_n) begin
 ram_a_wr_done <= 1'b0;
 ram_b_wr_done_temp <= 1'b0;
 ram_c_wr_done <= 1'b0;
 ram_b_wr_done <= 1'b0;
 ram_b_wr_done_temp2 <= 1'b0;
 ram_b_wr_done_temp3 <= 1'b0;
 ram_b_wr_done_temp4 <= 1'b0;
 end else begin
 ram_a_wr_done <= a_last_data;
 // ram_c_wr_done <= c_last_data;
 ram_b_wr_done <= ram_b_wr_done_temp4;
 ram_b_wr_done_temp4 <= ram_b_wr_done_temp3;
 ram_b_wr_done_temp3 <= ram_b_wr_done_temp2;
 ram_b_wr_done_temp2 <= ram_b_wr_done_temp;
 if (matrix_n == 8 && data_width_b == DATA_WIDTH_HALF_BYTE) begin
 // Special handling of done signal for 8-column matrix
 if (is_matrix_b_r && ram_wr_en_r && b_last_col) begin
 // Set done signal when B matrix row write completes
 if (b_axi_row_idx == 7) begin
 ram_b_wr_done_temp <= 1'b1;
 end else begin
 ram_b_wr_done_temp <= 1'b0;
 end
 end else begin
 ram_b_wr_done_temp <= 1'b0;
 end
 end else if ((matrix_n == 16 || matrix_n == 32) && data_width_b == DATA_WIDTH_HALF_BYTE) begin
 ram_b_wr_done_temp <= b_last_data;
 end else begin
 ram_b_wr_done <= b_last_data;
 ram_b_wr_done_temp <= b_last_data;
 end

 if (matrix_n == 8 && data_width_c == DATA_WIDTH_HALF_BYTE) begin
 // Special handling of done signal for 8-column matrix
 if (is_matrix_c_r && ram_wr_en_r && c_last_col) begin
 // When Matrix C row write completes, set done signal
 if (c_axi_row_idx == 15) begin
 ram_c_wr_done <= 1'b1;
 end else begin
 ram_c_wr_done <= 1'b0;
 end
 end else begin
 ram_c_wr_done <= 1'b0;
 end
 end else begin
 ram_c_wr_done <= c_last_data;
 end
 end
 end
 
 integer m;
 reg flag_temp, flag_temp1;
 always @(posedge clk or negedge rst_n) begin
 if (!rst_n) begin
 ram_b_wr_done_cnt <= 3'b0;
 flag_temp <= 1'b0;
 flag_temp1 <= 1'b0;
 for (m = 0; m < PE_SIZE; m = m + 1) begin
 b_wr_en_i_temp[m] <= 1'b0;
 b_wr_addr_i_temp[m] <= 0;
 b_wr_data_i_temp[m] <= 0;
 b_wr_strb_i_temp[m] <= 0;
 end
 end else begin
 if (is_matrix_b_r && data_width_b == DATA_WIDTH_HALF_BYTE && ram_b_wr_done_temp) begin
 flag_temp <= 1'b1;
 end
 if (is_matrix_b_r && ram_wr_en_r && data_width_b == DATA_WIDTH_HALF_BYTE) begin
 flag_temp1 <= 1'b1;
 end
 if (flag_temp) begin
 // if (flag_temp) begin
 if (ram_b_wr_done_cnt == 0) begin
 for (m = 0; m < PE_SIZE; m = m + 1) begin
 b_wr_en_i_temp[m] <= 1'b1;
 b_wr_addr_i_temp[m] <= 1;
 b_wr_data_i_temp[m] <= b_buffer1[m]; 
 b_wr_strb_i_temp[m] <= 8'b11111111;
 end
 ram_b_wr_done_cnt <= 3'b1;
 end else if (ram_b_wr_done_cnt == 1) begin
 for (m = 0; m < PE_SIZE; m = m + 1) begin
 b_wr_en_i_temp[m] <= 1'b1;
 b_wr_addr_i_temp[m] <= 3;
 b_wr_data_i_temp[m] <= b_buffer2[m]; 
 b_wr_strb_i_temp[m] <= 8'b11111111;
 end
 ram_b_wr_done_cnt <= 2;
 end else if (ram_b_wr_done_cnt == 2) begin
 b_wr_en_i_temp <= 0;
 ram_b_wr_done_cnt <= 0;
 flag_temp <= 1'b0;
 flag_temp1 <= 1'b0;
 end
 // end
 end
 end
 end

 always @(*) begin
 if (sparse_en) begin
 case (precision_mode)
 PM_INT4_ALL, PM_INT4_INT32: begin
 case (matrix_m)
 8'd32: matrix_a_index_base_addr = MATRIX_A_BASE_ADDR + 32;
 8'd16: matrix_a_index_base_addr = MATRIX_A_BASE_ADDR + 16;
 8'd8: matrix_a_index_base_addr = MATRIX_A_BASE_ADDR + 8 ;
 default: matrix_a_index_base_addr = MATRIX_A_BASE_ADDR + 32;
 endcase
 end

 PM_INT8_ALL, PM_INT8_INT32: begin
 case (matrix_m)
 8'd32: matrix_a_index_base_addr = MATRIX_A_BASE_ADDR + 32;
 8'd16: matrix_a_index_base_addr = MATRIX_A_BASE_ADDR + 16;
 8'd8: matrix_a_index_base_addr = MATRIX_A_BASE_ADDR + 8 ;
 default: matrix_a_index_base_addr = MATRIX_A_BASE_ADDR + 64;
 endcase
 end
 
 PM_FP16_ALL, PM_BF16_ALL, PM_FP16_MIX, PM_BF16_MIX: begin
 case (matrix_m)
 8'd32: matrix_a_index_base_addr = MATRIX_A_BASE_ADDR + 64;
 8'd16: matrix_a_index_base_addr = MATRIX_A_BASE_ADDR + 32;
 8'd8: matrix_a_index_base_addr = MATRIX_A_BASE_ADDR + 16;
 default: matrix_a_index_base_addr = MATRIX_A_BASE_ADDR + 64;
 endcase
 end
 PM_FP32_ALL: begin
 case (matrix_m)
 8'd32: matrix_a_index_base_addr = MATRIX_A_BASE_ADDR + 128;
 8'd16: matrix_a_index_base_addr = MATRIX_A_BASE_ADDR + 64 ;
 8'd8: matrix_a_index_base_addr = MATRIX_A_BASE_ADDR + 32 ;
 default: matrix_a_index_base_addr = MATRIX_A_BASE_ADDR + 128;
 endcase
 end

 default: matrix_a_index_base_addr = MATRIX_A_BASE_ADDR;
 endcase
 end else begin
 matrix_a_index_base_addr = MATRIX_A_BASE_ADDR;
 end
 end

 always @(*) begin
 case (precision_mode)
 PM_INT4_ALL: begin
 data_width_a = DATA_WIDTH_HALF_BYTE;
 data_width_b = DATA_WIDTH_HALF_BYTE;
 data_width_c = DATA_WIDTH_HALF_BYTE;
 end
 PM_INT8_ALL: begin
 data_width_a = DATA_WIDTH_ONE_BYTE;
 data_width_b = DATA_WIDTH_ONE_BYTE;
 data_width_c = DATA_WIDTH_ONE_BYTE;
 end
 PM_INT4_INT32: begin
 data_width_a = DATA_WIDTH_HALF_BYTE;
 data_width_b = DATA_WIDTH_HALF_BYTE;
 data_width_c = DATA_WIDTH_FOUR_BYTE;
 end
 PM_INT8_INT32: begin
 data_width_a = DATA_WIDTH_ONE_BYTE;
 data_width_b = DATA_WIDTH_ONE_BYTE;
 data_width_c = DATA_WIDTH_FOUR_BYTE;
 end
 PM_FP16_ALL: begin
 data_width_a = DATA_WIDTH_TWO_BYTE;
 data_width_b = DATA_WIDTH_TWO_BYTE;
 data_width_c = DATA_WIDTH_TWO_BYTE;
 end
 PM_BF16_ALL: begin
 data_width_a = DATA_WIDTH_TWO_BYTE;
 data_width_b = DATA_WIDTH_TWO_BYTE;
 data_width_c = DATA_WIDTH_TWO_BYTE;
 end
 PM_FP32_ALL: begin
 data_width_a = DATA_WIDTH_FOUR_BYTE;
 data_width_b = DATA_WIDTH_FOUR_BYTE;
 data_width_c = DATA_WIDTH_FOUR_BYTE;
 end
 PM_FP16_MIX: begin
 data_width_a = DATA_WIDTH_TWO_BYTE;
 data_width_b = DATA_WIDTH_TWO_BYTE;
 data_width_c = DATA_WIDTH_FOUR_BYTE;
 end
 PM_BF16_MIX: begin
 data_width_a = DATA_WIDTH_TWO_BYTE;
 data_width_b = DATA_WIDTH_TWO_BYTE;
 data_width_c = DATA_WIDTH_FOUR_BYTE;
 end

 default: begin
 data_width_a = DATA_WIDTH_ONE_BYTE;
 data_width_b = DATA_WIDTH_ONE_BYTE;
 data_width_c = DATA_WIDTH_ONE_BYTE;
 end
 endcase
 end
 
 // Compute parameters for matrix A
 always @(*) begin
 if (!sparse_en) begin
 case (data_width_a)
 DATA_WIDTH_HALF_BYTE: begin
 log2_k_div_epw_a = (log2_matrix_k > 4) ? (log2_matrix_k - 4) : 0;
 end
 DATA_WIDTH_ONE_BYTE: begin
 log2_k_div_epw_a = (log2_matrix_k > 3) ? (log2_matrix_k - 3) : 0;
 end
 DATA_WIDTH_TWO_BYTE: begin
 log2_k_div_epw_a = (log2_matrix_k > 2) ? (log2_matrix_k - 2) : 0;
 end
 DATA_WIDTH_FOUR_BYTE: begin
 log2_k_div_epw_a = (log2_matrix_k > 1) ? (log2_matrix_k - 1) : 0;
 end
 default: begin
 log2_k_div_epw_a = (log2_matrix_k > 3) ? (log2_matrix_k - 3) : 0;
 end
 endcase
 end else begin
 case (data_width_a)
 DATA_WIDTH_HALF_BYTE: begin
 log2_k_div_epw_a = (log2_matrix_k > 5) ? (log2_matrix_k - 5) : 0;
 end
 DATA_WIDTH_ONE_BYTE: begin
 log2_k_div_epw_a = (log2_matrix_k > 4) ? (log2_matrix_k - 4) : 0;
 end
 DATA_WIDTH_TWO_BYTE: begin
 log2_k_div_epw_a = (log2_matrix_k > 3) ? (log2_matrix_k - 3) : 0;
 end
 DATA_WIDTH_FOUR_BYTE: begin
 log2_k_div_epw_a = (log2_matrix_k > 2) ? (log2_matrix_k - 2) : 0;
 end
 default: begin
 log2_k_div_epw_a = (log2_matrix_k > 4) ? (log2_matrix_k - 4) : 0;
 end
 endcase
 end
 
 end
 
 // Compute parameters for matrix B
 always @(*) begin
 case (data_width_b)
 DATA_WIDTH_HALF_BYTE: begin
 log2_n_div_epw_b = (log2_matrix_n > 4) ? (log2_matrix_n - 4) : 0;
 end
 DATA_WIDTH_ONE_BYTE: begin
 log2_n_div_epw_b = (log2_matrix_n > 3) ? (log2_matrix_n - 3) : 0;
 end
 DATA_WIDTH_TWO_BYTE: begin
 log2_n_div_epw_b = (log2_matrix_n > 2) ? (log2_matrix_n - 2) : 0;
 end
 DATA_WIDTH_FOUR_BYTE: begin
 log2_n_div_epw_b = (log2_matrix_n > 1) ? (log2_matrix_n - 1) : 0;
 end
 default: begin
 log2_n_div_epw_b = (log2_matrix_n > 3) ? (log2_matrix_n - 3) : 0;
 end
 endcase
 end
 
 // Compute parameters for matrix C
 always @(*) begin
 case (data_width_c)
 DATA_WIDTH_HALF_BYTE: begin
 log2_n_div_epw_c = (log2_matrix_n > 4) ? (log2_matrix_n - 4) : 0;
 end
 DATA_WIDTH_ONE_BYTE: begin
 log2_n_div_epw_c = (log2_matrix_n > 3) ? (log2_matrix_n - 3) : 0;
 end
 DATA_WIDTH_TWO_BYTE: begin
 log2_n_div_epw_c = (log2_matrix_n > 2) ? (log2_matrix_n - 2) : 0;
 end
 DATA_WIDTH_FOUR_BYTE: begin
 log2_n_div_epw_c = (log2_matrix_n > 1) ? (log2_matrix_n - 1) : 0;
 end
 default: begin
 log2_n_div_epw_c = (log2_matrix_n > 3) ? (log2_matrix_n - 3) : 0;
 end
 endcase
 end
 
 // Register input signals for timing stability
 always @(posedge clk or negedge rst_n) begin
 if (!rst_n) begin
 ram_wr_en_r <= 1'b0 ;
 ram_wr_data_r <= {AXI_DATA_WIDTH{1'b0}} ;
 ram_wr_strb_r <= {(AXI_DATA_WIDTH/8){1'b0}} ;
 rel_word_addr_a_r <= {REL_RAM_ADDR_WIDTH{1'b0}} ;
 rel_word_addr_b_r <= {REL_RAM_ADDR_WIDTH{1'b0}} ;
 rel_word_addr_c_r <= {REL_RAM_ADDR_WIDTH{1'b0}} ;
 is_matrix_a_r <= 1'b0 ;
 is_matrix_b_r <= 1'b0 ;
 is_matrix_c_r <= 1'b0 ;
 is_matrix_a_index_r <= 1'b0 ;
 end else begin
 ram_wr_en_r <= ram_wr_en ;
 ram_wr_data_r <= ram_wr_data ;
 ram_wr_strb_r <= ram_wr_strb ;
 rel_word_addr_a_r <= rel_word_addr_a ;
 rel_word_addr_b_r <= rel_word_addr_b ;
 rel_word_addr_c_r <= rel_word_addr_c ;
 is_matrix_a_r <= is_matrix_a ;
 is_matrix_b_r <= is_matrix_b ;
 is_matrix_c_r <= is_matrix_c ;
 is_matrix_a_index_r <= is_matrix_a_index ;
 end
 end

 
 // Matrix A write control signals
 reg [PE_SIZE-1:0] a_wr_en_i ;
 reg [RAM_ADDR_WIDTH-1:0] a_wr_addr_i [0:PE_SIZE-1] ;
 reg [RAM_DATA_WIDTH-1:0] a_wr_data_i [0:PE_SIZE-1] ;
 reg [(RAM_DATA_WIDTH/8)-1:0] a_wr_strb_i [0:PE_SIZE-1] ; // Write strobe
 
 // Matrix A write control logic
 integer i;
 reg [LOG2_PE_SIZE-1:0] a_ram_idx;
 reg [RAM_ADDR_WIDTH-1:0] a_ram_addr;
 
 always @(*) begin
 // Initialize all signals
 a_wr_en_i = {PE_SIZE{1'b0}};
 for (i = 0; i < PE_SIZE; i = i + 1) begin
 a_wr_addr_i[i] = {RAM_ADDR_WIDTH{1'b0}} ;
 a_wr_data_i[i] = {RAM_DATA_WIDTH{1'b0}} ;
 a_wr_strb_i[i] = {(RAM_DATA_WIDTH/8){1'b0}};
 end
 
 // Handle matrix A write - rows mapped to different RAMs
 if (is_matrix_a_r && ram_wr_en_r) begin
 // Determine which row the current data belongs to
 a_ram_idx = a_axi_row_idx[LOG2_PE_SIZE-1:0]; // Row index % PE_SIZE
 
 // RAM addr = (row_idx/PE_SIZE) * (k/elems_per_word) + col_offset
 a_ram_addr = ((a_axi_row_idx >> LOG2_PE_SIZE) << log2_k_div_epw_a) + a_axi_col_idx;
 
 // Enable corresponding RAM and set address/data
 a_wr_en_i[a_ram_idx] = 1'b1 ;
 a_wr_addr_i[a_ram_idx] = a_ram_addr ;
 a_wr_data_i[a_ram_idx] = ram_wr_data_r;
 a_wr_strb_i[a_ram_idx] = ram_wr_strb_r; // Use AXI write strobe signal
 end
 end

 always @(*) begin
 if (is_matrix_a_index_r && ram_wr_en_r) begin
 a_index_wr_en = 1'b1;
 a_index_wr_addr = rel_word_addr_a_r[RAM_ADDR_WIDTH-1:0] - matrix_a_index_base_addr;
 a_index_wr_data = ram_wr_data_r[RAM_DATA_WIDTH-1:0];
 end else if (a_last_data) begin
 a_index_wr_en = 1'b1;
 a_index_wr_addr = {RAM_ADDR_WIDTH{1'b0}};
 a_index_wr_data = {RAM_DATA_WIDTH{1'b0}};
 end else begin
 a_index_wr_en = 1'b0;
 a_index_wr_addr = {RAM_ADDR_WIDTH{1'b0}};
 a_index_wr_data = {RAM_DATA_WIDTH{1'b0}};
 end
 end
 
 // Matrix B write control signals
 reg [PE_SIZE-1:0] b_wr_en_i ;
 reg [RAM_ADDR_WIDTH-1:0] b_wr_addr_i [0:PE_SIZE-1] ;
 reg [RAM_DATA_WIDTH-1:0] b_wr_data_i [0:PE_SIZE-1] ;
 reg [(RAM_DATA_WIDTH/8)-1:0] b_wr_strb_i [0:PE_SIZE-1] ; // Write strobe
 
 // Temporary variables for B matrix write control
 reg [7:0] b_col_base ; // 8 bits sufficient for column base address
 reg [7:0] curr_col ; // Current column being processed
 reg [RAM_ADDR_WIDTH-1:0] b_ram_addr ; // RAMAddress
 reg [2:0] byte_pos ; // Byte position (0-7)
 reg [1:0] byte_pair_pos ; // Half-word position (0-3)
 reg byte_four_pos ; // Four-byte position (0-1)
 reg [7:0] data_bytes [0:7] ; // 8 bytes of split AXI data

 reg [127:0] buf_bytes_n32[0:1] ;
 reg [127:0] buf_bytes_n16 ;
 reg [7:0] buf_bytes_n8[0:7] ;

 integer j;
 always @(posedge clk or negedge rst_n) begin
 if (!rst_n) begin
 for (j = 0; j < 2; j = j + 1) begin
 buf_bytes_n32[j] <= 128'b0;
 end
 for (j = 0; j < 8; j = j + 1) begin
 buf_bytes_n8[j] <= 8'b0;
 end
 buf_bytes_n16 <= 128'b0;
 end else begin
 if (is_matrix_b && ram_wr_en) begin
 if (data_width_b == DATA_WIDTH_HALF_BYTE) begin
 if (!b_axi_row_idx_temp[0]) begin
 // When row index is even, process lower 4 bits
 for (j = 0; j < HALF_BYTE_PER_WORD; j = j + 1) begin
 buf_bytes_n32[b_axi_col_idx_temp][j*8+:4] <= ram_wr_data[j*4+:4];
 buf_bytes_n16[j*8+:4] <= ram_wr_data[j*4+:4];
 end
 end else begin
 // When row index is odd, process upper 4 bits
 for (j = 0; j < HALF_BYTE_PER_WORD; j = j + 1) begin
 buf_bytes_n32[b_axi_col_idx_temp][(j*8+4)+:4] <= ram_wr_data[j*4+:4];
 buf_bytes_n16[(j*8+4)+:4] <= ram_wr_data[j*4+:4];
 end
 end
 for (j = 0; j < 8; j = j + 1) begin
 buf_bytes_n8[j] <= {ram_wr_data[(j*4+32)+:4],ram_wr_data[j*4+:4]};
 end
 end
 end
 end
 end
 integer k;
 always @(posedge clk or negedge rst_n) begin
 if (!rst_n) begin
 for (k = 0; k < 8; k = k + 1) begin
 b_buffer1[k] <= 64'b0;
 b_buffer2[k] <= 64'b0;
 end
 end else begin
 if (is_matrix_b_r && ram_wr_en_r && data_width_b == DATA_WIDTH_HALF_BYTE) begin
 if (matrix_n == 32) begin
 if (b_axi_col_idx == 0) begin
 for (k = 0; k < 8; k = k + 1) begin
 b_buffer1[k][(b_axi_row_idx*4)+:4] <= ram_wr_data_r[(k*4+32)+:4];
 end
 end else if (b_axi_col_idx == 1) begin
 for (k = 0; k < 8; k = k + 1) begin
 b_buffer2[k][(b_axi_row_idx*4)+:4] <= ram_wr_data_r[(k*4+32)+:4];
 end
 end
 end else if (matrix_n == 16) begin
 for (k = 0; k < 8; k = k + 1) begin
 b_buffer1[k][(b_axi_row_idx*4)+:4] <= ram_wr_data_r[(k*4+32)+:4];
 end
 end
 
 end
 end
 end

 // Matrix B write control logic
 always @(*) begin
 // Initialize all signals
 b_wr_en_i = {PE_SIZE{1'b0}};
 for (i = 0; i < PE_SIZE; i = i + 1) begin
 b_wr_addr_i[i] = {RAM_ADDR_WIDTH{1'b0}} ;
 b_wr_data_i[i] = {RAM_DATA_WIDTH{1'b0}} ;
 b_wr_strb_i[i] = {(RAM_DATA_WIDTH/8){1'b0}};
 end
 
 // Parse AXI data bytes (little-endian) (little-endian)
 data_bytes[0] = ram_wr_data_r[ 7: 0];
 data_bytes[1] = ram_wr_data_r[15: 8];
 data_bytes[2] = ram_wr_data_r[23:16];
 data_bytes[3] = ram_wr_data_r[31:24];
 data_bytes[4] = ram_wr_data_r[39:32];
 data_bytes[5] = ram_wr_data_r[47:40];
 data_bytes[6] = ram_wr_data_r[55:48];
 data_bytes[7] = ram_wr_data_r[63:56];
 
 // Handle matrix B write
 if (is_matrix_b_r && ram_wr_en_r) begin
 // Calculate starting column index of elements in AXI data
 case (data_width_b)
 DATA_WIDTH_HALF_BYTE: b_col_base = {b_axi_col_idx, 4'b0000}; // multiply by 16
 DATA_WIDTH_ONE_BYTE: b_col_base = {b_axi_col_idx, 3'b000 }; // multiply by 8
 DATA_WIDTH_TWO_BYTE: b_col_base = {b_axi_col_idx, 2'b00 }; // multiply by 4
 DATA_WIDTH_FOUR_BYTE: b_col_base = {b_axi_col_idx, 1'b0 }; // multiply by 2
 default: b_col_base = {b_axi_col_idx, 3'b000 };
 endcase
 
 case (data_width_b)
 DATA_WIDTH_HALF_BYTE: begin
 if (matrix_n == 32 || matrix_n == 16) begin
 // Determine row position in 32-bit word for byte write position
 byte_pos = b_axi_row_idx[3:1]; // Row index % 4, corresponding byte position
 
 // Calculate RAM base address：b_axi_row_idx / 8
 b_ram_addr = b_axi_row_idx >> 4;

 // Process each INT4 element (one AXI word contains8 INT4)
 for (i = 0; i < HALF_BYTE_PER_WORD / 2; i = i + 1) begin
 curr_col = b_col_base + i;
 if (curr_col < matrix_n) begin
 // Determine RAM ID = col_num % PE_SIZE
 b_wr_en_i[curr_col[LOG2_PE_SIZE-1:0]] = 1'b1;
 
 // Column base addr = (col_num/PE_SIZE) * (k/8)
 b_wr_addr_i[curr_col[LOG2_PE_SIZE-1:0]] = 
 ((curr_col >> LOG2_PE_SIZE) << (log2_matrix_k - 4)) + b_ram_addr;
 
 // Write strobe：Byte at corresponding row position (byte_pos-th)
 b_wr_strb_i[curr_col[LOG2_PE_SIZE-1:0]] = 8'b00000001 << byte_pos;
 
 // Data：Place corresponding byte at correct position
 // Byte i placed at byte_pos-th position
 b_wr_data_i[curr_col[LOG2_PE_SIZE-1:0]] = {56'b0, buf_bytes_n32[b_axi_col_idx][i*8+:8]} << (byte_pos * 8);
 end
 end
 end else if (matrix_n == 8) begin
 byte_pos = b_axi_row_idx[2:0]; // Row index % 8, corresponding byte position
 for (i = 0; i < 8; i = i + 1) begin
 b_wr_en_i[i] = 1'b1;
 b_wr_addr_i[i] = {{RAM_ADDR_WIDTH{1'b0}}};
 b_wr_strb_i[i] = 8'b00000001 << byte_pos;
 b_wr_data_i[i] = {56'b0, buf_bytes_n8[i]} << (byte_pos * 8);
 end
 end
 
 end

 DATA_WIDTH_ONE_BYTE: begin
 // Determine row position in 64-bit word for byte write position
 byte_pos = b_axi_row_idx[2:0]; // Row index % 8, corresponding byte position

 // Calculate RAM base address：b_axi_row_idx / 8
 b_ram_addr = b_axi_row_idx >> 3;

 // Process each INT8 element (one AXI word contains8 INT8)
 for (i = 0; i < ONE_BYTE_PER_WORD; i = i + 1) begin
 curr_col = b_col_base + i;
 if (curr_col < matrix_n) begin
 // Determine RAM ID = col_num % PE_SIZE
 b_wr_en_i[curr_col[LOG2_PE_SIZE-1:0]] = 1'b1;
 
 // Column base addr = (col_num/PE_SIZE) * (k/8)
 b_wr_addr_i[curr_col[LOG2_PE_SIZE-1:0]] = 
 ((curr_col >> LOG2_PE_SIZE) << (log2_matrix_k - 3)) + b_ram_addr;
 
 // Write strobe：Byte at corresponding row position (byte_pos-th)
 b_wr_strb_i[curr_col[LOG2_PE_SIZE-1:0]] = 8'b00000001 << byte_pos;
 
 // Data：Place corresponding byte at correct position
 // Byte i placed at byte_pos-th position
 b_wr_data_i[curr_col[LOG2_PE_SIZE-1:0]] = {56'b0, data_bytes[i]} << (byte_pos * 8);
 end
 end
 end

 DATA_WIDTH_TWO_BYTE: begin
 // Determine row position in 16-bit half-word
 byte_pair_pos = b_axi_row_idx[1:0]; // Row index % 4

 // Calculate RAM base address：b_axi_row_idx / 4
 b_ram_addr = b_axi_row_idx >> 2;
 
 // Process each FP16 element (one AXI word contains4 FP16)
 for (i = 0; i < TWO_BYTE_PER_WORD; i = i + 1) begin
 curr_col = b_col_base + i;
 if (curr_col < matrix_n) begin
 // Determine RAM ID
 b_wr_en_i[curr_col[LOG2_PE_SIZE-1:0]] = 1'b1;
 
 // Column base address
 b_wr_addr_i[curr_col[LOG2_PE_SIZE-1:0]] = 
 ((curr_col >> LOG2_PE_SIZE) << (log2_matrix_k - 2)) + b_ram_addr;
 
 // Write strobe：Corresponding half-word position (2 bytes)
 b_wr_strb_i[curr_col[LOG2_PE_SIZE-1:0]] = 8'b00000011 << (byte_pair_pos * 2);
 
 // Data：Extract 16-bit data from AXI data and place at correct position
 case (i)
 0: b_wr_data_i[curr_col[LOG2_PE_SIZE-1:0]] = {48'b0, ram_wr_data_r[15:0]} << (byte_pair_pos * 16);
 1: b_wr_data_i[curr_col[LOG2_PE_SIZE-1:0]] = {48'b0, ram_wr_data_r[31:16]} << (byte_pair_pos * 16);
 2: b_wr_data_i[curr_col[LOG2_PE_SIZE-1:0]] = {48'b0, ram_wr_data_r[47:32]} << (byte_pair_pos * 16);
 3: b_wr_data_i[curr_col[LOG2_PE_SIZE-1:0]] = {48'b0, ram_wr_data_r[63:48]} << (byte_pair_pos * 16);
 endcase
 end
 end
 end

 DATA_WIDTH_FOUR_BYTE: begin
 // Determine row position in 32-bit word
 byte_four_pos = b_axi_row_idx[0]; // Row index % 2
 
 // Calculate RAM base address：b_axi_row_idx / 2
 b_ram_addr = b_axi_row_idx >> 1;

 // Process each FP32 element (one AXI word contains2 FP32)
 for (i = 0; i < FOUR_BYTE_PER_WORD; i = i + 1) begin
 curr_col = b_col_base + i;
 if (curr_col < matrix_n) begin
 // Determine RAM ID
 b_wr_en_i[curr_col[LOG2_PE_SIZE-1:0]] = 1'b1;
 
 // Column base address
 b_wr_addr_i[curr_col[LOG2_PE_SIZE-1:0]] = 
 ((curr_col >> LOG2_PE_SIZE) << (log2_matrix_k - 1)) + b_ram_addr;
 
 // Write strobe：CorrespondingHalf-word position
 b_wr_strb_i[curr_col[LOG2_PE_SIZE-1:0]] = 
 byte_four_pos ? 8'b11110000 : 8'b00001111;

 // Data：place FP32 word放 at correct position
 if (i == 0) begin
 b_wr_data_i[curr_col[LOG2_PE_SIZE-1:0]] = 
 byte_four_pos ? {ram_wr_data_r[31:0], 32'b0} : {32'b0, ram_wr_data_r[31:0]};
 end else begin
 b_wr_data_i[curr_col[LOG2_PE_SIZE-1:0]] = 
 byte_four_pos ? {ram_wr_data_r[63:32], 32'b0} : {32'b0, ram_wr_data_r[63:32]};
 end
 end
 end
 end

 default: begin
 // Default to INT8 processing
 // Determine row position in 64-bit word for byte write position
 byte_pos = b_axi_row_idx[2:0]; // Row index % 8, corresponding byte position

 // Calculate RAM base address：b_axi_row_idx / 8
 b_ram_addr = b_axi_row_idx >> 3;

 // Process each INT8 element (one AXI word contains8 INT8)
 for (i = 0; i < ONE_BYTE_PER_WORD; i = i + 1) begin
 curr_col = b_col_base + i;
 if (curr_col < matrix_n) begin
 // Determine RAM ID = col_num % PE_SIZE
 b_wr_en_i[curr_col[LOG2_PE_SIZE-1:0]] = 1'b1;
 
 // Column base addr = (col_num/PE_SIZE) * (k/8)
 b_wr_addr_i[curr_col[LOG2_PE_SIZE-1:0]] = 
 ((curr_col >> LOG2_PE_SIZE) << (log2_matrix_k - 3)) + b_ram_addr;
 
 // Write strobe：Byte at corresponding row position (byte_pos-th)
 b_wr_strb_i[curr_col[LOG2_PE_SIZE-1:0]] = 8'b00000001 << byte_pos;
 
 // Data：Place corresponding byte at correct position
 // Byte i placed at byte_pos-th position
 b_wr_data_i[curr_col[LOG2_PE_SIZE-1:0]] = {56'b0, data_bytes[i]} << (byte_pos * 8);
 end
 end
 end
 endcase
 end
 end
 
 // Matrix C write control signals
 reg [PE_SIZE-1:0] c_wr_en_i ;
 reg [RAM_C_ADDR_WIDTH-1:0] c_wr_addr_i [0:PE_SIZE-1] ;
 reg [RAM_DATA_WIDTH-1:0] c_wr_data_i [0:PE_SIZE-1] ;
 reg [(RAM_DATA_WIDTH/8)-1:0] c_wr_strb_i [0:PE_SIZE-1] ; // Write strobe
 
 // Matrix C write control logic
 reg [LOG2_PE_SIZE-1:0] c_ram_idx;
 reg [RAM_C_ADDR_WIDTH-1:0] c_ram_addr;
 reg byte_pos_c;
 reg [2:0] c_ram_idx_temp;
 
 always @(*) begin
 // Initialize all signals
 c_wr_en_i = {PE_SIZE{1'b0}};
 for (i = 0; i < PE_SIZE; i = i + 1) begin
 c_wr_addr_i[i] = {RAM_C_ADDR_WIDTH{1'b0}} ;
 c_wr_data_i[i] = {RAM_DATA_WIDTH{1'b0}} ;
 c_wr_strb_i[i] = {(RAM_DATA_WIDTH/8){1'b0}};
 end
 byte_pos_c = 1'b0;
 
 // Handle matrix C write - similar to A, rows mapped to different RAMs
 if (is_matrix_c_r && ram_wr_en_r) begin

 if (data_width_c == DATA_WIDTH_HALF_BYTE && matrix_n == 8) begin

 byte_pos_c = c_axi_row_idx[2];
 c_ram_idx_temp = {c_axi_row_idx[1:0],1'b0};
 c_ram_addr = c_axi_row_idx[3];

 c_wr_en_i[c_ram_idx_temp] = 1'b1;
 c_wr_addr_i[c_ram_idx_temp] = c_ram_addr;
 c_wr_data_i[c_ram_idx_temp] = {32'b0,ram_wr_data_r[31:0]} << (byte_pos_c ? 32 : 0);
 c_wr_strb_i[c_ram_idx_temp] = 8'b00001111 << (byte_pos_c ? 4 : 0);

 c_wr_en_i[c_ram_idx_temp+1] = 1'b1;
 c_wr_addr_i[c_ram_idx_temp+1] = c_ram_addr;
 c_wr_data_i[c_ram_idx_temp+1] = {32'b0,ram_wr_data_r[63:32]} << (byte_pos_c ? 32 : 0);
 c_wr_strb_i[c_ram_idx_temp+1] = 8'b00001111 << (byte_pos_c ? 4 : 0);

 end else begin
 // Determine which row the current data belongs to
 c_ram_idx = c_axi_row_idx[LOG2_PE_SIZE-1:0]; // Row index % PE_SIZE
 
 // Calculate RAM memory address：(Row index/PE_SIZE) * (n/elems_per_word) + Column offset
 c_ram_addr = ((c_axi_row_idx >> LOG2_PE_SIZE) << log2_n_div_epw_c) + c_axi_col_idx;
 
 // Enable corresponding RAM and set address/data
 c_wr_en_i[c_ram_idx] = 1'b1 ;
 c_wr_addr_i[c_ram_idx] = c_ram_addr ;
 c_wr_data_i[c_ram_idx] = ram_wr_data_r;
 c_wr_strb_i[c_ram_idx] = ram_wr_strb_r; // Use AXI write strobe signal
 end
 
 end
 end
 
 // Output flattening - Matrix A RAM interface signals
 always @(*) begin
 ram_a_wr_en = a_wr_en_i;
 
 // Initialize output ports
 ram_a_wr_addr = {(RAM_ADDR_WIDTH*PE_SIZE){1'b0}} ;
 ram_a_wr_data = {(RAM_DATA_WIDTH*PE_SIZE){1'b0}} ;
 ram_a_wr_strb = {((RAM_DATA_WIDTH/8)*PE_SIZE){1'b0}};
 
 // Flatten array into bit-width expanded output vector
 for (i = 0; i < PE_SIZE; i = i + 1) begin
 ram_a_wr_addr[i*RAM_ADDR_WIDTH +: RAM_ADDR_WIDTH] = a_wr_addr_i[i];
 ram_a_wr_data[i*RAM_DATA_WIDTH +: RAM_DATA_WIDTH] = a_wr_data_i[i];
 ram_a_wr_strb[i*(RAM_DATA_WIDTH/8) +: (RAM_DATA_WIDTH/8)] = a_wr_strb_i[i];
 end
 end
 
 // Output flattening - Matrix B RAM interface signals
 always @(*) begin
 ram_b_wr_en = {PE_SIZE{1'b0}};
 
 // Initialize output ports
 ram_b_wr_addr = {(RAM_ADDR_WIDTH*PE_SIZE){1'b0}} ;
 ram_b_wr_data = {(RAM_DATA_WIDTH*PE_SIZE){1'b0}} ;
 ram_b_wr_strb = {((RAM_DATA_WIDTH/8)*PE_SIZE){1'b0}};
 
 if (flag_temp) begin
 // if 果Matrix BWrite done signal is set，Use临时changecount
 for (i = 0; i < PE_SIZE; i = i + 1) begin
 ram_b_wr_en[i] = b_wr_en_i_temp[i];
 ram_b_wr_addr[i*RAM_ADDR_WIDTH +: RAM_ADDR_WIDTH] = b_wr_addr_i_temp[i];
 ram_b_wr_data[i*RAM_DATA_WIDTH +: RAM_DATA_WIDTH] = b_wr_data_i_temp[i];
 ram_b_wr_strb[i*(RAM_DATA_WIDTH/8) +: (RAM_DATA_WIDTH/8)] = b_wr_strb_i_temp[i];
 end
 end else begin
 // Flatten array into bit-width expanded output vector
 for (i = 0; i < PE_SIZE; i = i + 1) begin
 ram_b_wr_en[i] = b_wr_en_i[i];
 ram_b_wr_addr[i*RAM_ADDR_WIDTH +: RAM_ADDR_WIDTH] = b_wr_addr_i[i];
 ram_b_wr_data[i*RAM_DATA_WIDTH +: RAM_DATA_WIDTH] = b_wr_data_i[i];
 ram_b_wr_strb[i*(RAM_DATA_WIDTH/8) +: (RAM_DATA_WIDTH/8)] = b_wr_strb_i[i];
 end
 end
 
 end
 
 // Output flattening - Matrix C RAM interface signals
 always @(*) begin
 ram_c_wr_en = c_wr_en_i;
 
 // Initialize output ports
 ram_c_wr_addr = {(RAM_C_ADDR_WIDTH*PE_SIZE){1'b0}} ;
 ram_c_wr_data = {(RAM_DATA_WIDTH*PE_SIZE){1'b0}} ;
 ram_c_wr_strb = {((RAM_DATA_WIDTH/8)*PE_SIZE){1'b0}};
 
 // Flatten array into bit-width expanded output vector
 for (i = 0; i < PE_SIZE; i = i + 1) begin
 ram_c_wr_addr[i*RAM_C_ADDR_WIDTH +: RAM_C_ADDR_WIDTH] = c_wr_addr_i[i];
 ram_c_wr_data[i*RAM_DATA_WIDTH +: RAM_DATA_WIDTH] = c_wr_data_i[i];
 ram_c_wr_strb[i*(RAM_DATA_WIDTH/8) +: (RAM_DATA_WIDTH/8)] = c_wr_strb_i[i];
 end
 end

endmodule