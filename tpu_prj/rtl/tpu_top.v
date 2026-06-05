module tpu_top #(
 parameter AXI_ID_WIDTH = 4 ,
 parameter AXI_ADDR_WIDTH = 32 ,
 parameter AXI_DATA_WIDTH = 64 ,
 parameter AXI_AWUSER_WIDTH = 1 ,
 parameter AXI_WUSER_WIDTH = 1 ,
 parameter AXI_BUSER_WIDTH = 1 ,

 parameter CSR_DATA_WIDTH = 32 ,
 parameter CSR_ADDR_WIDTH = 8 ,

 parameter PE_SIZE = 8 , // PE count / array size
 parameter MATRIX_DIM_WIDTH = 8 , // Matrix dimension width
 parameter PRECISION_MODE_WIDTH = 4 , // Precision mode width
 parameter RAM_ADDR_WIDTH = 5 , // RAM address width
 parameter RAM_C_ADDR_WIDTH = 4 , // RAM address width
 parameter RAM_D_ADDR_WIDTH = 4 , // RAM address width
 parameter RAM_DATA_WIDTH = 64 , // RAMData width
 parameter FIFO_DATA_WIDTH = 32 , // FIFO data width
 parameter FIFO_DEPTH = 32 , // FIFO depth
 parameter MATRIX_A_BASE_ADDR = 32'h0000_0000 , // Matrix A base address
 parameter MATRIX_B_BASE_ADDR = 32'h0000_4000 , // Matrix B base address
 parameter MATRIX_C_BASE_ADDR = 32'h0000_8000 , // Matrix C base address
 parameter MATRIX_D_BASE_ADDR = 32'h0000_C000 ,

 parameter DATA_WIDTH = 32 

) (
 /******************** AXI Slave interface ********************/
 // Global signals
 input wire clk ,
 input wire rst_n ,

 // Write address channel
 input wire [ AXI_ID_WIDTH-1:0] s_axi_awid ,
 input wire [ AXI_ADDR_WIDTH-1:0] s_axi_awaddr ,
 input wire [ 7:0] s_axi_awlen ,
 input wire [ 2:0] s_axi_awsize ,
 input wire [ 1:0] s_axi_awburst ,
 input wire s_axi_awlock ,
 input wire [ 3:0] s_axi_awcache ,
 input wire [ 2:0] s_axi_awprot ,
 input wire [ 3:0] s_axi_awqos ,
 input wire [ 3:0] s_axi_awregion ,
 input wire [ AXI_AWUSER_WIDTH-1:0] s_axi_awuser ,
 input wire s_axi_awvalid ,
 output wire s_axi_awready ,

 // Write data channel
 input wire [ AXI_DATA_WIDTH-1:0] s_axi_wdata ,
 input wire [( AXI_DATA_WIDTH/8)-1:0] s_axi_wstrb ,
 input wire s_axi_wlast ,
 input wire [ AXI_WUSER_WIDTH-1:0] s_axi_wuser ,
 input wire s_axi_wvalid ,
 output wire s_axi_wready ,

 // Write response channel
 output wire [ AXI_ID_WIDTH-1:0] s_axi_bid ,
 output wire [ 1:0] s_axi_bresp ,
 output wire [ AXI_BUSER_WIDTH-1:0] s_axi_buser ,
 output wire s_axi_bvalid ,
 input wire s_axi_bready ,

 /******************** AXI-Lite Slave interface ********************/
 // Write address channel
 input wire [ 8-1:0] s_axil_awaddr ,
 input wire s_axil_awvalid ,
 output wire s_axil_awready ,
 
 // Write data channel
 input wire [ CSR_DATA_WIDTH-1:0] s_axil_wdata ,
 input wire [ CSR_DATA_WIDTH/8-1:0] s_axil_wstrb ,
 input wire s_axil_wvalid ,
 output wire s_axil_wready ,
 
 // Write response channel
 output wire [1:0] s_axil_bresp ,
 output wire s_axil_bvalid ,
 input wire s_axil_bready ,
 
 // Read address channel
 input wire [ 8-1:0] s_axil_araddr ,
 input wire s_axil_arvalid ,
 output wire s_axil_arready ,
 
 // Read data channel
 output wire [ CSR_DATA_WIDTH-1:0] s_axil_rdata ,
 output wire [1:0] s_axil_rresp ,
 output wire s_axil_rvalid ,
 input wire s_axil_rready ,

 /******************** AXI Master interface ********************/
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
 output wire m_axi_bready 

);

 // AXI RAM write interface
 wire ram_wr_en ;
 wire [ AXI_ADDR_WIDTH-1:0] ram_wr_addr ;
 wire [ AXI_DATA_WIDTH-1:0] ram_wr_data ;
 wire [ (AXI_DATA_WIDTH/8)-1:0] ram_wr_strb ;
 
 // RAM array A write interface
 wire [ PE_SIZE-1:0] ram_a_wr_en ;
 wire [ RAM_ADDR_WIDTH*PE_SIZE-1:0] ram_a_wr_addr ;
 wire [ RAM_DATA_WIDTH*PE_SIZE-1:0] ram_a_wr_data ;
 wire [(RAM_DATA_WIDTH/8)*PE_SIZE-1:0] ram_a_wr_strb ; // Write strobe

 wire a_index_wr_en ;
 wire [ RAM_ADDR_WIDTH-1:0] a_index_wr_addr ;
 wire [ RAM_DATA_WIDTH-1:0] a_index_wr_data ;
 
 // RAM array B write interface
 wire [ PE_SIZE-1:0] ram_b_wr_en ;
 wire [ RAM_ADDR_WIDTH*PE_SIZE-1:0] ram_b_wr_addr ;
 wire [ RAM_DATA_WIDTH*PE_SIZE-1:0] ram_b_wr_data ;
 wire [(RAM_DATA_WIDTH/8)*PE_SIZE-1:0] ram_b_wr_strb ; // Write strobe

 // RAM array C write interface
 wire [ PE_SIZE-1:0] ram_c_wr_en ;
 wire [ RAM_C_ADDR_WIDTH*PE_SIZE-1:0] ram_c_wr_addr ;
 wire [ RAM_DATA_WIDTH*PE_SIZE-1:0] ram_c_wr_data ;
 wire [(RAM_DATA_WIDTH/8)*PE_SIZE-1:0] ram_c_wr_strb ; // Write strobe
 
 // Matrix A RAM array read interface
 wire [ PE_SIZE-1:0] ram_a_rd_en ;
 wire [ RAM_ADDR_WIDTH*PE_SIZE-1:0] ram_a_rd_addr ;
 wire [ RAM_DATA_WIDTH*PE_SIZE-1:0] ram_a_rd_data ;
 
 // Matrix A array write interface
 wire [ PE_SIZE-1:0] systolic_a_wr_en ;
 wire [ DATA_WIDTH*PE_SIZE-1:0] systolic_a_wr_data ;

 // Matrix B RAM array read interface
 wire [ PE_SIZE-1:0] ram_b_rd_en ;
 wire [ RAM_ADDR_WIDTH*PE_SIZE-1:0] ram_b_rd_addr ;
 wire [ RAM_DATA_WIDTH*PE_SIZE-1:0] ram_b_rd_data ;
 
 // Matrix B array write interface
 wire [ PE_SIZE-1:0] systolic_b_wr_en ;
 wire [ DATA_WIDTH*PE_SIZE-1:0] systolic_b_wr_data ;

 // Matrix C RAM array read interface
 wire [ PE_SIZE-1:0] ram_c_rd_en ;
 wire [ RAM_C_ADDR_WIDTH*PE_SIZE-1:0] ram_c_rd_addr ;
 wire [ RAM_DATA_WIDTH*PE_SIZE-1:0] ram_c_rd_data ;
 
 // Matrix C FIFO array write interface
 wire [ PE_SIZE-1:0] fifo_c_wr_en ;
 wire [ FIFO_DATA_WIDTH*PE_SIZE-1:0] fifo_c_wr_data ;
 wire [ PE_SIZE-1:0] fifo_c_full ; // FIFO full signal
 wire [ PE_SIZE-1:0] fifo_c_almost_full ; // FIFO almost full signal

 wire axi_wr_ready ;

 // CSRAccess
 wire csr_wr_en ;
 wire [ CSR_ADDR_WIDTH-1:0] csr_wr_addr ;
 wire [ CSR_DATA_WIDTH-1:0] csr_wr_data ;
 wire [ CSR_DATA_WIDTH/8-1:0] csr_wr_strb ;
 wire csr_rd_en ;
 wire [ CSR_ADDR_WIDTH-1:0] csr_rd_addr ;
 wire [ CSR_DATA_WIDTH-1:0] csr_rd_data ;

 wire [ MATRIX_DIM_WIDTH-1:0] matrix_m1 ;
 wire [ MATRIX_DIM_WIDTH-1:0] matrix_n1 ;
 wire [ MATRIX_DIM_WIDTH-1:0] matrix_k1 ;
 wire [ PRECISION_MODE_WIDTH-1:0] precision_mode1 ;
 wire sparse_en1 ;

 wire [ MATRIX_DIM_WIDTH-1:0] matrix_m2 ;
 wire [ MATRIX_DIM_WIDTH-1:0] matrix_n2 ;
 wire [ MATRIX_DIM_WIDTH-1:0] matrix_k2 ;
 wire [ PRECISION_MODE_WIDTH-1:0] precision_mode2 ;
 wire sparse_en2 ;

 wire [ MATRIX_DIM_WIDTH-1:0] matrix_m3 ;
 wire [ MATRIX_DIM_WIDTH-1:0] matrix_n3 ;
 wire [ MATRIX_DIM_WIDTH-1:0] matrix_k3 ;
 wire [ PRECISION_MODE_WIDTH-1:0] precision_mode3 ;

 wire ram_a_wr_done ; // Matrix AWrite done signal
 wire ram_b_wr_done ; // Matrix BWrite done signal
 wire ram_c_wr_done ; // Matrix CWrite done signal

 wire ram_a_read_ready ; // Matrix ARead准prepareReadySignal
 wire ram_b_read_ready ; // Matrix BRead准prepareReadySignal
 wire ram_c_read_ready ; // Matrix CRead准prepareReadySignal
 wire ram_d_read_ready ; // DMatrixRead准prepareReadySignal

 wire ram_a_write_ready ; // Matrix AWrite准prepareReadySignal
 wire ram_b_write_ready ; // Matrix BWrite准prepareReadySignal
 wire ram_c_write_ready ; // Matrix CWrite准prepareReadySignal
 wire ram_d_write_ready ; // DMatrixWrite准prepareReadySignal

 wire load_busy ; // Busy status indication
 wire load_done ; // Transfer done indication

 wire rctf_done ;
 wire rctf_busy ;

 // Matrix A FIFO array read interface
 wire [ PE_SIZE-1:0] fifo_a_rd_en ;
 wire [ FIFO_DATA_WIDTH*PE_SIZE-1:0] fifo_a_rd_data ;
 wire [ PE_SIZE-1:0] fifo_a_empty ;
 wire [ PE_SIZE-1:0] fifo_a_almost_empty;

 // Matrix B FIFO array read interface
 wire [ PE_SIZE-1:0] fifo_b_rd_en ;
 wire [ FIFO_DATA_WIDTH*PE_SIZE-1:0] fifo_b_rd_data ;
 wire [ PE_SIZE-1:0] fifo_b_empty ;
 wire [ PE_SIZE-1:0] fifo_b_almost_empty;

 // Matrix C FIFO array read interface
 wire [ PE_SIZE-1:0] fifo_c_rd_en ;
 wire [ FIFO_DATA_WIDTH*PE_SIZE-1:0] fifo_c_rd_data ;
 wire [ PE_SIZE-1:0] fifo_c_empty ;
 wire [ PE_SIZE-1:0] fifo_c_almost_empty;

 // Systolic array data interface
 wire [ FIFO_DATA_WIDTH*PE_SIZE-1:0] systolic_a_data ;
 wire [ FIFO_DATA_WIDTH*PE_SIZE-1:0] systolic_b_data ;
 
 // First and last data pulse
 wire first_data ;
 wire last_data ;

 wire [ DATA_WIDTH*PE_SIZE*8-1:0] systolic_to_accu_data ;
 wire [ PE_SIZE-1:0] systolic_to_accu_sel ;

 wire [ DATA_WIDTH*PE_SIZE-1:0] accu_to_fifo_data ;
 wire [ PE_SIZE-1:0] accu_to_fifo_wr_en ;

 wire accu_done ;
 wire [ DATA_WIDTH*PE_SIZE-1:0] accu_data ;

 wire fifo_c_rd_en_single ;

 wire [ RAM_DATA_WIDTH*PE_SIZE-1:0] ram_d_wr_data ;
 wire [ RAM_DATA_WIDTH/8-1:0] ram_d_wr_strb ;
 wire ram_d_wr_en ;
 wire [ RAM_D_ADDR_WIDTH-1:0] ram_d_wr_addr ;

 wire compute_done ;

 wire [ RAM_DATA_WIDTH*PE_SIZE-1:0] ram_d_rd_data ;
 wire [ PE_SIZE-1:0] ram_d_rd_en ;
 wire [ RAM_D_ADDR_WIDTH*PE_SIZE-1:0] ram_d_rd_addr ;

 wire [ DATA_WIDTH*PE_SIZE-1:0] up_all ; //8columns input,8bit num
 wire [ DATA_WIDTH*PE_SIZE-1:0] left_all ; //8rows input ,8bit num
 wire [ 1:0] control ;

 wire transfer_start ; // Transfer start pulse
 wire [ AXI_ADDR_WIDTH-1:0] axi_target_addr ; // AXI target address
 wire [ 15:0] transfer_count ; // Transfer data amount
 wire [ AXI_ADDR_WIDTH-1:0] ram_base_addr ; // RAM base address
 wire transfer_done ; // Transfer done signal
 wire [ 1:0] transfer_status ; // Transfer status

 wire axi_rd_en ;
 wire [ AXI_ADDR_WIDTH-1:0] axi_rd_addr ;
 wire [ AXI_DATA_WIDTH-1:0] axi_rd_data ;
 wire axi_rd_data_vld ;


 assign control = {last_data, first_data} ;
 assign left_all = systolic_a_data ;
 assign up_all = systolic_b_data ;
 assign fifo_c_rd_en = {PE_SIZE{fifo_c_rd_en_single}};




 axi4_full_slave #(
 .AXI_ID_WIDTH (AXI_ID_WIDTH ) ,
 .AXI_ADDR_WIDTH (AXI_ADDR_WIDTH ) ,
 .AXI_DATA_WIDTH (AXI_DATA_WIDTH ) ,
 .AXI_AWUSER_WIDTH (AXI_AWUSER_WIDTH) ,
 .AXI_WUSER_WIDTH (AXI_WUSER_WIDTH ) ,
 .AXI_BUSER_WIDTH (AXI_BUSER_WIDTH )
 ) axi4_full_slave_inst (
 // Global signals
 .s_axi_aclk (clk),
 .s_axi_aresetn (rst_n),

 // Write address channel
 .s_axi_awid (s_axi_awid),
 .s_axi_awaddr (s_axi_awaddr),
 .s_axi_awlen (s_axi_awlen),
 .s_axi_awsize (s_axi_awsize),
 .s_axi_awburst (s_axi_awburst),
 .s_axi_awlock (s_axi_awlock),
 .s_axi_awcache (s_axi_awcache),
 .s_axi_awprot (s_axi_awprot),
 .s_axi_awqos (s_axi_awqos),
 .s_axi_awregion (s_axi_awregion),
 .s_axi_awuser (s_axi_awuser),
 .s_axi_awvalid (s_axi_awvalid),
 .s_axi_awready (s_axi_awready),

 // Write data channel
 .s_axi_wdata (s_axi_wdata),
 .s_axi_wstrb (s_axi_wstrb),
 .s_axi_wlast (s_axi_wlast),
 .s_axi_wuser (s_axi_wuser),
 .s_axi_wvalid (s_axi_wvalid),
 .s_axi_wready (s_axi_wready),

 // Write response channel
 .s_axi_bid (s_axi_bid),
 .s_axi_bresp (s_axi_bresp),
 .s_axi_buser (s_axi_buser),
 .s_axi_bvalid (s_axi_bvalid),
 .s_axi_bready (s_axi_bready),

 // RAM interface outputs
 .ram_wr_en (ram_wr_en),
 .ram_wr_addr (ram_wr_addr),
 .ram_wr_data (ram_wr_data),
 .ram_wr_strb (ram_wr_strb),

 .ram_wr_ready (axi_wr_ready)
 );

 axi4_lite_slave #(
 .AXI_DATA_WIDTH(CSR_DATA_WIDTH), // Data width
 .AXI_ADDR_WIDTH(CSR_ADDR_WIDTH) // Address width，8bit=256byteempty间
 ) axi4_lite_slave_inst (
 .s_axil_aclk (clk),
 .s_axil_aresetn (rst_n),
 
 // Write address channel
 .s_axil_awaddr (s_axil_awaddr),
 .s_axil_awvalid (s_axil_awvalid),
 .s_axil_awready (s_axil_awready),
 
 // Write data channel
 .s_axil_wdata (s_axil_wdata),
 .s_axil_wstrb (s_axil_wstrb),
 .s_axil_wvalid (s_axil_wvalid),
 .s_axil_wready (s_axil_wready),
 
 // Write response channel
 .s_axil_bresp (s_axil_bresp),
 .s_axil_bvalid (s_axil_bvalid),
 .s_axil_bready (s_axil_bready),
 
 // Read address channel
 .s_axil_araddr (s_axil_araddr),
 .s_axil_arvalid (s_axil_arvalid),
 .s_axil_arready (s_axil_arready),
 
 // Read data channel
 .s_axil_rdata (s_axil_rdata),
 .s_axil_rresp (s_axil_rresp),
 .s_axil_rvalid (s_axil_rvalid),
 .s_axil_rready (s_axil_rready),
 
 // CSR interface signals
 .csr_wr_en (csr_wr_en),
 .csr_wr_addr (csr_wr_addr),
 .csr_wr_data (csr_wr_data),
 .csr_wr_strb (csr_wr_strb),
 .csr_rd_en (csr_rd_en),
 .csr_rd_addr (csr_rd_addr),
 .csr_rd_data (csr_rd_data)
 );

 csr_bank #(
 .CSR_DATA_WIDTH (CSR_DATA_WIDTH) ,
 .CSR_ADDR_WIDTH (CSR_ADDR_WIDTH) ,
 .MATRIX_DIM_WIDTH (MATRIX_DIM_WIDTH) ,
 .PRECISION_MODE_WIDTH (PRECISION_MODE_WIDTH)
 ) csr_bank_inst(
 // Clock and reset
 .clk (clk),
 .rst_n (rst_n),
 
 // CSR access interface
 .csr_wr_en (csr_wr_en),
 .csr_wr_addr (csr_wr_addr),
 .csr_wr_data (csr_wr_data),
 .csr_wr_strb (csr_wr_strb),
 .csr_rd_en (csr_rd_en),
 .csr_rd_addr (csr_rd_addr),
 .csr_rd_data (csr_rd_data),
 
 // AXIDatatransfertransportControl
 .axi_wr_ready (axi_wr_ready), // AXI write ready signal

 .ram_c_write_ready (ram_c_write_ready), // RAM Write ready signal
 .ram_c_wr_done (ram_c_wr_done), // RAM CwriteDone signal

 .ram_b_read_ready (ram_b_read_ready), // RAM BreadReadySignal
 .ram_d_write_ready (ram_d_write_ready), // RAM DWrite ready signal
 .compute_done (compute_done), // ComputeDone signal

 .ram_d_read_ready (ram_d_read_ready),
 .transfer_done (transfer_done),

 // Configuration output
 .matrix_m1 (matrix_m1),
 .matrix_n1 (matrix_n1),
 .matrix_k1 (matrix_k1),
 .precision_mode1 (precision_mode1),
 .sparse_en1 (sparse_en1),

 .matrix_m2 (matrix_m2),
 .matrix_n2 (matrix_n2),
 .matrix_k2 (matrix_k2),
 .precision_mode2 (precision_mode2),
 .sparse_en2 (sparse_en2),

 .matrix_m3 (matrix_m3),
 .matrix_n3 (matrix_n3),
 .matrix_k3 (matrix_k3),
 .precision_mode3 (precision_mode3)
 );

 matrix_mem_mapper #(
 .PE_SIZE (PE_SIZE),
 .MATRIX_DIM_WIDTH (MATRIX_DIM_WIDTH),
 .PRECISION_MODE_WIDTH (PRECISION_MODE_WIDTH),
 .AXI_DATA_WIDTH (AXI_DATA_WIDTH),
 .AXI_ADDR_WIDTH (AXI_ADDR_WIDTH),
 .RAM_ADDR_WIDTH (RAM_ADDR_WIDTH),
 .RAM_C_ADDR_WIDTH (RAM_C_ADDR_WIDTH),
 .RAM_DATA_WIDTH (RAM_DATA_WIDTH),
 .MATRIX_A_BASE_ADDR (MATRIX_A_BASE_ADDR),
 .MATRIX_B_BASE_ADDR (MATRIX_B_BASE_ADDR),
 .MATRIX_C_BASE_ADDR (MATRIX_C_BASE_ADDR),
 .MATRIX_D_BASE_ADDR (MATRIX_D_BASE_ADDR)
 ) matrix_mem_mapper_inst (
 // Clock and reset
 .clk (clk),
 .rst_n (rst_n),
 
 // AXI RAM write interface
 .ram_wr_en (ram_wr_en),
 .ram_wr_addr (ram_wr_addr),
 .ram_wr_data (ram_wr_data),
 .ram_wr_strb (ram_wr_strb),
 
 // CSR register configuration
 .matrix_m (matrix_m1), 
 .matrix_n (matrix_n1), 
 .matrix_k (matrix_k1), 
 .precision_mode (precision_mode1), // DataPrecision mode
 .sparse_en (sparse_en1),
 
 // RAM array A write interface
 .ram_a_wr_en (ram_a_wr_en),
 .ram_a_wr_addr (ram_a_wr_addr),
 .ram_a_wr_data (ram_a_wr_data),
 .ram_a_wr_strb (ram_a_wr_strb), // Write strobe

 .a_index_wr_en (a_index_wr_en),
 .a_index_wr_addr (a_index_wr_addr),
 .a_index_wr_data (a_index_wr_data),

 // RAM array B write interface
 .ram_b_wr_en (ram_b_wr_en),
 .ram_b_wr_addr (ram_b_wr_addr),
 .ram_b_wr_data (ram_b_wr_data),
 .ram_b_wr_strb (ram_b_wr_strb), // Write strobe

 // RAM array C write interface
 .ram_c_wr_en (ram_c_wr_en),
 .ram_c_wr_addr (ram_c_wr_addr),
 .ram_c_wr_data (ram_c_wr_data),
 .ram_c_wr_strb (ram_c_wr_strb), // Write strobe

 // MatrixWrite done signal
 .ram_a_wr_done (ram_a_wr_done), // Matrix AWrite done signal
 .ram_b_wr_done (ram_b_wr_done), // Matrix BWrite done signal 
 .ram_c_wr_done (ram_c_wr_done) // Matrix CWrite done signal
 );

 ram_array_pingpong #(
 .PE_SIZE (PE_SIZE), // PE count / array size
 .RAM_ADDR_WIDTH (RAM_ADDR_WIDTH), // RAM address width
 .RAM_DATA_WIDTH (RAM_DATA_WIDTH) // RAMData width
 ) a_ram_array_pingpong_inst (
 // Global clock
 .clk (clk),
 .rst_n (rst_n),

 // Buffer control signals
 .write_complete (ram_a_wr_done), 
 .read_complete (load_done),
 .buffer_select (),
 .read_ready (ram_a_read_ready), 
 .write_ready (),

 // Write interface
 .ram_wr_en (ram_a_wr_en),
 .ram_wr_addr (ram_a_wr_addr),
 .ram_wr_data (ram_a_wr_data),
 .ram_wr_strb (ram_a_wr_strb),

 // Read interface
 .ram_rd_en (ram_a_rd_en),
 .ram_rd_addr (ram_a_rd_addr),
 .ram_rd_data (ram_a_rd_data)
 );

 ram_array_pingpong #(
 .PE_SIZE (PE_SIZE), // PE count / array size
 .RAM_ADDR_WIDTH (RAM_ADDR_WIDTH), // RAM address width
 .RAM_DATA_WIDTH (RAM_DATA_WIDTH) // RAMData width
 ) b_ram_array_pingpong_inst (
 // Global clock
 .clk (clk),
 .rst_n (rst_n),

 // Buffer control signals
 .write_complete (ram_b_wr_done), 
 .read_complete (load_done),
 .buffer_select (),
 .read_ready (ram_b_read_ready), 
 .write_ready (),

 // Write interface
 .ram_wr_en (ram_b_wr_en),
 .ram_wr_addr (ram_b_wr_addr),
 .ram_wr_data (ram_b_wr_data),
 .ram_wr_strb (ram_b_wr_strb),

 // Read interface
 .ram_rd_en (ram_b_rd_en),
 .ram_rd_addr (ram_b_rd_addr),
 .ram_rd_data (ram_b_rd_data)
 );

 ram_array_pingpong #(
 .PE_SIZE (PE_SIZE), // PE count / array size
 .RAM_ADDR_WIDTH (RAM_C_ADDR_WIDTH), // RAM address width
 .RAM_DATA_WIDTH (RAM_DATA_WIDTH) // RAMData width
 ) c_ram_array_pingpong_inst (
 // Global clock
 .clk (clk),
 .rst_n (rst_n),

 // Buffer control signals
 .write_complete (ram_c_wr_done), 
 .read_complete (load_done),
 .buffer_select (),
 .read_ready (ram_c_read_ready), 
 .write_ready (ram_c_write_ready),

 // Write interface
 .ram_wr_en (ram_c_wr_en),
 .ram_wr_addr (ram_c_wr_addr),
 .ram_wr_data (ram_c_wr_data),
 .ram_wr_strb (ram_c_wr_strb),

 // Read interface
 .ram_rd_en (ram_c_rd_en),
 .ram_rd_addr (ram_c_rd_addr),
 .ram_rd_data (ram_c_rd_data)
 );

 data_flow_load #(
 .PE_SIZE (PE_SIZE), // PE count / array size
 .MATRIX_DIM_WIDTH (MATRIX_DIM_WIDTH), // Matrix dimension width
 .PRECISION_MODE_WIDTH (PRECISION_MODE_WIDTH), // Precision mode width
 .RAM_ADDR_WIDTH (RAM_ADDR_WIDTH), // RAM address width
 .RAM_DATA_WIDTH (RAM_DATA_WIDTH), // RAMData width
 .SYS_DATA_WIDTH (DATA_WIDTH) 
 ) data_flow_load_inst(
 // Clock and reset
 .clk (clk) ,
 .rst_n (rst_n) ,

 // CSR register configuration
 .matrix_m (matrix_m2) ,
 .matrix_n (matrix_n2) ,
 .matrix_k (matrix_k2) ,
 .precision_mode (precision_mode2) ,
 .sparse_en (sparse_en2) ,
 
 // Control signals
 .ram_a_read_ready (ram_a_read_ready) , // Matrix A RAM ready signal
 .ram_b_read_ready (ram_b_read_ready) , // Matrix B RAM ready signal
 .ram_d_write_ready (ram_d_write_ready) ,
 .load_busy (load_busy) , // Busy status indication
 .load_done (load_done) , // Transfer done indication

 .compute_done (compute_done) ,

 .a_index_wr_en (a_index_wr_en) ,
 .a_index_wr_addr (a_index_wr_addr) ,
 .a_index_wr_data (a_index_wr_data) ,

 // Matrix A RAM array read interface
 .ram_a_rd_en (ram_a_rd_en) ,
 .ram_a_rd_addr (ram_a_rd_addr) ,
 .ram_a_rd_data (ram_a_rd_data) ,
 
 // Matrix A array write interface
 .systolic_a_wr_en (systolic_a_wr_en) ,
 .systolic_a_wr_data (systolic_a_wr_data) ,

 // Matrix B RAM array read interface
 .ram_b_rd_en (ram_b_rd_en) ,
 .ram_b_rd_addr (ram_b_rd_addr) ,
 .ram_b_rd_data (ram_b_rd_data) ,

 // Matrix B array write interface
 .systolic_b_wr_en (systolic_b_wr_en) ,
 .systolic_b_wr_data (systolic_b_wr_data),

 .first_data (first_data), // 第一 datapulsestrobe
 .last_data (last_data) // Last datapulsestrobe
 );

 data_flow_load_c #(
 .PE_SIZE (PE_SIZE), // PE count / array size
 .MATRIX_DIM_WIDTH (MATRIX_DIM_WIDTH), // Matrix dimension width
 .PRECISION_MODE_WIDTH (PRECISION_MODE_WIDTH), // Precision mode width
 .RAM_ADDR_WIDTH (RAM_C_ADDR_WIDTH), // RAM address width
 .RAM_DATA_WIDTH (RAM_DATA_WIDTH), // RAMData width
 .FIFO_DATA_WIDTH (FIFO_DATA_WIDTH) // FIFO data width，typically equals RAM_DATA_WIDTH相same
 ) data_flow_load_c_inst (
 // Clock and reset
 .clk (clk),
 .rst_n (rst_n),
 
 // CSR register configuration
 .matrix_m (matrix_m2), // Matrix C row count
 .matrix_n (matrix_n2), // Matrix C column count
 .precision_mode (precision_mode2), // Precision mode
 
 // Control signals
 .ram_c_read_ready (ram_c_read_ready), // Matrix C RAM write done signal
 .ram_d_write_ready (ram_d_write_ready), // Matrix D RAM write done signal
 .rctf_busy (rctf_busy), // Busy status indication
 .rctf_done (rctf_done), // Transfer done indication

 .compute_done (compute_done), // ComputeDone signal
 
 // Matrix CRAMRead interface
 .ram_c_rd_en (ram_c_rd_en),
 .ram_c_rd_addr (ram_c_rd_addr),
 .ram_c_rd_data (ram_c_rd_data),
 
 // Matrix CFIFOWrite interface
 .fifo_c_wr_en (fifo_c_wr_en),
 .fifo_c_wr_data (fifo_c_wr_data),
 .fifo_c_full (fifo_c_full), // FIFO full signal
 .fifo_c_almost_full(fifo_c_almost_full) // FIFO almost full signal
 );

 delay_array #(
 .PE_SIZE (PE_SIZE),
 .DATA_WIDTH (DATA_WIDTH)
 ) a_delay_array_inst (
 // Clock and reset
 .clk (clk),
 .rst_n (rst_n),

 .wr_en (systolic_a_wr_en),
 .data_in (systolic_a_wr_data),

 .data_out (systolic_a_data)
 );

 delay_array #(
 .PE_SIZE (PE_SIZE),
 .DATA_WIDTH (DATA_WIDTH)
 ) b_delay_array_inst (
 // Clock and reset
 .clk (clk),
 .rst_n (rst_n),

 .wr_en (systolic_b_wr_en),
 .data_in (systolic_b_wr_data),

 .data_out (systolic_b_data)
 );

 fifo_array #(
 .PE_SIZE (PE_SIZE), // FIFO count / array size
 .DATA_WIDTH (FIFO_DATA_WIDTH), // each FIFO data width
 .FIFO_DEPTH (FIFO_DEPTH), // Depth per FIFO
 .ALMOST_FULL_TH (4), // Almost full threshold
 .ALMOST_EMPTY_TH(4) // Almost empty threshold
 ) c_fifo_array_inst (
 // Clock and reset
 .clk (clk),
 .rst_n (rst_n),

 // Write interface
 .wr_en (fifo_c_wr_en),
 .data_in (fifo_c_wr_data),

 // Read interface
 .rd_en (fifo_c_rd_en),
 .data_out (fifo_c_rd_data),

 // Status signals
 .full (fifo_c_full),
 .empty (fifo_c_empty),
 .almost_full (fifo_c_almost_full),
 .almost_empty (fifo_c_almost_empty)
 );


 systolic_array #(
 .DATA_WIDTH(DATA_WIDTH),
 .PE_SIZE(PE_SIZE) 
 )systolic_array_inst(
 .clk (clk),
 .rst_n (rst_n),
 .control (control),
 .up_all (up_all), //8columns input,8bit num
 .left_all (left_all), //8rows input ,8bit num
 .precision_mode (precision_mode2),
 .data_selected (systolic_to_accu_data),
 .done_systolic (accu_done),
 .data_valid (systolic_to_accu_sel)//Select signal, connected to accumulator control
 );

 accumulator_array #(
 .DATA_WIDTH(DATA_WIDTH),
 .PE_SIZE(PE_SIZE)
 )accumulator_array_inst(
 .clk (clk),
 .rst_n (rst_n),
 .precision_mode (precision_mode2),
 .num (systolic_to_accu_data),
 .data_valid (systolic_to_accu_sel),
 .out (accu_to_fifo_data),//Accumulation output, connected to FIFO array
 .wr_en_to_fifo (accu_to_fifo_wr_en)
 );


 fifo_array #(
 .PE_SIZE (PE_SIZE), // FIFO count / array size
 .DATA_WIDTH (FIFO_DATA_WIDTH), // each FIFO data width
 .FIFO_DEPTH (32), // Depth per FIFO
 .ALMOST_FULL_TH (4), // Almost full threshold
 .ALMOST_EMPTY_TH(4) // Almost empty threshold
 ) a_dot_b_fifo_array_inst (
 // Clock and reset
 .clk (clk),
 .rst_n (rst_n),

 // Write interface
 .wr_en (accu_to_fifo_wr_en),
 .data_in (accu_to_fifo_data),

 // Read interface
 .rd_en (fifo_c_rd_en),
 .data_out (accu_data),

 // Status signals
 .full (),
 .empty (),
 .almost_full (),
 .almost_empty ()
 );

 c_matrix_adder #(
 .DATA_WIDTH(DATA_WIDTH),
 .PE_SIZE(PE_SIZE),
 .ADDR_WIDTH(RAM_D_ADDR_WIDTH)
 ) c_matrix_adder_inst(
 .clk (clk),
 .rst_n (rst_n),
 .PE_data (accu_data),
 .RAM_C_data (fifo_c_rd_data),
 .done_systolic (accu_done),
 .done_fifoC (!fifo_c_empty),
 .done_transfer (ram_d_write_ready),
 .precision_mode (precision_mode2),
 .rd_en (fifo_c_rd_en_single),
 .wr_data (ram_d_wr_data),
 .wr_strb (ram_d_wr_strb),
 .wr_en (ram_d_wr_en),
 .wr_addr (ram_d_wr_addr),
 .done (compute_done)
 );

 ram_array_pingpong #(
 .PE_SIZE (PE_SIZE), // PE count / array size
 .RAM_ADDR_WIDTH (RAM_C_ADDR_WIDTH), // RAM address width
 .RAM_DATA_WIDTH (RAM_DATA_WIDTH) // RAMData width
 ) d_ram_array_pingpong_inst (
 // Global clock
 .clk (clk),
 .rst_n (rst_n),

 // Buffer control signals
 .write_complete (compute_done), 
 .read_complete (transfer_done),
 .buffer_select (),
 .read_ready (ram_d_read_ready), 
 .write_ready (ram_d_write_ready),

 // Write interface
 .ram_wr_en ({PE_SIZE{ram_d_wr_en}}),
 .ram_wr_addr ({PE_SIZE{ram_d_wr_addr}}),
 .ram_wr_data (ram_d_wr_data),
 .ram_wr_strb ({PE_SIZE{ram_d_wr_strb}}),

 // Read interface
 .ram_rd_en (ram_d_rd_en),
 .ram_rd_addr (ram_d_rd_addr),
 .ram_rd_data (ram_d_rd_data)
 );

 transfer_d_to_axi_ctrl #(
 .PE_SIZE (PE_SIZE),
 .AXI_DATA_WIDTH (AXI_DATA_WIDTH),
 .AXI_ADDR_WIDTH (AXI_ADDR_WIDTH),
 .RAM_ADDR_WIDTH (RAM_D_ADDR_WIDTH),
 .RAM_DATA_WIDTH (RAM_DATA_WIDTH),
 .MATRIX_D_BASE_ADDR (MATRIX_D_BASE_ADDR)
 ) transfer_d_to_axi_ctrl_inst (
 // Clock and reset
 .clk (clk),
 .rst_n (rst_n),

 // AXI read request interface
 .axi_rd_en (axi_rd_en), // Read enable signal
 .axi_rd_addr (axi_rd_addr), // Read request address
 .axi_rd_data (axi_rd_data), // Read data
 .axi_rd_data_vld (axi_rd_data_vld), // Read data valid

 // CSRRegistersConfiguration
 .matrix_m (matrix_m3),
 .matrix_n (matrix_n3),
 .precision_mode (precision_mode3),

 // RAM array D read interface
 .ram_d_rd_en (ram_d_rd_en),
 .ram_d_rd_addr (ram_d_rd_addr),
 .ram_d_rd_data (ram_d_rd_data),

 // Transfer control signals
 .a_dot_b_add_c_done(ram_d_read_ready), // Matrix computation done
 .transfer_start (transfer_start), // Start transfer pulse
 .transfer_count (transfer_count), // Transfer data amount
 .ram_base_addr (ram_base_addr), // RAM base address
 .axi_target_addr (axi_target_addr), // AXI target address

 // Status signals
 .transfer_done (transfer_done), // Transfer done
 .transfer_status (transfer_status) // Transfer status
 );

 axi4_full_master #(
 .AXI_ID_WIDTH (AXI_ID_WIDTH) ,
 .AXI_ADDR_WIDTH (AXI_ADDR_WIDTH) ,
 .AXI_DATA_WIDTH (AXI_DATA_WIDTH) ,
 .AXI_AWUSER_WIDTH (AXI_AWUSER_WIDTH) ,
 .AXI_WUSER_WIDTH (AXI_WUSER_WIDTH) ,
 .AXI_BUSER_WIDTH (AXI_BUSER_WIDTH) ,
 .MAX_BURST_LEN (255) ,
 .FIFO_DEPTH (16)
 ) axi4_full_master_inst(
 .m_axi_aclk (clk),
 .m_axi_aresetn (rst_n),

 // AXIWrite address channel
 .m_axi_awid (m_axi_awid),
 .m_axi_awaddr (m_axi_awaddr),
 .m_axi_awlen (m_axi_awlen),
 .m_axi_awsize (m_axi_awsize),
 .m_axi_awburst (m_axi_awburst),
 .m_axi_awlock (m_axi_awlock),
 .m_axi_awcache (m_axi_awcache),
 .m_axi_awprot (m_axi_awprot),
 .m_axi_awqos (m_axi_awqos),
 .m_axi_awregion (m_axi_awregion),
 .m_axi_awuser (m_axi_awuser),
 .m_axi_awvalid (m_axi_awvalid),
 .m_axi_awready (m_axi_awready),

 // AXIWrite data channel
 .m_axi_wdata (m_axi_wdata),
 .m_axi_wstrb (m_axi_wstrb),
 .m_axi_wlast (m_axi_wlast),
 .m_axi_wuser (m_axi_wuser),
 .m_axi_wvalid (m_axi_wvalid),
 .m_axi_wready (m_axi_wready),

 // AXIWrite response channel
 .m_axi_bid (m_axi_bid),
 .m_axi_bresp (m_axi_bresp),
 .m_axi_buser (m_axi_buser),
 .m_axi_bvalid (m_axi_bvalid),
 .m_axi_bready (m_axi_bready),

 // RAM interface
 .axi_rd_en (axi_rd_en),
 .axi_rd_addr (axi_rd_addr),
 .axi_rd_data (axi_rd_data),
 .axi_rd_data_vld (axi_rd_data_vld),

 // Control signals
 .transfer_start (transfer_start),
 .transfer_count (transfer_count),
 .ram_base_addr (ram_base_addr), // RAM base address
 .axi_target_addr (axi_target_addr),

 // Status signals
 .transfer_done (transfer_done),
 .transfer_status (transfer_status)
 );

 
endmodule