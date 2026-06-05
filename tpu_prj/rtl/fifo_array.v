module fifo_array #(
 parameter PE_SIZE = 8, // FIFO count / array size
 parameter DATA_WIDTH = 32, // each FIFO data width
 parameter FIFO_DEPTH = 32, // Depth per FIFO
 parameter ALMOST_FULL_TH = 3, // Almost full threshold
 parameter ALMOST_EMPTY_TH = 3 // Almost empty threshold
) (
 // Clock and reset
 input wire clk ,
 input wire rst_n ,

 // Write interface
 input wire [ PE_SIZE-1:0] wr_en ,
 input wire [DATA_WIDTH*PE_SIZE-1:0] data_in ,

 // Read interface
 input wire [ PE_SIZE-1:0] rd_en ,
 output wire [DATA_WIDTH*PE_SIZE-1:0] data_out ,

 // Status signals
 output wire [ PE_SIZE-1:0] full ,
 output wire [ PE_SIZE-1:0] empty ,
 output wire [ PE_SIZE-1:0] almost_full ,
 output wire [ PE_SIZE-1:0] almost_empty
);

 // GeneratePE_SIZE sync_fifoInstance
 genvar i;
 generate
 for (i = 0; i < PE_SIZE; i = i + 1) begin : fifo_instances
 sync_fifo #(
 .DATA_WIDTH (DATA_WIDTH),
 .FIFO_DEPTH (FIFO_DEPTH),
 .ALMOST_FULL_TH (ALMOST_FULL_TH),
 .ALMOST_EMPTY_TH(ALMOST_EMPTY_TH)
 ) u_fifo (
 .clk (clk),
 .rst_n (rst_n),
 .wr_en (wr_en[i]),
 .rd_en (rd_en[i]),
 .data_in (data_in[i*DATA_WIDTH+:DATA_WIDTH]),
 .full (full[i]),
 .empty (empty[i]),
 .almost_full (almost_full[i]),
 .almost_empty (almost_empty[i]),
 .data_out (data_out[i*DATA_WIDTH+:DATA_WIDTH])
 );
 end
 endgenerate

endmodule
