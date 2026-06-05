module accumulator_control#(
 parameter PE_SIZE = 8,
 parameter PREC_WIDTH = 4
)(
 input clk,
 input rst_n,
 input [PREC_WIDTH-1:0] precision_mode,
 input data_valid,//Data valid, same-cycle data feeds into accumulator
 input empty_fifo1,
 input empty_fifo2,
 output reg [1:0] mode,//mode[1]Controlint4，priorityfirstlevelmostHigh，mode[0]tableshowfifo1 and fifo2Select
 output reg wr_en_to_demux,
 output reg wr_en_to_fifo,
 output rd_en
);
//Functionality
//1. Pass timing generates write enable to store accumulation result in FIFO
//2. Generate mode signal at proper time to select FIFO
//3. Pass empty feedback from two FIFOs, assert read enable, and after timing store read data into final FIFO
localparam IDLE = 3'd0;
localparam WAIT = 3'd1;
localparam DELAY = 3'd2;
localparam STORE = 3'd3;
localparam FINISH = 3'd4;

localparam DELAY_FP = 5;//Pipeline stages
localparam DELAY_INT = 2;

localparam INT4 = 4'd0;
localparam INT8 = 4'd1;
localparam INT4_32 = 4'd2;
localparam INT8_32 = 4'd3;
localparam FP16 = 4'd4;
localparam BF16 = 4'd5;
localparam FP32 = 4'd6;
localparam FP16_MIX = 4'd7;
localparam BF16_MIX = 4'd8;

reg [2:0] curr_state;
reg [2:0] next_state;
wire start ;
wire match_fp ;
wire match_int ;//Computation delay node for FP and INT
reg first_to_store;//First time entering store state

wire int_wire;

reg [6:0] cnt ;
reg [2:0] cnt_sel ;//Count stored data for select switching
reg [6:0] cnt_tree_output;
reg [6:0] cnt_valid_input;
reg [PREC_WIDTH-1:0] precision_mode_reg;
wire [8:0] mode_onehot = 1 << precision_mode_reg;
wire fp32 = mode_onehot[FP32];
wire int4 = mode_onehot[INT4]|| mode_onehot[INT4_32];
assign int_wire = |{mode_onehot[INT4],mode_onehot[INT8],mode_onehot[INT4_32],mode_onehot[INT8_32]};
assign match_fp = (cnt == ((DELAY_FP<<2)-DELAY_FP-1));//For sequential MUX use this, for combinational subtract 1
assign match_int = (cnt == ((DELAY_INT<<2)-DELAY_INT-1));
assign start = ((match_fp && !int_wire)||(match_int && int_wire))? 1 : 0;

always @(posedge clk) begin
 precision_mode_reg <= precision_mode;
end

/*-----------------------------Functionality1,2-----------------------------------*/
always @(posedge clk or negedge rst_n) begin
 if (!rst_n) begin
 curr_state <= 0;
 end else begin
 curr_state <= next_state;
 end
end

always @* begin
 case (curr_state)
 IDLE: begin
 if (data_valid!=0) begin
 next_state = DELAY;
 end else begin
 next_state = IDLE;
 end
 end
 WAIT:begin//Wait for next group of valid data input
 if (data_valid)begin
 next_state = DELAY;
 end else begin
 next_state = WAIT;
 end
 end
 DELAY: begin//Wait for computation delay after data input
 if (start)begin
 next_state = STORE;
 end else begin
 next_state = DELAY;
 end
 end
 STORE: begin//Store computation result, assert write enable
 if ((cnt_tree_output==64 && !int4)||(cnt_tree_output==32 && int4))begin//End after writing fixed 64 data
 next_state = FINISH;
 end else if (cnt_tree_output == cnt_valid_input)begin
 next_state = WAIT;
 end else begin
 next_state = STORE;
 end
 end
 FINISH: next_state = IDLE;
 endcase
end

always @(posedge clk) begin
 if (mode_onehot[INT4]||mode_onehot[INT4_32]) begin
 mode[1] <= 1;
 end else begin
 mode[1] <= 0;
 end
 case (next_state)
 IDLE: begin//Clear data
 cnt <= 0;
 first_to_store <= 1;
 cnt_sel <= 0;
 cnt_tree_output <= 0;
 mode <= 0;
 cnt_valid_input <= 0;
 wr_en_to_demux <= 0; 
 end
 WAIT:begin
 cnt <= 0;
 wr_en_to_demux <= 0;
 first_to_store <= 1;
 end
 DELAY:begin
 cnt <= cnt + 1;

 if (data_valid) begin//Count number of valid input data
 cnt_valid_input <= cnt_valid_input + 1;
 end
 end
 STORE: begin
 wr_en_to_demux <= 1;
 cnt_tree_output <= cnt_tree_output + 1;
 
 if (first_to_store) begin
 cnt_sel <= 0;
 
 first_to_store <= 0;
 end else begin
 cnt_sel <= cnt_sel + 1;
 
 end

 if (data_valid) begin
 cnt_valid_input <= cnt_valid_input + 1;
 end

 if (cnt_sel==7)begin
 mode[0] <= ~mode[0];
 end else begin
 mode[0] <= mode[0];
 end
 end
 FINISH: begin
 cnt_valid_input <= 0;
 wr_en_to_demux <= 0; 
 end 
 endcase
end

/*-----------------------------Functionality3-----------------------------------*/
reg [2:0] cnt_delay;
reg [6:0] cnt_rd_num;//Read data count
reg [6:0] cnt_wr_num;//Written data count
reg write_state;//Write state

assign rd_en = (!empty_fifo1 && !empty_fifo2);//Start reading when not empty

always @(posedge clk or negedge rst_n) begin
 if (!rst_n )begin// When written count equals read count, clear for next continuous read/write
 cnt_rd_num <= 0;
 end else if (rd_en) begin
 cnt_rd_num <= cnt_rd_num + 1;
 end else if (cnt_rd_num==cnt_wr_num)begin
 cnt_rd_num <= 0;
 end
end

always @(posedge clk) begin//Count delay of final-stage adder
 if (write_state)begin
 cnt_delay <= 0;
 end else if (rd_en) begin//Start timing after reading data
 cnt_delay <= cnt_delay + 1;
 end else begin
 cnt_delay <= 0;
 end
end

always @(posedge clk or negedge rst_n) begin//Keep write enable high in write state until 8 data written
 if (!rst_n || cnt_wr_num==cnt_rd_num-1) begin
 wr_en_to_fifo <= 0;
 end else if (write_state)begin
 wr_en_to_fifo <= 1;
 end else begin
 wr_en_to_fifo <= wr_en_to_fifo;
 end
end

always @(posedge clk ) begin//Write data count, clear when write_state goes low
 if (wr_en_to_fifo) begin
 cnt_wr_num <= cnt_wr_num + 1;
 end else begin
 cnt_wr_num <= 0;
 end
end

always @(posedge clk or negedge rst_n) begin//Enter write state one cycle early when computation delay arrives
 if (!rst_n) begin
 write_state <= 0;
 end else if ((cnt_delay==DELAY_INT-1&int_wire) | (cnt_delay==DELAY_FP-1&!int_wire)) begin
 write_state <= 1;
 end else if (cnt_wr_num==cnt_rd_num-1)begin
 write_state <= 0;
 end
end

endmodule