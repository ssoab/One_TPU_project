module csr_bank #(
 parameter CSR_DATA_WIDTH = 32 ,
 parameter CSR_ADDR_WIDTH = 8 ,
 parameter MATRIX_DIM_WIDTH = 8 , // Matrix dimension width
 parameter PRECISION_MODE_WIDTH = 4 // Precision mode width
)(
 // Clock and reset
 input wire clk ,
 input wire rst_n ,
 
 // CSR access interface
 input wire csr_wr_en ,
 input wire [ CSR_ADDR_WIDTH-1:0] csr_wr_addr ,
 input wire [ CSR_DATA_WIDTH-1:0] csr_wr_data ,
 input wire [ CSR_DATA_WIDTH/8-1:0] csr_wr_strb ,
 input wire csr_rd_en ,
 input wire [ CSR_ADDR_WIDTH-1:0] csr_rd_addr ,
 output reg [ CSR_DATA_WIDTH-1:0] csr_rd_data ,

 // AXIDatatransfertransportControl
 output wire axi_wr_ready , // AXI write ready signal

 input wire ram_c_write_ready , // RAM CWrite ready signal
 input wire ram_c_wr_done , // RAM CwriteDone signal

 input wire ram_b_read_ready , // RAM BreadReadySignal
 input wire ram_d_write_ready , // RAM DWrite ready signal
 input wire compute_done , // ComputeDone signal

 input wire ram_d_read_ready ,
 input wire transfer_done ,
 
 // Configuration output
 output wire [ MATRIX_DIM_WIDTH-1:0] matrix_m1 ,
 output wire [ MATRIX_DIM_WIDTH-1:0] matrix_n1 ,
 output wire [ MATRIX_DIM_WIDTH-1:0] matrix_k1 ,
 output wire [PRECISION_MODE_WIDTH-1:0] precision_mode1 ,
 output wire sparse_en1 ,

 output wire [ MATRIX_DIM_WIDTH-1:0] matrix_m2 ,
 output wire [ MATRIX_DIM_WIDTH-1:0] matrix_n2 ,
 output wire [ MATRIX_DIM_WIDTH-1:0] matrix_k2 ,
 output wire [PRECISION_MODE_WIDTH-1:0] precision_mode2 ,
 output wire sparse_en2 ,

 output wire [ MATRIX_DIM_WIDTH-1:0] matrix_m3 ,
 output wire [ MATRIX_DIM_WIDTH-1:0] matrix_n3 ,
 output wire [ MATRIX_DIM_WIDTH-1:0] matrix_k3 ,
 output wire [PRECISION_MODE_WIDTH-1:0] precision_mode3 
);
 
 // CSR address definitions
 localparam CSR_ADDR_CTRL = 8'h00; // Control register
 localparam CSR_ADDR_STATUS = 8'h04; // Status register
 localparam CSR_ADDR_CONFIG = 8'h08; // Configuration register (Combined matrix dimensions and precision mode)

 // Control register bit definitions
 localparam TPU_ENABLE_BIT = 0; // TPU enable bit
 localparam TPU_SPARSE_ENABLE_BIT = 1; // TPU sparse enable bit

 // Status register bit definitions
 localparam TPU_READY_BIT = 0; // TPU ready flag
 localparam TPU_LOAD_BUSY_BIT = 1; // TPU load busy flag
 localparam TPU_COMPUTE_BUSY_BIT = 2; // TPU compute busy flag
 localparam TPU_STORE_BUSY_BIT = 3; // TPU store busy flag
 localparam TPU_DONE_BIT = 4; // TPU compute done flag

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

 // Configuration registerbitDefinition
 localparam CONFIG_K_POS = 0; // K dimension度bitset
 localparam CONFIG_N_POS = MATRIX_DIM_WIDTH; // N dimension度bitset
 localparam CONFIG_M_POS = MATRIX_DIM_WIDTH * 2; // M dimension度bitset
 localparam CONFIG_PRECISION_POS = 24; // Precision modebitset

 // State machine definitions
 localparam IDLE = 3'd0;
 localparam BUSY = 3'd1;
 localparam DONE = 3'd2;


 reg [2:0] load_state; // Data load state machine
 reg [2:0] compute_state; // Data transfer state machine
 reg [2:0] store_state; // Data store state machine

 // CSR register definitions
 reg [CSR_DATA_WIDTH-1:0] ctrl_reg; // Control register
 reg [CSR_DATA_WIDTH-1:0] status_reg; // Status register
 reg [CSR_DATA_WIDTH-1:0] config_reg; // Configuration register

 // Configuration register
 reg [MATRIX_DIM_WIDTH-1:0] matrix_m1_r;
 reg [MATRIX_DIM_WIDTH-1:0] matrix_n1_r;
 reg [MATRIX_DIM_WIDTH-1:0] matrix_k1_r;
 reg [PRECISION_MODE_WIDTH-1:0] precision_mode1_r;
 reg sparse_en1_r;

 reg [MATRIX_DIM_WIDTH-1:0] matrix_m2_r;
 reg [MATRIX_DIM_WIDTH-1:0] matrix_n2_r;
 reg [MATRIX_DIM_WIDTH-1:0] matrix_k2_r;
 reg [PRECISION_MODE_WIDTH-1:0] precision_mode2_r;
 reg sparse_en2_r;

 reg [MATRIX_DIM_WIDTH-1:0] matrix_m3_r;
 reg [MATRIX_DIM_WIDTH-1:0] matrix_n3_r;
 reg [MATRIX_DIM_WIDTH-1:0] matrix_k3_r;
 reg [PRECISION_MODE_WIDTH-1:0] precision_mode3_r;

 // Configuration lock flag
 reg config_locked;

 // Load state machine
 always @(posedge clk or negedge rst_n) begin
 if (!rst_n) begin
 config_locked <= 1'b0;
 matrix_m1_r <= {MATRIX_DIM_WIDTH{1'b0}};
 matrix_n1_r <= {MATRIX_DIM_WIDTH{1'b0}};
 matrix_k1_r <= {MATRIX_DIM_WIDTH{1'b0}};
 precision_mode1_r <= {PRECISION_MODE_WIDTH{1'b0}};
 sparse_en1_r <= 1'b0;
 load_state <= IDLE;
 end else begin
 case (load_state)
 IDLE: begin
 if (ctrl_reg[TPU_ENABLE_BIT] && !config_locked) begin
 config_locked <= 1'b1;
 matrix_m1_r <= config_reg[CONFIG_M_POS +: MATRIX_DIM_WIDTH];
 matrix_n1_r <= config_reg[CONFIG_N_POS +: MATRIX_DIM_WIDTH];
 matrix_k1_r <= config_reg[CONFIG_K_POS +: MATRIX_DIM_WIDTH];
 precision_mode1_r <= config_reg[CONFIG_PRECISION_POS +: PRECISION_MODE_WIDTH];
 sparse_en1_r <= ctrl_reg[TPU_SPARSE_ENABLE_BIT];
 load_state <= BUSY;
 end
 end

 BUSY: begin
 if (ram_c_wr_done) begin
 config_locked <= 1'b0;
 load_state <= IDLE;
 end
 end

 default: begin
 load_state <= IDLE;
 end
 endcase
 end
 end

 // Compute state machine
 always @(posedge clk or negedge rst_n) begin
 if (!rst_n) begin
 matrix_m2_r <= {MATRIX_DIM_WIDTH{1'b0}};
 matrix_n2_r <= {MATRIX_DIM_WIDTH{1'b0}};
 matrix_k2_r <= {MATRIX_DIM_WIDTH{1'b0}};
 precision_mode2_r <= {PRECISION_MODE_WIDTH{1'b0}};
 sparse_en2_r <= 1'b0;
 compute_state <= IDLE;
 end else begin
 case (compute_state)
 IDLE: begin
 if (ram_b_read_ready && ram_d_write_ready) begin
 matrix_m2_r <= matrix_m1_r;
 matrix_n2_r <= matrix_n1_r;
 matrix_k2_r <= matrix_k1_r;
 precision_mode2_r <= precision_mode1_r;
 sparse_en2_r <= sparse_en1_r;
 compute_state <= BUSY;
 end
 end

 BUSY: begin
 if (compute_done) begin
 compute_state <= IDLE;
 end
 end

 default: begin
 compute_state <= IDLE;
 end
 endcase
 end
 end

 // Store state machine
 always @(posedge clk or negedge rst_n) begin
 if (!rst_n) begin
 matrix_m3_r <= {MATRIX_DIM_WIDTH{1'b0}};
 matrix_n3_r <= {MATRIX_DIM_WIDTH{1'b0}};
 matrix_k3_r <= {MATRIX_DIM_WIDTH{1'b0}};
 precision_mode3_r <= {PRECISION_MODE_WIDTH{1'b0}};
 store_state <= IDLE;
 end else begin
 case (store_state)
 IDLE: begin
 if (ram_d_read_ready) begin
 matrix_m3_r <= matrix_m2_r;
 matrix_n3_r <= matrix_n2_r;
 matrix_k3_r <= matrix_k2_r;
 precision_mode3_r <= precision_mode2_r;
 store_state <= BUSY;
 end
 end

 BUSY: begin
 if (transfer_done) begin
 store_state <= IDLE;
 end
 end

 default: begin
 store_state <= IDLE;
 end
 endcase
 end
 end

 // CSR write
 always @(posedge clk or negedge rst_n) begin
 if (!rst_n) begin
 ctrl_reg <= 32'h00000000;
 // Default configuration: Precision mode=INT8_ALL(1), M=16, N=16, K=16
 config_reg <= {PM_INT8_ALL, 8'h0, 8'h10, 8'h10, 8'h10};
 end else begin
 // handle CSR write - 随时canwrite
 if (csr_wr_en) begin
 case (csr_wr_addr)
 CSR_ADDR_CTRL: begin
 if (csr_wr_strb[0]) ctrl_reg[7:0] <= csr_wr_data[7:0];
 if (csr_wr_strb[1]) ctrl_reg[15:8] <= csr_wr_data[15:8];
 if (csr_wr_strb[2]) ctrl_reg[23:16] <= csr_wr_data[23:16];
 if (csr_wr_strb[3]) ctrl_reg[31:24] <= csr_wr_data[31:24];
 end
 
 CSR_ADDR_CONFIG: begin
 if (csr_wr_strb[0]) config_reg[7:0] <= csr_wr_data[7:0];
 if (csr_wr_strb[1]) config_reg[15:8] <= csr_wr_data[15:8];
 if (csr_wr_strb[2]) config_reg[23:16] <= csr_wr_data[23:16];
 if (csr_wr_strb[3]) config_reg[31:24] <= csr_wr_data[31:24];
 end
 
 default: begin
 // No operation
 end
 endcase
 end
 
 // Auto-clear enable bit
 if (load_state == IDLE && ctrl_reg[TPU_ENABLE_BIT] && !config_locked) begin
 ctrl_reg[TPU_ENABLE_BIT] <= 1'b0;
 end
 end
 end
 
 // Status registerchangenew
 always @(posedge clk or negedge rst_n) begin
 if (!rst_n) begin
 status_reg <= 32'h00000001; // Default idle state
 end else begin

 // Update ready flag
 if (ram_c_write_ready && ram_d_write_ready && !config_locked) begin
 status_reg[TPU_READY_BIT] <= 1'b1;
 end else begin
 status_reg[TPU_READY_BIT] <= 1'b0;
 end

 // Update busy flags
 status_reg[TPU_LOAD_BUSY_BIT] <= (load_state == BUSY);
 status_reg[TPU_STORE_BUSY_BIT] <= (store_state == BUSY);
 status_reg[TPU_COMPUTE_BUSY_BIT] <= (compute_state == BUSY);

 // changenewComputeDone flag
 if (compute_done) begin
 status_reg[TPU_DONE_BIT] <= 1'b1;
 end else if (csr_rd_en && csr_rd_addr == CSR_ADDR_STATUS) begin
 status_reg[TPU_DONE_BIT] <= 1'b0; // Clear after read
 end
 end
 end
 
 // CSR read
 always @(posedge clk or negedge rst_n) begin
 if (!rst_n) begin
 csr_rd_data <= 32'h0;
 end else begin
 
 if (csr_rd_en) begin
 
 case (csr_rd_addr)
 
 CSR_ADDR_CTRL: begin
 csr_rd_data <= ctrl_reg;
 end

 CSR_ADDR_STATUS: begin
 csr_rd_data <= status_reg;
 end

 CSR_ADDR_CONFIG: begin
 csr_rd_data <= config_reg;
 end

 default: begin
 csr_rd_data <= 32'h0;
 end
 endcase
 end
 end
 end


 assign axi_wr_ready = (load_state == BUSY) && ram_c_write_ready && ram_d_write_ready;

 assign matrix_m1 = matrix_m1_r;
 assign matrix_n1 = matrix_n1_r;
 assign matrix_k1 = matrix_k1_r;
 assign precision_mode1 = precision_mode1_r;
 assign sparse_en1 = sparse_en1_r;

 assign matrix_m2 = matrix_m2_r;
 assign matrix_n2 = matrix_n2_r;
 assign matrix_k2 = matrix_k2_r;
 assign precision_mode2 = precision_mode2_r;
 assign sparse_en2 = sparse_en2_r;

 assign matrix_m3 = matrix_m3_r;
 assign matrix_n3 = matrix_n3_r;
 assign matrix_k3 = matrix_k3_r;
 assign precision_mode3 = precision_mode3_r;

endmodule