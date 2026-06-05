module delay_array #(
 parameter PE_SIZE = 8 ,
 parameter DATA_WIDTH = 32 
) (
 // Clock and reset
 input wire clk ,
 input wire rst_n ,

 input wire [ PE_SIZE-1:0] wr_en ,
 input wire [DATA_WIDTH*PE_SIZE-1:0] data_in ,

 output wire [DATA_WIDTH*PE_SIZE-1:0] data_out 
);

 wire delay_en = |wr_en ;// delay链Enable signal

 genvar i;
 generate
 for (i = 0; i < PE_SIZE; i = i + 1) begin : u_delay
 data_delay #(
 .DATA_WIDTH (DATA_WIDTH),
 .DELAY_STAGES(i)
 ) u_data_delay (
 .clk (clk),
 .rst_n (rst_n),
 .en (delay_en), // ConnectedEnable signal
 .data_in (data_in[i*DATA_WIDTH +: DATA_WIDTH]),
 .data_out(data_out[i*DATA_WIDTH +: DATA_WIDTH])
 );
 end
 endgenerate

endmodule
