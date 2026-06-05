module axi4_full_master#(
 parameter AXI_ID_WIDTH = 4 ,
 parameter AXI_ADDR_WIDTH = 32 ,
 parameter AXI_DATA_WIDTH = 32 ,
 parameter AXI_AWUSER_WIDTH = 1 ,
 parameter AXI_WUSER_WIDTH = 1 ,
 parameter AXI_BUSER_WIDTH = 1 ,
 parameter MAX_BURST_LEN = 255,
 parameter FIFO_DEPTH = 32
)(
 input wire m_axi_aclk ,
 input wire m_axi_aresetn ,

 // AXIWrite address channel
 output wire [ AXI_ID_WIDTH-1:0] m_axi_awid ,
 output wire [ AXI_ADDR_WIDTH-1:0] m_axi_awaddr ,
 output wire [ 7:0] m_axi_awlen ,
 output wire [ 2:0] m_axi_awsize ,
 output wire [ 1:0] m_axi_awburst ,
 output wire m_axi_awlock ,
 output wire [ 3:0] m_axi_awcache ,
 output wire [ 2:0] m_axi_awprot ,
 output wire [ 3:0] m_axi_awqos ,
 output wire [ 3:0] m_axi_awregion ,
 output wire [ AXI_AWUSER_WIDTH-1:0] m_axi_awuser ,
 output wire m_axi_awvalid ,
 input wire m_axi_awready ,

 // AXIWrite data channel
 output wire [ AXI_DATA_WIDTH-1:0] m_axi_wdata ,
 output wire [ (AXI_DATA_WIDTH/8)-1:0] m_axi_wstrb ,
 output wire m_axi_wlast ,
 output wire [ AXI_WUSER_WIDTH-1:0] m_axi_wuser ,
 output wire m_axi_wvalid ,
 input wire m_axi_wready ,

 // AXIWrite response channel
 input wire [ AXI_ID_WIDTH-1:0] m_axi_bid ,
 input wire [ 1:0] m_axi_bresp ,
 input wire [ AXI_BUSER_WIDTH-1:0] m_axi_buser ,
 input wire m_axi_bvalid ,
 output wire m_axi_bready ,

 // RAM interface
 output wire axi_rd_en ,
 output wire [ AXI_ADDR_WIDTH-1:0] axi_rd_addr ,
 input wire [ AXI_DATA_WIDTH-1:0] axi_rd_data ,
 input wire axi_rd_data_vld ,

 // Control signals
 input wire transfer_start ,
 input wire [ 15:0] transfer_count ,
 input wire [ AXI_ADDR_WIDTH-1:0] ram_base_addr ,
 input wire [ AXI_ADDR_WIDTH-1:0] axi_target_addr ,
 
 // Status signals
 output wire transfer_done ,
 output wire [ 1:0] transfer_status 
);

 // Internal register definitions
 reg [ AXI_ID_WIDTH-1:0] awid_r ;
 reg [ AXI_ADDR_WIDTH-1:0] awaddr_r ;
 reg [ 7:0] awlen_r ;
 reg [ 2:0] awsize_r ;
 reg [ 1:0] awburst_r ;
 reg awlock_r ;
 reg [ 3:0] awcache_r ;
 reg [ 2:0] awprot_r ;
 reg [ 3:0] awqos_r ;
 reg [ 3:0] awregion_r;
 reg [ AXI_AWUSER_WIDTH-1:0] awuser_r ;
 reg awvalid_r ;
 
 reg [(AXI_DATA_WIDTH/8)-1:0] wstrb_r ;
 reg wlast_r ;
 reg [ AXI_WUSER_WIDTH-1:0] wuser_r ;
 reg wvalid_r ;
 
 reg bready_r ;
 
 reg ram_rd_en_r ;
 reg [ AXI_ADDR_WIDTH-1:0] ram_rd_addr_r;
 
 reg transfer_done_r ;
 reg [ 1:0] transfer_status_r;

 // State machine state definitions
 localparam IDLE = 3'd0;
 localparam SETUP = 3'd1;
 localparam ADDR_PHASE = 3'd2;
 localparam DATA_PHASE = 3'd3;
 localparam RESP_PHASE = 3'd4;
 localparam COMPLETE = 3'd5;
 localparam ERROR = 3'd6;

 // Status register
 reg [2:0] curr_state;
 reg [2:0] next_state;

 // Counters and control registers
 reg [15:0] data_sent_count; // Sent data count
 reg [15:0] data_read_count; // Read data count
 reg [7:0] current_burst_len; // Current burst length
 reg [31:0] current_axi_addr; // Current AXI address
 reg [7:0] burst_data_count; // CurrentIn burstSent data count
 
 // FIFOParameter definitions
 localparam FIFO_ADDR_WIDTH = $clog2(FIFO_DEPTH);
 reg [AXI_DATA_WIDTH-1:0] fifo_data [0:FIFO_DEPTH-1]; // Data storage
 reg [FIFO_ADDR_WIDTH:0] fifo_wr_ptr; // Write pointer, extra bit to check FIFO full
 reg [FIFO_ADDR_WIDTH:0] fifo_rd_ptr; // Read pointer, extra bit to check FIFO empty
 wire [FIFO_ADDR_WIDTH:0] fifo_count; // Data count in FIFO
 wire fifo_empty; // FIFO empty flag
 wire fifo_full; // FIFO full flag
 wire fifo_almost_full; // FIFO almost full
 wire fifo_almost_empty; // FIFO almost empty
 
 // FIFOStatus signals
 assign fifo_count = fifo_wr_ptr - fifo_rd_ptr;
 assign fifo_empty = (fifo_count == 0);
 assign fifo_full = (fifo_count == FIFO_DEPTH);
 assign fifo_almost_full = (fifo_count >= (FIFO_DEPTH - 4));
 assign fifo_almost_empty = (fifo_count <= 4);
 
 wire [AXI_DATA_WIDTH-1:0] fifo_data_out;
 assign fifo_data_out = fifo_empty ? {AXI_DATA_WIDTH{1'b0}} : fifo_data[fifo_rd_ptr[FIFO_ADDR_WIDTH-1:0]];
 
 // Connect internal registers to output ports
 assign m_axi_awid = awid_r;
 assign m_axi_awaddr = awaddr_r;
 assign m_axi_awlen = awlen_r;
 assign m_axi_awsize = awsize_r;
 assign m_axi_awburst = awburst_r;
 assign m_axi_awlock = awlock_r;
 assign m_axi_awcache = awcache_r;
 assign m_axi_awprot = awprot_r;
 assign m_axi_awqos = awqos_r;
 assign m_axi_awregion = awregion_r;
 assign m_axi_awuser = awuser_r;
 assign m_axi_awvalid = awvalid_r;
 
 assign m_axi_wdata = fifo_data_out; // Read data directly from FIFO
 assign m_axi_wstrb = wstrb_r;
 assign m_axi_wlast = (awlen_r == 0) ? (m_axi_wready && wvalid_r) : wlast_r;
 assign m_axi_wuser = wuser_r;
 assign m_axi_wvalid = wvalid_r;
 
 assign m_axi_bready = bready_r;
 
 assign axi_rd_en = ram_rd_en_r;
 assign axi_rd_addr = ram_rd_addr_r;
 
 assign transfer_done = transfer_done_r;
 assign transfer_status = transfer_status_r;
 
 // State machine
 always @(posedge m_axi_aclk or negedge m_axi_aresetn) begin
 if (!m_axi_aresetn) begin
 curr_state <= IDLE;
 end else begin
 curr_state <= next_state;
 end
 end
 
 // State transition logic
 always @(*) begin
 next_state = curr_state;
 
 case (curr_state)
 IDLE: begin
 if (transfer_start)
 next_state = SETUP;
 end
 
 SETUP: begin
 next_state = ADDR_PHASE;
 end
 
 ADDR_PHASE: begin
 if (m_axi_awready && awvalid_r)
 next_state = DATA_PHASE;
 end
 
 DATA_PHASE: begin
 if (m_axi_wready && wvalid_r && wlast_r)
 next_state = RESP_PHASE;
 end
 
 RESP_PHASE: begin
 if (m_axi_bvalid && bready_r) begin
 if (m_axi_bresp != 2'b00) // Non-OKAY response
 next_state = ERROR;
 else if (data_sent_count < transfer_count)
 next_state = ADDR_PHASE; // Go directly to next address phase
 else
 next_state = COMPLETE;
 end
 end
 
 COMPLETE: begin
 next_state = IDLE;
 end
 
 ERROR: begin
 next_state = IDLE;
 end
 
 default: next_state = IDLE;
 endcase
 end
 
 // RAMReadControl FIFOWriteControl
 always @(posedge m_axi_aclk or negedge m_axi_aresetn) begin
 if (!m_axi_aresetn) begin
 ram_rd_en_r <= 1'b0;
 ram_rd_addr_r <= {AXI_ADDR_WIDTH{1'b0}};
 data_read_count <= 16'd0;
 fifo_wr_ptr <= 0;
 end else begin
 case (curr_state)
 IDLE: begin
 ram_rd_en_r <= 1'b0;
 ram_rd_addr_r <= {AXI_ADDR_WIDTH{1'b0}};
 data_read_count <= 16'd0;
 end
 
 SETUP: begin
 // Reset read count
 data_read_count <= 16'd0;
 // Start pre-read data
 ram_rd_en_r <= 1'b1;
 ram_rd_addr_r <= ram_base_addr;
 end
 
 ADDR_PHASE, DATA_PHASE: begin
 // ControlRAMRead
 if (fifo_almost_full || data_read_count == transfer_count - 1) begin
 ram_rd_en_r <= 1'b0;
 end else begin
 ram_rd_en_r <= 1'b1;
 ram_rd_addr_r <= ram_base_addr + data_read_count + 1'b1; // Update read address
 data_read_count <= data_read_count + 1'b1;
 end

 if (axi_rd_data_vld) begin
 fifo_data[fifo_wr_ptr[FIFO_ADDR_WIDTH-1:0]] <= axi_rd_data;
 fifo_wr_ptr <= fifo_wr_ptr + 1'b1;
 end
 end

 COMPLETE: begin
 data_read_count <= 16'd0;
 end
 
 default: begin
 ram_rd_en_r <= 1'b0;
 if (axi_rd_data_vld) begin
 fifo_data[fifo_wr_ptr[FIFO_ADDR_WIDTH-1:0]] <= axi_rd_data;
 fifo_wr_ptr <= fifo_wr_ptr + 1'b1;
 end
 end
 endcase
 end
 end
 
 // AXIWrite address channelControl
 always @(posedge m_axi_aclk or negedge m_axi_aresetn) begin
 if (!m_axi_aresetn) begin
 awid_r <= {AXI_ID_WIDTH{1'b0}};
 awaddr_r <= {AXI_ADDR_WIDTH{1'b0}};
 awlen_r <= 8'd0;
 awsize_r <= 3'b000;
 awburst_r <= 2'b00;
 awlock_r <= 1'b0;
 awcache_r <= 4'b0000;
 awprot_r <= 3'b000;
 awqos_r <= 4'd0;
 awregion_r <= 4'd0;
 awuser_r <= {AXI_AWUSER_WIDTH{1'b0}};
 awvalid_r <= 1'b0;
 current_burst_len <= 8'd0;
 current_axi_addr <= {AXI_ADDR_WIDTH{1'b0}};
 end else begin
 // Write address handshake complete after Clear valid flag
 if (m_axi_awready && awvalid_r) begin
 awvalid_r <= 1'b0;
 end
 
 case (curr_state)
 IDLE: begin
 awid_r <= {AXI_ID_WIDTH{1'b0}};
 awaddr_r <= {AXI_ADDR_WIDTH{1'b0}};
 awlen_r <= 8'd0;
 awsize_r <= 3'b000;
 awburst_r <= 2'b00;
 awlock_r <= 1'b0;
 awcache_r <= 4'b0000;
 awprot_r <= 3'b000;
 awqos_r <= 4'd0;
 awregion_r <= 4'd0;
 awuser_r <= {AXI_AWUSER_WIDTH{1'b0}};
 awvalid_r <= 1'b0;
 current_burst_len <= 8'd0;
 current_axi_addr <= {AXI_ADDR_WIDTH{1'b0}};
 end

 SETUP: begin
 if (transfer_count <= MAX_BURST_LEN + 1)
 current_burst_len <= transfer_count - 1'b1; // len=transfer count-1
 else
 current_burst_len <= MAX_BURST_LEN;
 
 current_axi_addr <= axi_target_addr;
 end

 ADDR_PHASE: begin
 if (!awvalid_r) begin
 awid_r <= {AXI_ID_WIDTH{1'b0}};
 awaddr_r <= current_axi_addr;
 awlen_r <= current_burst_len;
 awsize_r <= $clog2(AXI_DATA_WIDTH/8);
 awburst_r <= 2'b01; // INCR
 awlock_r <= 1'b0; // Normal access
 awcache_r <= 4'b0010; // Non-cacheable
 awprot_r <= 3'b000; // Data access, secure, unprivileged
 awvalid_r <= 1'b1;
 end
 end
 
 RESP_PHASE: begin
 // If response received, prepare next burst parameters
 if (m_axi_bvalid && bready_r && data_sent_count < transfer_count) begin
 // Compute next burst length
 if (transfer_count - data_sent_count <= MAX_BURST_LEN + 1)
 current_burst_len <= transfer_count - data_sent_count - 1'b1;
 else
 current_burst_len <= MAX_BURST_LEN;
 
 // Update AXI address in bytes
 current_axi_addr <= axi_target_addr + (data_sent_count << $clog2(AXI_DATA_WIDTH/8));
 end
 end
 
 default: begin
 // Other states do not change address channel signals
 end
 endcase
 end
 end
 
 // AXIWrite data channelControl
 always @(posedge m_axi_aclk or negedge m_axi_aresetn) begin
 if (!m_axi_aresetn) begin
 wvalid_r <= 1'b0;
 wlast_r <= 1'b0;
 wstrb_r <= {(AXI_DATA_WIDTH/8){1'b1}};
 wuser_r <= {AXI_WUSER_WIDTH{1'b0}};
 burst_data_count <= 8'd0;
 data_sent_count <= 16'd0;
 fifo_rd_ptr <= 0;
 end else begin
 case (curr_state)
 IDLE, SETUP: begin
 wvalid_r <= 1'b0;
 wlast_r <= 1'b0;
 burst_data_count <= 8'd0;
 data_sent_count <= 16'd0;
 end
 
 DATA_PHASE: begin
 wstrb_r <= {(AXI_DATA_WIDTH/8){1'b1}};
 
 if (!fifo_empty) begin
 wvalid_r <= 1'b1;
 if (burst_data_count == awlen_r) begin
 wlast_r <= 1'b1;
 end

 if (m_axi_wready && wvalid_r) begin
 fifo_rd_ptr <= fifo_rd_ptr + 1'b1;
 data_sent_count <= data_sent_count + 1'b1;
 
 if (wlast_r) begin
 wlast_r <= 1'b0;
 burst_data_count <= 8'd0;
 wvalid_r <= 1'b0;
 
 end else begin
 burst_data_count <= burst_data_count + 1'b1;
 
 // Pre-set next last signal
 if (burst_data_count + 1 == awlen_r) begin
 wlast_r <= 1'b1;
 end
 end
 end
 end else begin
 // When FIFO empty, clear valid flag
 wvalid_r <= 1'b0;
 end
 end

 COMPLETE: begin
 data_sent_count <= 16'd0;
 wvalid_r <= 1'b0;
 wlast_r <= 1'b0;
 end
 
 default: begin
 wvalid_r <= 1'b0;
 wlast_r <= 1'b0;
 end
 endcase
 end
 end
 
 // AXIWrite response channelControl
 always @(posedge m_axi_aclk or negedge m_axi_aresetn) begin
 if (!m_axi_aresetn) begin
 bready_r <= 1'b0;
 end else begin
 if (curr_state == RESP_PHASE) begin
 bready_r <= 1'b1;
 end else begin
 bready_r <= 1'b0;
 end
 end
 end
 
 // Transfer status and Done flagManage
 always @(posedge m_axi_aclk or negedge m_axi_aresetn) begin
 if (!m_axi_aresetn) begin
 transfer_done_r <= 1'b0;
 transfer_status_r <= 2'b00;
 end else begin
 case (curr_state)
 IDLE: begin
 transfer_done_r <= 1'b0;
 transfer_status_r <= 2'b00; // Idle
 end
 
 SETUP, ADDR_PHASE, DATA_PHASE, RESP_PHASE: begin
 transfer_done_r <= 1'b0;
 transfer_status_r <= 2'b01; // Transfer in progress
 end
 
 COMPLETE: begin
 transfer_done_r <= 1'b1;
 transfer_status_r <= 2'b10; // Success
 end
 
 ERROR: begin
 transfer_done_r <= 1'b1;
 transfer_status_r <= 2'b11; // Error
 end
 endcase
 end
 end

endmodule