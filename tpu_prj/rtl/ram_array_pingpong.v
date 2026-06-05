module ram_array_pingpong #(
 parameter PE_SIZE = 8 , // PE count / array size
 parameter RAM_ADDR_WIDTH = 12, // RAM address width
 parameter RAM_DATA_WIDTH = 32 // RAMData width
) (
 // Global signals
 input wire clk ,
 input wire rst_n ,
 
 // Buffer control signals
 input wire write_complete, // Write done, pulse to trigger buffer switch
 input wire read_complete , // Read done signal, marks current read buffer as read complete
 output wire buffer_select , // Current read buffer (0 or 1)
 output wire read_ready , // Current read buffer has valid data to read
 output wire write_ready , // Current write buffer can receive data
 
 // Write interface (write to inactive buffer)
 input wire [ PE_SIZE-1:0] ram_wr_en ,
 input wire [ RAM_ADDR_WIDTH*PE_SIZE-1:0] ram_wr_addr ,
 input wire [ RAM_DATA_WIDTH*PE_SIZE-1:0] ram_wr_data ,
 input wire [(RAM_DATA_WIDTH/8)*PE_SIZE-1:0] ram_wr_strb ,
 
 // Read interface (read from active buffer)
 input wire [ PE_SIZE-1:0] ram_rd_en ,
 input wire [ RAM_ADDR_WIDTH*PE_SIZE-1:0] ram_rd_addr ,
 output wire [ RAM_DATA_WIDTH*PE_SIZE-1:0] ram_rd_data 
);

 // Buffer select register - indicates active buffer for reading(For read)
 reg buffer_sel_reg;
 assign buffer_select = buffer_sel_reg;
 
 // Buffer status: 0=empty, 1=full
 reg [1:0] buffer_status; // [0]=buffer0State, [1]=buffer1State
 
 // Status signals
 assign read_ready = buffer_status[buffer_sel_reg]; // Readable when current read buffer is full
 assign write_ready = !buffer_status[~buffer_sel_reg]; // Writable when current write buffer is empty
 
 // Buffer switch and status management
 always @(posedge clk or negedge rst_n) begin
 if (!rst_n) begin
 buffer_sel_reg <= 1'b0;
 buffer_status <= 2'b00;
 end else begin
 // Use case for combinational logic with clear priority
 case ({write_complete, read_complete})
 2'b11: begin // Both read and write completed simultaneously
 // Update both buffer statuses
 buffer_status[~buffer_sel_reg] <= 1'b1; // Mark newly written buffer as full
 buffer_status[buffer_sel_reg] <= 1'b0; // Mark read buffer as empty
 
 // Switch to newly written buffer anyway
 buffer_sel_reg <= ~buffer_sel_reg;
 end
 
 2'b10: begin // Only write completed
 buffer_status[~buffer_sel_reg] <= 1'b1;
 if (buffer_status[buffer_sel_reg] == 1'b0)
 buffer_sel_reg <= ~buffer_sel_reg;
 end
 
 2'b01: begin // Only read completed
 buffer_status[buffer_sel_reg] <= 1'b0;
 if (buffer_status[~buffer_sel_reg] == 1'b1)
 buffer_sel_reg <= ~buffer_sel_reg;
 end
 
 default: begin end // No operation
 endcase
 end
 end
 
 // Both buffer ready control signals
 wire [PE_SIZE-1:0] ram0_wr_en, ram1_wr_en;
 wire [PE_SIZE-1:0] ram0_rd_en, ram1_rd_en;
 wire [RAM_DATA_WIDTH*PE_SIZE-1:0] ram0_rd_data, ram1_rd_data;
 
 // WriteControl - Always write to non-read buffer
 assign ram0_wr_en = ram_wr_en & {PE_SIZE{buffer_sel_reg}}; // whenbufferstroberegion1For read时，Writebufferstroberegion0
 assign ram1_wr_en = ram_wr_en & {PE_SIZE{~buffer_sel_reg}}; // whenbufferstroberegion0For read时，Writebufferstroberegion1
 
 // ReadControl - Always read from current active buffer
 assign ram0_rd_en = ram_rd_en & {PE_SIZE{~buffer_sel_reg}}; // whenbufferstroberegion0For read时Readbufferstroberegion0
 assign ram1_rd_en = ram_rd_en & {PE_SIZE{buffer_sel_reg}}; // whenbufferstroberegion1For read时Readbufferstroberegion1
 
 // OutputMultiplexer - Select active buffer data output
 assign ram_rd_data = buffer_sel_reg ? ram1_rd_data : ram0_rd_data;
 
 // Buffer 0 RAM array instantiation
 ram_array #(
 .PE_SIZE(PE_SIZE),
 .RAM_ADDR_WIDTH(RAM_ADDR_WIDTH),
 .RAM_DATA_WIDTH(RAM_DATA_WIDTH)
 ) u_ram_array_0 (
 .clk (clk),
 .ram_wr_en (ram0_wr_en),
 .ram_wr_addr (ram_wr_addr),
 .ram_wr_data (ram_wr_data),
 .ram_wr_strb (ram_wr_strb),
 .ram_rd_en (ram0_rd_en),
 .ram_rd_addr (ram_rd_addr),
 .ram_rd_data (ram0_rd_data)
 );
 
 // Buffer 1 RAM array instantiation
 ram_array #(
 .PE_SIZE(PE_SIZE),
 .RAM_ADDR_WIDTH(RAM_ADDR_WIDTH),
 .RAM_DATA_WIDTH(RAM_DATA_WIDTH)
 ) u_ram_array_1 (
 .clk (clk),
 .ram_wr_en (ram1_wr_en),
 .ram_wr_addr (ram_wr_addr),
 .ram_wr_data (ram_wr_data),
 .ram_wr_strb (ram_wr_strb),
 .ram_rd_en (ram1_rd_en),
 .ram_rd_addr (ram_rd_addr),
 .ram_rd_data (ram1_rd_data)
 );

endmodule