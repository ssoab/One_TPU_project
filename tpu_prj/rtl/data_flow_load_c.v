module data_flow_load_c #(
 parameter PE_SIZE = 8 , // PE count / array size
 parameter MATRIX_DIM_WIDTH = 8 , // Matrix dimension width
 parameter PRECISION_MODE_WIDTH = 4 , // Precision mode width
 parameter RAM_ADDR_WIDTH = 12, // RAM address width
 parameter RAM_DATA_WIDTH = 32, // RAMData width
 parameter FIFO_DATA_WIDTH = 32 // FIFO data width，typically equals RAM_DATA_WIDTH相same
) (
 // Clock and reset
 input wire clk ,
 input wire rst_n ,
 
 // CSR register configuration
 input wire [ MATRIX_DIM_WIDTH-1:0] matrix_m ,
 input wire [ MATRIX_DIM_WIDTH-1:0] matrix_n ,
 input wire [ PRECISION_MODE_WIDTH-1:0] precision_mode ,
 
 // Control signals
 input wire ram_c_read_ready , // Matrix CRAMReady signal
 input wire ram_d_write_ready ,
 output reg rctf_busy , // Busy status indication
 output reg rctf_done , // Transfer done indication

 input wire compute_done ,
 
 // Matrix CRAMRead interface
 output reg [ PE_SIZE-1:0] ram_c_rd_en ,
 output reg [RAM_ADDR_WIDTH*PE_SIZE-1:0] ram_c_rd_addr ,
 input wire [RAM_DATA_WIDTH*PE_SIZE-1:0] ram_c_rd_data ,
 
 // Matrix CFIFOWrite interface
 output reg [ PE_SIZE-1:0] fifo_c_wr_en ,
 output reg [FIFO_DATA_WIDTH*PE_SIZE-1:0] fifo_c_wr_data ,
 input wire [ PE_SIZE-1:0] fifo_c_full , // FIFO full signal
 input wire [ PE_SIZE-1:0] fifo_c_almost_full // FIFO almost full signal
);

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
 
 // Compute log2(PE_SIZE)
 localparam LOG2_PE_SIZE = $clog2(PE_SIZE);
 
 // State definitions
 localparam IDLE = 3'd0; // Idle state
 localparam PREPARE = 3'd1; // Prepare state
 localparam BUSY = 3'd2; // Busy state
 localparam WAIT_FIFO = 3'd3; // Wait forFIFOState
 localparam WAIT = 3'd4; // Wait state
 localparam DONE = 3'd5; // Done state

 // Module state
 reg [2:0] state;

 wire ram_data_ready;

 // Counter
 reg [5:0] sub_elem_cnt; // Sub-element counter
 reg [5:0] elem_n_cnt; // Column counter
 reg [5:0] block_m_cnt; // Block counter

 reg [5:0] prepare_cnt; // Prepare state counter
 
 // Counter limits
 reg [5:0] max_sub_elem; // Max sub-element index per RAM word
 reg [5:0] max_elem_n; // Max column index per iteration
 reg [5:0] max_block_m; // Max block index

 reg [15:0] fifo_wr_cnt; // FIFO write counter
 reg [15:0] max_fifo_wr_cnt; // FIFOWriteCounter limits

 reg [3:0] log2_n_div_epw;
 
 wire fifo_ready;
 reg pending_data;

 integer i;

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

 // Based on precision_modedecode析 to matrix C internal data type
 reg [1:0] data_width_c;
 
 always @(*) begin
 case (precision_mode)
 PM_INT4_ALL:
 data_width_c = DATA_WIDTH_HALF_BYTE;
 PM_INT8_ALL:
 data_width_c = DATA_WIDTH_ONE_BYTE;
 PM_FP16_ALL, PM_BF16_ALL:
 data_width_c = DATA_WIDTH_TWO_BYTE;
 PM_INT4_INT32, PM_INT8_INT32, PM_FP32_ALL, PM_FP16_MIX, PM_BF16_MIX:
 data_width_c = DATA_WIDTH_FOUR_BYTE; // at INT32modulemode under ，UseFP32Data type
 default:
 data_width_c = DATA_WIDTH_ONE_BYTE; // DefaultUseINT8
 endcase
 end

 assign ram_data_ready = ram_c_read_ready;
 assign fifo_ready = (!(|fifo_c_almost_full)); // FIFOcanuseSignal

 // Matrix dims and counter limits - sequential logic
 always @(*) begin
 max_block_m = (matrix_m >> LOG2_PE_SIZE) - 8'd1;
 // max_fifo_wr_cnt = {8'd0, matrix_n} * (matrix_m >> LOG2_PE_SIZE) - 16'd1;
 max_fifo_wr_cnt = 16'd31;
 
 // Set parameters based on data type
 case (data_width_c)
 DATA_WIDTH_HALF_BYTE: begin
 max_sub_elem = 5'd15; // 8 elements per RAM word, indices 0-7
 max_elem_n = (matrix_n >> 4) - 8'd1; // k/8-1
 log2_n_div_epw = get_log2(matrix_n) > 4 ? get_log2(matrix_n) - 4 : 0;
 end
 
 DATA_WIDTH_ONE_BYTE: begin
 max_sub_elem = 5'd7; // 4 elements per RAM word, indices 0-3
 max_elem_n = (matrix_n >> 3) - 8'd1; // k/8-1
 log2_n_div_epw = get_log2(matrix_n) > 3 ? get_log2(matrix_n) - 3 : 0;
 end
 
 DATA_WIDTH_TWO_BYTE: begin
 max_sub_elem = 5'd3; // 2 elements per RAM word, indices 0-1
 max_elem_n = (matrix_n >> 2) - 8'd1; // k/8-1
 log2_n_div_epw = get_log2(matrix_n) > 2 ? get_log2(matrix_n) - 2 : 0;
 end
 
 DATA_WIDTH_FOUR_BYTE: begin
 max_sub_elem = 5'd1; // 1 element per RAM word, index 0
 max_elem_n = (matrix_n >> 1) - 8'd1; // k/8-1
 log2_n_div_epw = get_log2(matrix_n) > 1 ? get_log2(matrix_n) - 1 : 0;
 end
 endcase
 end

 // State machine
 always @(posedge clk or negedge rst_n) begin
 if (!rst_n) begin
 state <= IDLE;
 rctf_busy <= 1'b0;
 rctf_done <= 1'b0;
 sub_elem_cnt <= 5'd0;
 elem_n_cnt <= 8'd0;
 block_m_cnt <= 8'd0;
 fifo_wr_cnt <= 16'd0;
 prepare_cnt <= 5'd0;
 end else begin
 case (state)
 IDLE: begin
 if (ram_data_ready && ram_d_write_ready && ~(|fifo_c_almost_full)) begin
 state <= PREPARE;
 rctf_busy <= 1'b1;
 rctf_done <= 1'b0;
 end else begin
 state <= IDLE;
 rctf_busy <= 1'b0;
 rctf_done <= 1'b0;
 end
 end

 PREPARE:begin
 sub_elem_cnt <= max_sub_elem - 5'd1;
 prepare_cnt <= prepare_cnt + 1'b1;
 if (prepare_cnt == 5'd2) begin
 prepare_cnt <= 5'd0;
 state <= BUSY;
 end else begin
 state <= PREPARE;
 end
 end
 
 BUSY: begin
 if (fifo_ready) begin
 // Loop counter logic
 if (sub_elem_cnt == max_sub_elem) begin
 sub_elem_cnt <= 5'd0;
 
 if (elem_n_cnt == max_elem_n) begin
 elem_n_cnt <= 8'd0;

 if (block_m_cnt == max_block_m) begin
 block_m_cnt <= 8'd0;

 end else begin
 block_m_cnt <= block_m_cnt + 8'd1;
 end
 end else begin
 elem_n_cnt <= elem_n_cnt + 8'd1;
 end
 end else begin
 sub_elem_cnt <= sub_elem_cnt + 5'd1;
 end
 end
 
 // FIFOWriteCount
 if (|fifo_c_wr_en) begin
 fifo_wr_cnt <= fifo_wr_cnt + 16'd1;
 if (fifo_wr_cnt == max_fifo_wr_cnt) begin
 fifo_wr_cnt <= 16'd0;
 end
 end

 if (fifo_wr_cnt == max_fifo_wr_cnt) begin
 state <= WAIT;
 end else if (!fifo_ready) begin
 state <= WAIT_FIFO;
 end else begin
 state <= BUSY;
 end
 end

 WAIT_FIFO: begin
 if (fifo_ready) begin
 state <= BUSY;
 end else begin
 state <= WAIT_FIFO;
 end
 end

 WAIT: begin
 if (compute_done) begin
 rctf_done <= 1'b1;
 state <= DONE;
 end else begin
 state <= WAIT;
 end
 end
 
 DONE: begin
 state <= IDLE;
 rctf_busy <= 1'b0;
 rctf_done <= 1'b0;
 sub_elem_cnt <= 5'd0;
 elem_n_cnt <= 8'd0;
 block_m_cnt <= 8'd0;
 fifo_wr_cnt <= 16'd0;
 end
 
 default: state <= IDLE;
 endcase
 end
 end

 // RAM read logic
 always @(posedge clk or negedge rst_n) begin
 if (!rst_n) begin
 ram_c_rd_en <= {PE_SIZE{1'b0}};
 ram_c_rd_addr <= {(RAM_ADDR_WIDTH*PE_SIZE){1'b0}};
 end else begin
 if (state == BUSY && fifo_ready) begin
 case (data_width_c)
 DATA_WIDTH_HALF_BYTE: begin
 if ((sub_elem_cnt == max_sub_elem - 1'b1) && (fifo_wr_cnt < max_fifo_wr_cnt - 16'd1)) begin
 // Matrix CRAMArray read
 ram_c_rd_en <= {PE_SIZE{1'b1}};
 for (i = 0; i < PE_SIZE; i = i + 1) begin
 ram_c_rd_addr[i*RAM_ADDR_WIDTH +: RAM_ADDR_WIDTH] <= 
 (block_m_cnt << log2_n_div_epw) + elem_n_cnt;
 end
 end else begin
 ram_c_rd_en <= {PE_SIZE{1'b0}};
 ram_c_rd_addr <= {(RAM_ADDR_WIDTH*PE_SIZE){1'b0}};
 end
 end

 DATA_WIDTH_ONE_BYTE: begin
 if ((sub_elem_cnt == max_sub_elem - 1'b1) && (fifo_wr_cnt < max_fifo_wr_cnt - 16'd1)) begin
 // Matrix CRAMArray read
 ram_c_rd_en <= {PE_SIZE{1'b1}};
 for (i = 0; i < PE_SIZE; i = i + 1) begin
 ram_c_rd_addr[i*RAM_ADDR_WIDTH +: RAM_ADDR_WIDTH] <= 
 (block_m_cnt << log2_n_div_epw) + elem_n_cnt;
 end
 end else begin
 ram_c_rd_en <= {PE_SIZE{1'b0}};
 ram_c_rd_addr <= {(RAM_ADDR_WIDTH*PE_SIZE){1'b0}};
 end
 end

 DATA_WIDTH_TWO_BYTE: begin
 if ((sub_elem_cnt == max_sub_elem - 1'b1) && (fifo_wr_cnt < max_fifo_wr_cnt - 16'd1)) begin
 // Matrix CRAMArray read
 ram_c_rd_en <= {PE_SIZE{1'b1}};
 for (i = 0; i < PE_SIZE; i = i + 1) begin
 ram_c_rd_addr[i*RAM_ADDR_WIDTH +: RAM_ADDR_WIDTH] <= 
 (block_m_cnt << log2_n_div_epw) + elem_n_cnt;
 end
 end else begin
 ram_c_rd_en <= {PE_SIZE{1'b0}};
 ram_c_rd_addr <= {(RAM_ADDR_WIDTH*PE_SIZE){1'b0}};
 end
 end

 DATA_WIDTH_FOUR_BYTE: begin
 if ((sub_elem_cnt == max_sub_elem - 1'b1) && (fifo_wr_cnt < max_fifo_wr_cnt - 16'd1)) begin
 // Matrix CRAMArray read
 ram_c_rd_en <= {PE_SIZE{1'b1}};
 for (i = 0; i < PE_SIZE; i = i + 1) begin
 ram_c_rd_addr[i*RAM_ADDR_WIDTH +: RAM_ADDR_WIDTH] <= 
 (block_m_cnt << log2_n_div_epw) + elem_n_cnt;
 end
 end else begin
 ram_c_rd_en <= {PE_SIZE{1'b0}};
 ram_c_rd_addr <= {(RAM_ADDR_WIDTH*PE_SIZE){1'b0}};
 end
 end
 endcase
 end else begin
 ram_c_rd_en <= {PE_SIZE{1'b0}};
 ram_c_rd_addr <= {(RAM_ADDR_WIDTH*PE_SIZE){1'b0}};
 end
 end
 end

 // FIFO fifo_Write enable signal generation
 always @(posedge clk or negedge rst_n) begin
 if (!rst_n) begin
 fifo_c_wr_en <= {PE_SIZE{1'b0}};
 pending_data <= 1'b0;
 end else begin
 if (state == BUSY && fifo_ready) begin
 if (|ram_c_rd_en) begin
 fifo_c_wr_en <= {PE_SIZE{1'b1}};
 end else if (pending_data) begin
 fifo_c_wr_en <= {PE_SIZE{1'b1}};
 pending_data <= 1'b0;
 end else if (fifo_wr_cnt == max_fifo_wr_cnt) begin
 fifo_c_wr_en <= {PE_SIZE{1'b0}};
 end
 end else if (state == WAIT_FIFO) begin
 fifo_c_wr_en <= {PE_SIZE{1'b0}};
 pending_data <= 1'b1;
 end else begin
 fifo_c_wr_en <= {PE_SIZE{1'b0}};
 end
 end
 end

 // FIFO write data
 always @(*) begin
 fifo_c_wr_data = {(FIFO_DATA_WIDTH*PE_SIZE){1'b0}};
 
 if (state == BUSY && |fifo_c_wr_en) begin
 case (data_width_c)
 DATA_WIDTH_HALF_BYTE: begin
 if (fifo_wr_cnt <= max_fifo_wr_cnt) begin
 // Matrix CFIFO write data
 for (i = 0; i < PE_SIZE; i = i + 1) begin
 fifo_c_wr_data[(i*FIFO_DATA_WIDTH) +: FIFO_DATA_WIDTH] = 
 {{(FIFO_DATA_WIDTH-4){1'b0}}, ram_c_rd_data[(i*RAM_DATA_WIDTH + sub_elem_cnt*4) +: 4]};
 end
 end else begin
 fifo_c_wr_data = {(FIFO_DATA_WIDTH*PE_SIZE){1'b0}};
 end
 end

 DATA_WIDTH_ONE_BYTE: begin
 if (fifo_wr_cnt <= max_fifo_wr_cnt) begin
 // Matrix CFIFO write data
 for (i = 0; i < PE_SIZE; i = i + 1) begin
 fifo_c_wr_data[(i*FIFO_DATA_WIDTH) +: FIFO_DATA_WIDTH] = 
 {{(FIFO_DATA_WIDTH-8){1'b0}}, ram_c_rd_data[(i*RAM_DATA_WIDTH + sub_elem_cnt*8) +: 8]};
 end
 end else begin
 fifo_c_wr_data = {(FIFO_DATA_WIDTH*PE_SIZE){1'b0}};
 end
 end

 DATA_WIDTH_TWO_BYTE: begin
 if (fifo_wr_cnt <= max_fifo_wr_cnt) begin
 // Matrix CFIFO write data
 for (i = 0; i < PE_SIZE; i = i + 1) begin
 fifo_c_wr_data[(i*FIFO_DATA_WIDTH) +: FIFO_DATA_WIDTH] = 
 {{(FIFO_DATA_WIDTH-16){1'b0}}, ram_c_rd_data[(i*RAM_DATA_WIDTH + sub_elem_cnt*16) +: 16]};
 end
 end else begin
 fifo_c_wr_data = {(FIFO_DATA_WIDTH*PE_SIZE){1'b0}};
 end
 end

 DATA_WIDTH_FOUR_BYTE: begin
 if (fifo_wr_cnt <= max_fifo_wr_cnt) begin
 // Matrix CFIFO write data
 for (i = 0; i < PE_SIZE; i = i + 1) begin
 fifo_c_wr_data[(i*FIFO_DATA_WIDTH) +: FIFO_DATA_WIDTH] = 
 {{(FIFO_DATA_WIDTH-32){1'b0}}, ram_c_rd_data[(i*RAM_DATA_WIDTH + sub_elem_cnt*32) +: 32]};
 end
 end else begin
 fifo_c_wr_data = {(FIFO_DATA_WIDTH*PE_SIZE){1'b0}};
 end
 end

 default: begin
 if (fifo_wr_cnt <= max_fifo_wr_cnt) begin
 // Matrix CFIFO write data
 for (i = 0; i < PE_SIZE; i = i + 1) begin
 fifo_c_wr_data[(i*FIFO_DATA_WIDTH) +: FIFO_DATA_WIDTH] = 
 {{(FIFO_DATA_WIDTH-8){1'b0}}, ram_c_rd_data[(i*RAM_DATA_WIDTH + sub_elem_cnt*8) +: 8]};
 end
 end else begin
 fifo_c_wr_data = {(FIFO_DATA_WIDTH*PE_SIZE){1'b0}};
 end
 end
 endcase
 end else begin
 fifo_c_wr_data = {(FIFO_DATA_WIDTH*PE_SIZE){1'b0}};
 end
 end

endmodule