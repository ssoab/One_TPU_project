module sync_fifo #(
 parameter DATA_WIDTH = 8 , // Data width
 parameter FIFO_DEPTH = 32 , // FIFO depth
 parameter ALMOST_FULL_TH = 3 , // Almost full threshold
 parameter ALMOST_EMPTY_TH = 3 // Almost empty threshold
) (
 input wire clk ,
 input wire rst_n ,
 input wire wr_en ,
 input wire rd_en ,
 input wire [DATA_WIDTH-1:0] data_in ,
 output wire full ,
 output wire empty ,
 output wire almost_full ,
 output wire almost_empty ,
 output wire [DATA_WIDTH-1:0] data_out 
);

 // ComputeAddresswidth度
 localparam ADDR_WIDTH = $clog2(FIFO_DEPTH);
 
 // Definitionindicate针 and Counter
 reg [ADDR_WIDTH-1:0] wr_ptr; // Write pointer
 reg [ADDR_WIDTH-1:0] rd_ptr; // Read pointer
 reg [ADDR_WIDTH:0] cnt; // DataCount，比Addresswidth度Extra bit，Forregiondivideempty and full
 
 // Status signalsGenerate
 assign full = (cnt == FIFO_DEPTH);
 assign empty = (cnt == 0);
 assign almost_full = (cnt >= (FIFO_DEPTH - ALMOST_FULL_TH));
 assign almost_empty = (cnt <= ALMOST_EMPTY_TH);
 
 // WriteLogic
 wire wr_ram_en = wr_en & ~full; // whenFIFO不full时onlyWriteRAM
 
 // Write pointerchangenew
 always @(posedge clk or negedge rst_n) begin
 if (!rst_n) begin
 wr_ptr <= {ADDR_WIDTH{1'b0}};
 end else if (wr_ram_en) begin
 if (wr_ptr == FIFO_DEPTH-1)
 wr_ptr <= {ADDR_WIDTH{1'b0}};
 else
 wr_ptr <= wr_ptr + 1'b1;
 end
 end
 
 // ReadLogic
 wire rd_ram_en = rd_en & ~empty; // whenFIFO不empty时only from RAMRead
 
 // Read pointerchangenew
 always @(posedge clk or negedge rst_n) begin
 if (!rst_n) begin
 rd_ptr <= {ADDR_WIDTH{1'b0}};
 end else if (rd_ram_en) begin
 if (rd_ptr == FIFO_DEPTH-1)
 rd_ptr <= {ADDR_WIDTH{1'b0}};
 else
 rd_ptr <= rd_ptr + 1'b1;
 end
 end
 
 // DataCounterchangenew
 always @(posedge clk or negedge rst_n) begin
 if (!rst_n) begin
 cnt <= {(ADDR_WIDTH+1){1'b0}};
 end else begin
 case ({wr_ram_en, rd_ram_en})
 2'b10: // onlywrite不read
 cnt <= cnt + 1'b1;
 2'b01: // onlyread不write
 cnt <= cnt - 1'b1;
 2'b11: // same时readwrite
 cnt <= cnt;
 default: // 不read不write
 cnt <= cnt;
 endcase
 end
 end
 
 // ConnectedDataOutput
 wire [DATA_WIDTH-1:0] ram_rd_data;
 
 assign data_out = ram_rd_data;
 
 // instance化sdp_ramModule
 sdp_ram #(
 .RAM_DATA_WIDTH (DATA_WIDTH),
 .RAM_ADDR_WIDTH (ADDR_WIDTH)
 ) fifo_ram (
 .clk (clk),
 .wr_en (wr_ram_en),
 .wr_addr (wr_ptr),
 .wr_data (data_in),
 .wr_strb ({(DATA_WIDTH/8){1'b1}}),
 .rd_en (rd_ram_en),
 .rd_addr (rd_ptr),
 .rd_data (ram_rd_data)
 );
 
endmodule