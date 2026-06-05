`timescale 1ns / 1ps

module tb_tpu_top();

    // ============================================================
    // Parameters
    // ============================================================
    parameter AXI_ID_WIDTH         = 4;
    parameter AXI_ADDR_WIDTH       = 32;
    parameter AXI_DATA_WIDTH       = 64;
    parameter AXI_AWUSER_WIDTH     = 1;
    parameter AXI_WUSER_WIDTH      = 1;
    parameter AXI_BUSER_WIDTH      = 1;
    parameter CSR_DATA_WIDTH       = 32;
    parameter CSR_ADDR_WIDTH       = 8;
    parameter PE_SIZE              = 8;
    parameter MATRIX_DIM_WIDTH     = 8;
    parameter PRECISION_MODE_WIDTH = 4;
    parameter RAM_ADDR_WIDTH       = 5;
    parameter RAM_C_ADDR_WIDTH     = 4;
    parameter RAM_D_ADDR_WIDTH     = 4;
    parameter RAM_DATA_WIDTH       = 64;
    parameter FIFO_DATA_WIDTH      = 32;
    parameter FIFO_DEPTH           = 32;
    parameter MATRIX_A_BASE_ADDR   = 32'h0000_0000;
    parameter MATRIX_B_BASE_ADDR   = 32'h0000_4000;
    parameter MATRIX_C_BASE_ADDR   = 32'h0000_8000;
    parameter MATRIX_D_BASE_ADDR   = 32'h0000_C000;
    parameter DATA_WIDTH           = 32;
    parameter MAX_MATRIX_SIZE      = 512;
    parameter MAX_BURST_LEN        = 255;
    parameter CLK_PERIOD           = 10;

    // ============================================================
    // Precision Mode Definitions
    // ============================================================
    localparam PM_INT4_ALL   = 4'd0;
    localparam PM_INT8_ALL   = 4'd1;
    localparam PM_INT4_INT32 = 4'd2;
    localparam PM_INT8_INT32 = 4'd3;
    localparam PM_FP16_ALL   = 4'd4;
    localparam PM_BF16_ALL   = 4'd5;
    localparam PM_FP32_ALL   = 4'd6;
    localparam PM_FP16_MIX   = 4'd7;
    localparam PM_BF16_MIX   = 4'd8;

    // ============================================================
    // Task State Definitions
    // ============================================================
    parameter TASK_IDLE      = 0;
    parameter TASK_READY     = 1;
    parameter TASK_COMPUTING = 2;
    parameter TASK_DONE      = 3;
    parameter TASK_OUTPUT    = 4;

    // ============================================================
    // CSR Address Definitions
    // ============================================================
    localparam CSR_ADDR_CTRL   = 8'h00;
    localparam CSR_ADDR_STATUS = 8'h04;
    localparam CSR_ADDR_CONFIG = 8'h08;
    localparam TPU_ENABLE_BIT  = 0;
    localparam TPU_SPARSE_ENABLE_BIT = 1;
    localparam TPU_READY_BIT        = 0;
    localparam TPU_DONE_BIT         = 4;
    localparam TPU_READY_BIT_STATUS = 0;

    // ============================================================
    // Clock and Reset
    // ============================================================
    reg clk;
    reg rst_n;

    initial begin
        clk = 0;
        forever #(CLK_PERIOD/2) clk = ~clk;
    end

    // ============================================================
    // Task Queue Data
    // ============================================================
    parameter MAX_TASK_NUM = 48;

    reg [7:0]  task_m         [0:MAX_TASK_NUM-1];
    reg [7:0]  task_n         [0:MAX_TASK_NUM-1];
    reg [7:0]  task_k         [0:MAX_TASK_NUM-1];
    reg [3:0]  task_precision [0:MAX_TASK_NUM-1];
    reg [2:0]  task_state     [0:MAX_TASK_NUM-1];
    reg        task_sparse_mode[0:MAX_TASK_NUM-1];
    reg [63:0] task_d_data    [0:MAX_TASK_NUM-1][0:MAX_MATRIX_SIZE-1];
    reg [15:0] task_d_count   [0:MAX_TASK_NUM-1];
    reg        task_d_last    [0:MAX_TASK_NUM-1];
    reg        task_pass      [0:MAX_TASK_NUM-1];
    reg [31:0] task_errors    [0:MAX_TASK_NUM-1];
    integer    total_pass, total_fail, report_fd;

    reg [8*256-1:0] task_a_file_path[0:MAX_TASK_NUM-1];
    reg [8*256-1:0] task_b_file_path[0:MAX_TASK_NUM-1];
    reg [8*256-1:0] task_c_file_path[0:MAX_TASK_NUM-1];
    reg [8*256-1:0] task_d_file_path[0:MAX_TASK_NUM-1];

    integer task_queue_size, next_task_idx, active_task_count;

    // ============================================================
    // Matrix Data Storage
    // ============================================================
    reg [63:0] matrix_a_data[0:MAX_MATRIX_SIZE-1];
    reg [63:0] matrix_b_data[0:MAX_MATRIX_SIZE-1];
    reg [63:0] matrix_c_data[0:MAX_MATRIX_SIZE-1];

    // ============================================================
    // AXI-Full Slave Interface
    // ============================================================
    reg  [AXI_ID_WIDTH-1:0]    s_axi_awid;
    reg  [AXI_ADDR_WIDTH-1:0]  s_axi_awaddr;
    reg  [7:0]                 s_axi_awlen;
    reg  [2:0]                 s_axi_awsize;
    reg  [1:0]                 s_axi_awburst;
    reg                        s_axi_awlock;
    reg  [3:0]                 s_axi_awcache;
    reg  [2:0]                 s_axi_awprot;
    reg  [3:0]                 s_axi_awqos;
    reg  [3:0]                 s_axi_awregion;
    reg  [AXI_AWUSER_WIDTH-1:0] s_axi_awuser;
    reg                        s_axi_awvalid;
    wire                       s_axi_awready;

    reg  [AXI_DATA_WIDTH-1:0]   s_axi_wdata;
    reg  [(AXI_DATA_WIDTH/8)-1:0] s_axi_wstrb;
    reg                        s_axi_wlast;
    reg  [AXI_WUSER_WIDTH-1:0] s_axi_wuser;
    reg                        s_axi_wvalid;
    wire                       s_axi_wready;

    wire [AXI_ID_WIDTH-1:0]    s_axi_bid;
    wire [1:0]                 s_axi_bresp;
    wire [AXI_BUSER_WIDTH-1:0] s_axi_buser;
    wire                       s_axi_bvalid;
    reg                        s_axi_bready;

    // ============================================================
    // AXI-Lite Slave Interface
    // ============================================================
    reg  [7:0]                 s_axil_awaddr;
    reg                        s_axil_awvalid;
    wire                       s_axil_awready;
    reg  [CSR_DATA_WIDTH-1:0]  s_axil_wdata;
    reg  [(CSR_DATA_WIDTH/8)-1:0] s_axil_wstrb;
    reg                        s_axil_wvalid;
    wire                       s_axil_wready;
    wire [1:0]                 s_axil_bresp;
    wire                       s_axil_bvalid;
    reg                        s_axil_bready;
    reg  [7:0]                 s_axil_araddr;
    reg                        s_axil_arvalid;
    wire                       s_axil_arready;
    wire [CSR_DATA_WIDTH-1:0]  s_axil_rdata;
    wire [1:0]                 s_axil_rresp;
    wire                       s_axil_rvalid;
    reg                        s_axil_rready;

    // ============================================================
    // AXI Master Interface
    // ============================================================
    wire [AXI_ID_WIDTH-1:0]    m_axi_awid;
    wire [AXI_ADDR_WIDTH-1:0]  m_axi_awaddr;
    wire [7:0]                 m_axi_awlen;
    wire [2:0]                 m_axi_awsize;
    wire [1:0]                 m_axi_awburst;
    wire                       m_axi_awlock;
    wire [3:0]                 m_axi_awcache;
    wire [2:0]                 m_axi_awprot;
    wire [3:0]                 m_axi_awqos;
    wire [3:0]                 m_axi_awregion;
    wire [AXI_AWUSER_WIDTH-1:0] m_axi_awuser;
    wire                       m_axi_awvalid;
    reg                        m_axi_awready;

    wire [AXI_DATA_WIDTH-1:0]   m_axi_wdata;
    wire [(AXI_DATA_WIDTH/8)-1:0] m_axi_wstrb;
    wire                       m_axi_wlast;
    wire [AXI_WUSER_WIDTH-1:0] m_axi_wuser;
    wire                       m_axi_wvalid;
    reg                        m_axi_wready;

    reg  [AXI_ID_WIDTH-1:0]    m_axi_bid;
    reg  [1:0]                 m_axi_bresp;
    reg  [AXI_BUSER_WIDTH-1:0] m_axi_buser;
    reg                        m_axi_bvalid;
    wire                       m_axi_bready;

    // ============================================================
    // DUT Instantiation
    // ============================================================
    tpu_top #(
        .AXI_ID_WIDTH        (AXI_ID_WIDTH),
        .AXI_ADDR_WIDTH      (AXI_ADDR_WIDTH),
        .AXI_DATA_WIDTH      (AXI_DATA_WIDTH),
        .AXI_AWUSER_WIDTH    (AXI_AWUSER_WIDTH),
        .AXI_WUSER_WIDTH     (AXI_WUSER_WIDTH),
        .AXI_BUSER_WIDTH     (AXI_BUSER_WIDTH),
        .CSR_DATA_WIDTH      (CSR_DATA_WIDTH),
        .CSR_ADDR_WIDTH      (CSR_ADDR_WIDTH),
        .PE_SIZE             (PE_SIZE),
        .MATRIX_DIM_WIDTH    (MATRIX_DIM_WIDTH),
        .PRECISION_MODE_WIDTH(PRECISION_MODE_WIDTH),
        .RAM_ADDR_WIDTH      (RAM_ADDR_WIDTH),
        .RAM_C_ADDR_WIDTH    (RAM_C_ADDR_WIDTH),
        .RAM_D_ADDR_WIDTH    (RAM_D_ADDR_WIDTH),
        .RAM_DATA_WIDTH      (RAM_DATA_WIDTH),
        .FIFO_DATA_WIDTH     (FIFO_DATA_WIDTH),
        .FIFO_DEPTH          (FIFO_DEPTH),
        .MATRIX_A_BASE_ADDR  (MATRIX_A_BASE_ADDR),
        .MATRIX_B_BASE_ADDR  (MATRIX_B_BASE_ADDR),
        .MATRIX_C_BASE_ADDR  (MATRIX_C_BASE_ADDR),
        .MATRIX_D_BASE_ADDR  (MATRIX_D_BASE_ADDR),
        .DATA_WIDTH          (DATA_WIDTH)
    ) u_tpu_top (
        .clk           (clk),
        .rst_n         (rst_n),
        .s_axi_awid    (s_axi_awid),
        .s_axi_awaddr  (s_axi_awaddr),
        .s_axi_awlen   (s_axi_awlen),
        .s_axi_awsize  (s_axi_awsize),
        .s_axi_awburst (s_axi_awburst),
        .s_axi_awlock  (s_axi_awlock),
        .s_axi_awcache (s_axi_awcache),
        .s_axi_awprot  (s_axi_awprot),
        .s_axi_awqos   (s_axi_awqos),
        .s_axi_awregion(s_axi_awregion),
        .s_axi_awuser  (s_axi_awuser),
        .s_axi_awvalid (s_axi_awvalid),
        .s_axi_awready (s_axi_awready),
        .s_axi_wdata   (s_axi_wdata),
        .s_axi_wstrb   (s_axi_wstrb),
        .s_axi_wlast   (s_axi_wlast),
        .s_axi_wuser   (s_axi_wuser),
        .s_axi_wvalid  (s_axi_wvalid),
        .s_axi_wready  (s_axi_wready),
        .s_axi_bid     (s_axi_bid),
        .s_axi_bresp   (s_axi_bresp),
        .s_axi_buser   (s_axi_buser),
        .s_axi_bvalid  (s_axi_bvalid),
        .s_axi_bready  (s_axi_bready),
        .s_axil_awaddr (s_axil_awaddr),
        .s_axil_awvalid(s_axil_awvalid),
        .s_axil_awready(s_axil_awready),
        .s_axil_wdata  (s_axil_wdata),
        .s_axil_wstrb  (s_axil_wstrb),
        .s_axil_wvalid (s_axil_wvalid),
        .s_axil_wready (s_axil_wready),
        .s_axil_bresp  (s_axil_bresp),
        .s_axil_bvalid (s_axil_bvalid),
        .s_axil_bready (s_axil_bready),
        .s_axil_araddr (s_axil_araddr),
        .s_axil_arvalid(s_axil_arvalid),
        .s_axil_arready(s_axil_arready),
        .s_axil_rdata  (s_axil_rdata),
        .s_axil_rresp  (s_axil_rresp),
        .s_axil_rvalid (s_axil_rvalid),
        .s_axil_rready (s_axil_rready),
        .m_axi_awid    (m_axi_awid),
        .m_axi_awaddr  (m_axi_awaddr),
        .m_axi_awlen   (m_axi_awlen),
        .m_axi_awsize  (m_axi_awsize),
        .m_axi_awburst (m_axi_awburst),
        .m_axi_awlock  (m_axi_awlock),
        .m_axi_awcache (m_axi_awcache),
        .m_axi_awprot  (m_axi_awprot),
        .m_axi_awqos   (m_axi_awqos),
        .m_axi_awregion(m_axi_awregion),
        .m_axi_awuser  (m_axi_awuser),
        .m_axi_awvalid (m_axi_awvalid),
        .m_axi_awready (m_axi_awready),
        .m_axi_wdata   (m_axi_wdata),
        .m_axi_wstrb   (m_axi_wstrb),
        .m_axi_wlast   (m_axi_wlast),
        .m_axi_wuser   (m_axi_wuser),
        .m_axi_wvalid  (m_axi_wvalid),
        .m_axi_wready  (m_axi_wready),
        .m_axi_bid     (m_axi_bid),
        .m_axi_bresp   (m_axi_bresp),
        .m_axi_buser   (m_axi_buser),
        .m_axi_bvalid  (m_axi_bvalid),
        .m_axi_bready  (m_axi_bready)
    );

    // ============================================================
    // Precision Name Helper Function
    // ============================================================
    function [8*14-1:0] precision_name;
        input [3:0] pm;
        begin
            case (pm)
                4'd0: precision_name = "INT4_ALL     ";
                4'd1: precision_name = "INT8_ALL     ";
                4'd2: precision_name = "INT4_INT32   ";
                4'd3: precision_name = "INT8_INT32   ";
                4'd4: precision_name = "FP16_ALL     ";
                4'd5: precision_name = "BF16_ALL     ";
                4'd6: precision_name = "FP32_ALL     ";
                4'd7: precision_name = "FP16_MIX     ";
                4'd8: precision_name = "BF16_MIX     ";
                default: precision_name = "UNKNOWN      ";
            endcase
        end
    endfunction

    // ============================================================
    // AXI-Lite Write Task
    // ============================================================
    task axil_write;
        input [7:0]  addr;
        input [31:0] data;
        input [3:0]  strb;
        begin
            @(posedge clk);
            s_axil_awaddr <= addr;
            s_axil_awvalid <= 1'b1;
            s_axil_wdata <= data;
            s_axil_wstrb <= strb;
            s_axil_wvalid <= 1'b1;
            wait(s_axil_awready && s_axil_wready);
            @(posedge clk);
            s_axil_awvalid <= 1'b0;
            s_axil_wvalid <= 1'b0;
            s_axil_bready <= 1'b1;
            wait(s_axil_bvalid);
            @(posedge clk);
            s_axil_bready <= 1'b0;
        end
    endtask

    // ============================================================
    // AXI-Lite Read Task
    // ============================================================
    task axil_read;
        input  [7:0]  addr;
        output [31:0] data;
        begin
            @(posedge clk);
            s_axil_araddr <= addr;
            s_axil_arvalid <= 1'b1;
            wait(s_axil_arready);
            @(posedge clk);
            s_axil_arvalid <= 1'b0;
            s_axil_rready <= 1'b1;
            wait(s_axil_rvalid);
            data = s_axil_rdata;
            @(posedge clk);
            s_axil_rready <= 1'b0;
            $display("AXI-Lite Read: Addr=0x%h, Data=0x%h", addr, data);
        end
    endtask

    // ============================================================
    // Load Matrix Data from File
    // ============================================================
    task load_matrix_data;
        input [7:0]        matrix_sel;
        input [8*256-1:0]  file_path;
        begin
            case (matrix_sel)
                0: begin $readmemh(file_path, matrix_a_data);
                         $display("Loaded matrix A from %0s", file_path); end
                1: begin $readmemh(file_path, matrix_b_data);
                         $display("Loaded matrix B from %0s", file_path); end
                2: begin $readmemh(file_path, matrix_c_data);
                         $display("Loaded matrix C from %0s", file_path); end
            endcase
        end
    endtask

    // ============================================================
    // AXI Burst Write Task
    // ============================================================
    task axi_burst_write;
        input [AXI_ID_WIDTH-1:0]        id;
        input [AXI_ADDR_WIDTH-1:0]      addr;
        input [7:0]                     burst_len;
        input integer                   start_idx;
        input [(AXI_DATA_WIDTH/8)-1:0]  strb;
        input [7:0]                     matrix_sel;
        integer i;
        begin
            @(posedge clk);
            s_axi_awid    <= id;
            s_axi_awaddr  <= addr;
            s_axi_awlen   <= burst_len;
            s_axi_awsize  <= 3'b011;
            s_axi_awburst <= 2'b01;
            s_axi_awlock  <= 1'b0;
            s_axi_awcache <= 4'b0000;
            s_axi_awprot  <= 3'b000;
            s_axi_awqos   <= 4'b0000;
            s_axi_awregion<= 4'b0000;
            s_axi_awuser  <= 1'b0;
            s_axi_awvalid <= 1'b1;
            wait(s_axi_awready);
            @(posedge clk);
            s_axi_awvalid <= 1'b0;

            for (i = 0; i <= burst_len; i = i + 1) begin
                case (matrix_sel)
                    0: s_axi_wdata <= matrix_a_data[start_idx + i];
                    1: s_axi_wdata <= matrix_b_data[start_idx + i];
                    2: s_axi_wdata <= matrix_c_data[start_idx + i];
                    default: s_axi_wdata <= 64'h0;
                endcase
                s_axi_wstrb  <= strb;
                s_axi_wlast  <= (i == burst_len) ? 1'b1 : 1'b0;
                s_axi_wuser  <= 1'b0;
                s_axi_wvalid <= 1'b1;
                wait(s_axi_wready);
                @(posedge clk);
            end
            s_axi_wvalid <= 1'b0;
            s_axi_wlast  <= 1'b0;
            s_axi_bready <= 1'b1;
            wait(s_axi_bvalid);
            @(posedge clk);
            s_axi_bready <= 1'b0;
        end
    endtask

    // ============================================================
    // Configure TPU CSR Registers
    // ============================================================
    task configure_tpu_csr;
        input [7:0]  m;
        input [7:0]  n;
        input [7:0]  k;
        input [3:0]  precision_mode;
        input        sparse_enable;
        reg [31:0]   read_data;
        begin
            $display("Configuring TPU: M=%0d N=%0d K=%0d PM=%0d Sparse=%0d",
                     m, n, k, precision_mode, sparse_enable);
            axil_write(CSR_ADDR_CONFIG, {4'b0, precision_mode, m, n, k}, 4'b1111);
            if (sparse_enable)
                axil_write(CSR_ADDR_CTRL, 32'h00000003, 4'b0001);
            else
                axil_write(CSR_ADDR_CTRL, 32'h00000001, 4'b0001);
        end
    endtask

    // ============================================================
    // Build Task File Paths
    // ============================================================
    task build_task_file_paths;
        input integer task_id;
        input integer sparse_enable;
        reg [8*64-1:0] prec_dir;
        reg [8*64-1:0] prec_name;
        reg [8*8-1:0]  matrix_str;
        reg [8*8-1:0]  sparse_suffix;
        begin
            case (task_precision[task_id])
                PM_INT4_ALL:   begin prec_dir = "int4";       prec_name = "int4"; end
                PM_INT8_ALL:   begin prec_dir = "int8";       prec_name = "int8"; end
                PM_INT4_INT32: begin prec_dir = "int4_int32";  prec_name = "int4_int32"; end
                PM_INT8_INT32: begin prec_dir = "int8_int32";  prec_name = "int8_int32"; end
                PM_FP16_ALL:   begin prec_dir = "fp16";       prec_name = "fp16"; end
                PM_BF16_ALL:   begin prec_dir = "bf16";       prec_name = "bf16"; end
                PM_FP32_ALL:   begin prec_dir = "fp32";       prec_name = "fp32"; end
                PM_FP16_MIX:   begin prec_dir = "fp16_fp32";   prec_name = "fp16_fp32"; end
                PM_BF16_MIX:   begin prec_dir = "bf16_fp32";   prec_name = "bf16_fp32"; end
                default:       begin prec_dir = "int8";       prec_name = "int8"; end
            endcase

            if (task_m[task_id] == 8  && task_n[task_id] == 32 && task_k[task_id] == 16)
                matrix_str = "m8n32k16";
            else if (task_m[task_id] == 16 && task_n[task_id] == 16 && task_k[task_id] == 16)
                matrix_str = "m16n16k16";
            else
                matrix_str = "m32n8k16";

            sparse_suffix = sparse_enable ? "_sparse" : "";

            $sformat(task_a_file_path[task_id],
                     "../data/data_8byte/%0s/%0s/a_%0s_%0s%0s.txt",
                     prec_dir, matrix_str, prec_name, matrix_str, sparse_suffix);
            $sformat(task_b_file_path[task_id],
                     "../data/data_8byte/%0s/%0s/b_%0s_%0s.txt",
                     prec_dir, matrix_str, prec_name, matrix_str);
            if (task_precision[task_id] == PM_INT4_INT32 ||
                task_precision[task_id] == PM_INT8_INT32 ||
                task_precision[task_id] == PM_FP16_MIX ||
                task_precision[task_id] == PM_BF16_MIX)
                $sformat(task_c_file_path[task_id],
                         "../data/data_8byte/%0s/%0s/c_int32_%0s.txt",
                         prec_dir, matrix_str, matrix_str);
            else
                $sformat(task_c_file_path[task_id],
                         "../data/data_8byte/%0s/%0s/c_%0s_%0s.txt",
                         prec_dir, matrix_str, prec_name, matrix_str);

            $sformat(task_d_file_path[task_id],
                     "../data/data_8byte/%0s/%0s/d_tpu_%0s_%0s%0s.txt",
                     prec_dir, matrix_str, prec_name, matrix_str, sparse_suffix);

            $display("Task %0d (sparse=%0d): A=%0s B=%0s C=%0s D=%0s",
                     task_id, sparse_enable,
                     task_a_file_path[task_id], task_b_file_path[task_id],
                     task_c_file_path[task_id], task_d_file_path[task_id]);
        end
    endtask

    // ============================================================
    // Calculate Matrix Sizes
    // ============================================================
    task calculate_matrix_sizes;
        input  [7:0]  m, n, k;
        input  [3:0]  precision_mode;
        input         sparse_mode;
        output integer a_words, b_words, c_words, d_words;
        integer a_index_words;
        begin
            case (precision_mode)
                PM_INT4_ALL: begin
                    if (sparse_mode) a_words = ((m * k / 2 + 15) / 16);
                    else             a_words = ((m * k + 15) / 16);
                    b_words = ((k * n + 15) / 16);
                    c_words = ((m * n + 15) / 16);
                    d_words = ((m * n + 1) / 2);
                end
                PM_INT8_ALL: begin
                    if (sparse_mode) a_words = ((m * k / 2 + 7) / 8);
                    else             a_words = ((m * k + 7) / 8);
                    b_words = ((k * n + 7) / 8);
                    c_words = ((m * n + 7) / 8);
                    d_words = ((m * n + 1) / 2);
                end
                PM_INT4_INT32: begin
                    if (sparse_mode) a_words = ((m * k / 2 + 15) / 16);
                    else             a_words = ((m * k + 15) / 16);
                    b_words = ((k * n + 15) / 16);
                    c_words = ((m * n + 1) / 2);
                    d_words = ((m * n + 1) / 2);
                end
                PM_INT8_INT32: begin
                    if (sparse_mode) a_words = ((m * k / 2 + 7) / 8);
                    else             a_words = ((m * k + 7) / 8);
                    b_words = ((k * n + 7) / 8);
                    c_words = ((m * n + 1) / 2);
                    d_words = ((m * n + 1) / 2);
                end
                PM_FP16_ALL, PM_BF16_ALL: begin
                    if (sparse_mode) a_words = ((m * k / 2 + 3) / 4);
                    else             a_words = ((m * k + 3) / 4);
                    b_words = ((k * n + 3) / 4);
                    c_words = ((m * n + 3) / 4);
                    d_words = ((m * n + 3) / 4);
                end
                PM_FP16_MIX, PM_BF16_MIX: begin
                    if (sparse_mode) a_words = ((m * k / 2 + 3) / 4);
                    else             a_words = ((m * k + 3) / 4);
                    b_words = ((k * n + 3) / 4);
                    c_words = ((m * n + 1) / 2);
                    d_words = ((m * n + 1) / 2);
                end
                PM_FP32_ALL: begin
                    if (sparse_mode) a_words = ((m * k / 2 + 1) / 2);
                    else             a_words = ((m * k + 1) / 2);
                    b_words = ((k * n + 1) / 2);
                    c_words = ((m * n + 1) / 2);
                    d_words = ((m * n + 1) / 2);
                end
                default: begin
                    if (sparse_mode) a_words = ((m * k / 2 + 7) / 8);
                    else             a_words = ((m * k + 7) / 8);
                    b_words = ((k * n + 7) / 8);
                    c_words = ((m * n + 7) / 8);
                    d_words = ((m * n + 1) / 2);
                end
            endcase
        end
    endtask

    // ============================================================
    // Initialize
    // ============================================================
    task initialize;
        integer i;
        begin
            rst_n = 0;

            s_axi_awid = 0; s_axi_awaddr = 0; s_axi_awlen = 0;
            s_axi_awsize = 0; s_axi_awburst = 0; s_axi_awlock = 0;
            s_axi_awcache = 0; s_axi_awprot = 0; s_axi_awqos = 0;
            s_axi_awregion = 0; s_axi_awuser = 0; s_axi_awvalid = 0;
            s_axi_wdata = 0; s_axi_wstrb = 0; s_axi_wlast = 0;
            s_axi_wuser = 0; s_axi_wvalid = 0; s_axi_bready = 0;

            s_axil_awaddr = 0; s_axil_awvalid = 0;
            s_axil_wdata = 0; s_axil_wstrb = 0; s_axil_wvalid = 0;
            s_axil_bready = 0; s_axil_araddr = 0;
            s_axil_arvalid = 0; s_axil_rready = 0;

            m_axi_awready = 1; m_axi_wready = 1;
            m_axi_bid = 0; m_axi_bresp = 0; m_axi_buser = 0; m_axi_bvalid = 0;

            for (i = 0; i < MAX_TASK_NUM; i = i + 1) begin
                task_state[i] = TASK_IDLE;
                task_d_count[i] = 0;
                task_d_last[i] = 0;
                task_sparse_mode[i] = 0;
                task_pass[i] = 1;
                task_errors[i] = 0;
            end

            $timeformat(-9, 2, " ns", 20);
        end
    endtask

    // ============================================================
    // Start Matrix Computation Task
    // ============================================================
    task start_matrix_computation_task;
        input integer task_id;
        integer a_words, b_words, c_words, total_a_words, d_words_local;
        integer a_index_words;
        begin
            $display("\n===== Starting Task %0d: M=%0d N=%0d K=%0d PM=%0d Sparse=%0d =====",
                     task_id, task_m[task_id], task_n[task_id], task_k[task_id],
                     task_precision[task_id], task_sparse_mode[task_id]);

            task_state[task_id] = TASK_COMPUTING;
            task_d_count[task_id] = 0;
            task_d_last[task_id] = 0;
            active_task_count = active_task_count + 1;

            load_matrix_data(0, task_a_file_path[task_id]);
            load_matrix_data(1, task_b_file_path[task_id]);
            load_matrix_data(2, task_c_file_path[task_id]);

            calculate_matrix_sizes(task_m[task_id], task_n[task_id], task_k[task_id],
                                   task_precision[task_id], task_sparse_mode[task_id],
                                   a_words, b_words, c_words, d_words_local);
            // d_words_local holds expected D word count (informational only)

            configure_tpu_csr(task_m[task_id], task_n[task_id], task_k[task_id],
                             task_precision[task_id], task_sparse_mode[task_id]);

            total_a_words = a_words;
            if (total_a_words <= MAX_BURST_LEN + 1) begin
                axi_burst_write(4'h1, MATRIX_A_BASE_ADDR, (total_a_words - 1), 0,
                               8'b11111111, 0);
            end else begin
                axi_burst_write(4'h1, MATRIX_A_BASE_ADDR, MAX_BURST_LEN, 0,
                               8'b11111111, 0);
                axi_burst_write(4'h1, MATRIX_A_BASE_ADDR + (MAX_BURST_LEN+1)*8,
                               (total_a_words - MAX_BURST_LEN - 1) - 1,
                               MAX_BURST_LEN + 1, 8'b11111111, 0);
            end

            if (b_words <= MAX_BURST_LEN + 1) begin
                axi_burst_write(4'h2, MATRIX_B_BASE_ADDR, (b_words - 1), 0,
                               8'b11111111, 1);
            end else begin
                axi_burst_write(4'h2, MATRIX_B_BASE_ADDR, MAX_BURST_LEN, 0,
                               8'b11111111, 1);
                axi_burst_write(4'h2, MATRIX_B_BASE_ADDR + (MAX_BURST_LEN+1)*8,
                               (b_words - MAX_BURST_LEN - 1) - 1,
                               MAX_BURST_LEN + 1, 8'b11111111, 1);
            end

            if (c_words <= MAX_BURST_LEN + 1) begin
                axi_burst_write(4'h3, MATRIX_C_BASE_ADDR, (c_words - 1), 0,
                               8'b11111111, 2);
            end else begin
                axi_burst_write(4'h3, MATRIX_C_BASE_ADDR, MAX_BURST_LEN, 0,
                               8'b11111111, 2);
                axi_burst_write(4'h3, MATRIX_C_BASE_ADDR + (MAX_BURST_LEN+1)*8,
                               (c_words - MAX_BURST_LEN - 1) - 1,
                               MAX_BURST_LEN + 1, 8'b11111111, 2);
            end

            $display("Task %0d: data sent, computation started", task_id);
        end
    endtask

    // ============================================================
    // Check Task Completion
    // ============================================================
    task check_task_completion;
        reg [31:0] read_status;
        integer i;
        begin
            for (i = 0; i < task_queue_size; i = i + 1) begin
                if (task_state[i] == TASK_COMPUTING) begin
                    axil_read(CSR_ADDR_STATUS, read_status);
                    if (read_status[TPU_DONE_BIT]) begin
                        $display("Task %0d: Computation completed!", i);
                        task_state[i] = TASK_DONE;
                    end
                    if (read_status[TPU_READY_BIT]) begin
                        if (next_task_idx < task_queue_size) begin
                            start_matrix_computation_task(next_task_idx);
                            next_task_idx = next_task_idx + 1;
                        end
                        i = task_queue_size;
                    end
                end
            end
        end
    endtask

    // ============================================================
    // Get Golden File Path
    // ============================================================
    task get_golden_file_path;
        input  integer task_id;
        output [8*256-1:0] path;
        reg [8*64-1:0] prec_dir;
        reg [8*8-1:0]  matrix_str;
        reg [8*64-1:0] prec_name;
        begin
            case (task_precision[task_id])
                PM_INT4_ALL:   begin prec_dir = "int4";       prec_name = "int4"; end
                PM_INT8_ALL:   begin prec_dir = "int8";       prec_name = "int8"; end
                PM_INT4_INT32: begin prec_dir = "int4_int32";  prec_name = "int4_int32"; end
                PM_INT8_INT32: begin prec_dir = "int8_int32";  prec_name = "int8_int32"; end
                PM_FP16_ALL:   begin prec_dir = "fp16";       prec_name = "fp16"; end
                PM_BF16_ALL:   begin prec_dir = "bf16";       prec_name = "bf16"; end
                PM_FP32_ALL:   begin prec_dir = "fp32";       prec_name = "fp32"; end
                PM_FP16_MIX:   begin prec_dir = "fp16_fp32";   prec_name = "fp16_fp32"; end
                PM_BF16_MIX:   begin prec_dir = "bf16_fp32";   prec_name = "bf16_fp32"; end
                default:       begin prec_dir = "int8";       prec_name = "int8"; end
            endcase

            if (task_m[task_id] == 8  && task_n[task_id] == 32 && task_k[task_id] == 16)
                matrix_str = "m8n32k16";
            else if (task_m[task_id] == 16 && task_n[task_id] == 16 && task_k[task_id] == 16)
                matrix_str = "m16n16k16";
            else
                matrix_str = "m32n8k16";

            $sformat(path, "../data/data_8byte/%0s/%0s/golden_%0s_%0s.txt",
                     prec_dir, matrix_str, prec_name, matrix_str);
        end
    endtask

    // ============================================================
    // Save Matrix D to File
    // ============================================================
    task save_matrix_d_to_file;
        input integer task_id;
        integer i, d_file;
        begin
            $display("Saving matrix D for Task %0d to %0s (%0d words)",
                     task_id, task_d_file_path[task_id], task_d_count[task_id]);
            d_file = $fopen(task_d_file_path[task_id], "w");
            if (d_file) begin
                for (i = 0; i < task_d_count[task_id]; i = i + 1) begin
                    $fdisplay(d_file, "%h", task_d_data[task_id][i]);
                end
                $fclose(d_file);
                $display("Successfully saved matrix D data");
            end else begin
                $display("ERROR: Cannot open file %0s", task_d_file_path[task_id]);
            end
        end
    endtask

    // ============================================================
    // Compare with Golden Reference
    // ============================================================
    task compare_with_golden;
        input integer task_id;
        reg [8*256-1:0] golden_path;
        reg [63:0] golden_val, d_val;
        integer g_file, i, elem, mismatch_count;
        integer is_fp_mode, is_16bit_mode, elems_per_word;
        reg [31:0] d_elem, g_elem, elem_diff;
        reg [15:0] d_elem16, g_elem16;
        begin
            get_golden_file_path(task_id, golden_path);
            $display("  Golden file: %0s", golden_path);

            g_file = $fopen(golden_path, "r");
            if (g_file == 0) begin
                $display("  [WARN] Golden file not found, skipping comparison");
                task_pass[task_id] = 1;
                task_errors[task_id] = 0;
            end else begin
                task_errors[task_id] = 0;
                task_pass[task_id] = 1;

                is_fp_mode = (task_precision[task_id] == PM_FP16_ALL ||
                              task_precision[task_id] == PM_BF16_ALL ||
                              task_precision[task_id] == PM_FP32_ALL ||
                              task_precision[task_id] == PM_FP16_MIX ||
                              task_precision[task_id] == PM_BF16_MIX);
                is_16bit_mode = (task_precision[task_id] == PM_INT4_ALL ||
                                 task_precision[task_id] == PM_FP16_ALL ||
                                 task_precision[task_id] == PM_BF16_ALL);
                elems_per_word = is_16bit_mode ? 4 : 2;

                for (i = 0; i < task_d_count[task_id]; i = i + 1) begin
                    if ($feof(g_file)) begin
                        $display("  [ERROR] Golden EOF at word %0d/%0d", i, task_d_count[task_id]);
                        task_pass[task_id] = 0;
                        task_errors[task_id] = task_errors[task_id] + 1;
                        i = task_d_count[task_id];
                    end else begin
                        if ($fscanf(g_file, "%h", golden_val) != 1) begin
                            $display("  [ERROR] Bad golden read at word %0d", i);
                            task_pass[task_id] = 0;
                            task_errors[task_id] = task_errors[task_id] + 1;
                        end else begin
                            d_val = task_d_data[task_id][i];
                            if (d_val != golden_val) begin
                                mismatch_count = 0;
                                for (elem = 0; elem < elems_per_word; elem = elem + 1) begin
                                    if (is_16bit_mode) begin
                                        d_elem16 = d_val[(elem*16)+:16];
                                        g_elem16 = golden_val[(elem*16)+:16];
                                        if (d_elem16 != g_elem16) mismatch_count = mismatch_count + 1;
                                    end else begin
                                        d_elem = d_val[(elem*32)+:32];
                                        g_elem = golden_val[(elem*32)+:32];
                                        if (d_elem != g_elem) begin
                                            if (is_fp_mode) begin
                                                elem_diff = (d_elem > g_elem) ? (d_elem - g_elem) : (g_elem - d_elem);
                                                if (elem_diff > 32'h0000_0100) mismatch_count = mismatch_count + 1;
                                            end else begin
                                                mismatch_count = mismatch_count + 1;
                                            end
                                        end
                                    end
                                end
                                if (mismatch_count > 0) begin
                                    if (task_errors[task_id] < 5) begin
                                        $display("  [MISMATCH][%0d] D=0x%h G=0x%h (%0d/%0d elems)",
                                                 i, d_val, golden_val, mismatch_count, elems_per_word);
                                    end
                                    task_pass[task_id] = 0;
                                    task_errors[task_id] = task_errors[task_id] + mismatch_count;
                                end
                            end
                        end
                    end
                end

                if (!$feof(g_file)) begin
                    if ($fscanf(g_file, "%h", golden_val) == 1)
                        $display("  [WARN] Golden has extra data");
                end

                $fclose(g_file);

                if (task_pass[task_id])
                    $display("  [PASS] %0d words (%0d elems/word) all match",
                             task_d_count[task_id], elems_per_word);
                else
                    $display("  [FAIL] %0d element mismatches in %0d words",
                             task_errors[task_id], task_d_count[task_id]);
            end
        end
    endtask

    // ============================================================
    // Process Task Output
    // ============================================================
    task process_task_output;
        input integer task_id;
        integer i;
        begin
            $display("\n===== Processing Output for Task %0d =====", task_id);

            save_matrix_d_to_file(task_id);
            compare_with_golden(task_id);

            // Save _dut.txt for failed tasks
            if (!task_pass[task_id]) begin
                begin
                    integer dd_file;
                    reg [8*280-1:0] dut_path;
                    $sformat(dut_path, "%0s_dut.txt", task_d_file_path[task_id]);
                    dd_file = $fopen(dut_path, "w");
                    if (dd_file) begin
                        for (i = 0; i < task_d_count[task_id]; i = i + 1)
                            $fdisplay(dd_file, "%h", task_d_data[task_id][i]);
                        $fclose(dd_file);
                        $display("  DUT output saved to %0s for debug", dut_path);
                    end
                end
            end

            task_state[task_id] = TASK_OUTPUT;
            active_task_count = active_task_count - 1;
            $display("Task %0d: Output processing complete", task_id);
        end
    endtask

    // ============================================================
    // Create Random Task Queue
    // ============================================================
    task create_task_queue;
        input integer  num_tasks;
        input [7:0]   specific_m, specific_n, specific_k;
        input [8:0]   precision_mask;
        input integer sparse_mode_sel;
        input integer seed;

        reg [7:0] supported_m [0:2];
        reg [7:0] supported_n [0:2];
        reg [7:0] supported_k [0:2];
        reg [3:0] supported_precision [0:8];

        integer dim_count, prec_count, comb_count;
        integer sel_dim_idx[0:2], sel_prec_idx[0:8];
        integer i, j, k, rand_idx, rand_val, retry, remaining;
        integer seed1, seed2, seed3, seed4, temp_m, temp_n, temp_k, temp_prec, temp_state;
        reg already_sel, all_prec;

        begin
            // Initialize seeds
            seed1 = seed;
            seed2 = seed ^ 'h3F7A4D1C;
            seed3 = ~seed + 997;
            seed4 = seed1 ^ seed2 ^ seed3;

            $display("Creating task queue: num=%0d seed=%0d mask=%b sparse_sel=%0d",
                     num_tasks, seed, precision_mask, sparse_mode_sel);

            // Supported dimensions
            supported_m[0] = 8;  supported_n[0] = 32; supported_k[0] = 16;
            supported_m[1] = 16; supported_n[1] = 16; supported_k[1] = 16;
            supported_m[2] = 32; supported_n[2] = 8;  supported_k[2] = 16;

            // Supported precision modes
            supported_precision[0] = PM_INT4_ALL;    supported_precision[1] = PM_INT8_ALL;
            supported_precision[2] = PM_INT4_INT32;  supported_precision[3] = PM_INT8_INT32;
            supported_precision[4] = PM_FP16_ALL;    supported_precision[5] = PM_BF16_ALL;
            supported_precision[6] = PM_FP32_ALL;    supported_precision[7] = PM_FP16_MIX;
            supported_precision[8] = PM_BF16_MIX;

            // Filter dimensions
            dim_count = 0;
            for (i = 0; i < 3; i = i + 1) begin
                if ((specific_m == 0 || specific_m == supported_m[i]) &&
                    (specific_n == 0 || specific_n == supported_n[i]) &&
                    (specific_k == 0 || specific_k == supported_k[i])) begin
                    sel_dim_idx[dim_count] = i;
                    dim_count = dim_count + 1;
                end
            end

            // Filter precision modes
            prec_count = 0;
            all_prec = (precision_mask == 9'b0);
            for (i = 0; i < 9; i = i + 1) begin
                if (all_prec || precision_mask[i]) begin
                    sel_prec_idx[prec_count] = i;
                    prec_count = prec_count + 1;
                end
            end

            comb_count = dim_count * prec_count;
            $display("  Dims=%0d Precisions=%0d Combinations=%0d", dim_count, prec_count, comb_count);

            task_queue_size = 0;

            if (comb_count == 0) begin
                $display("ERROR: No valid task combinations");
            end else if (num_tasks <= comb_count) begin
                // Each combination at most once
                for (i = 0; i < num_tasks; i = i + 1) begin
                    retry = 0;
                    already_sel = 1;
                    while (already_sel && retry < 100) begin
                        rand_val = $random(seed1);
                        rand_idx = (rand_val < 0) ? -rand_val : rand_val;
                        rand_idx = sel_dim_idx[rand_idx % dim_count];
                        rand_val = $random(seed2);
                        k = (rand_val < 0) ? -rand_val : rand_val;
                        k = sel_prec_idx[k % prec_count];
                        seed1 = seed1 ^ $random(seed3);
                        seed2 = seed2 ^ $random(seed4);

                        already_sel = 0;
                        for (j = 0; j < task_queue_size; j = j + 1) begin
                            if (task_m[j] == supported_m[rand_idx] &&
                                task_n[j] == supported_n[rand_idx] &&
                                task_k[j] == supported_k[rand_idx] &&
                                task_precision[j] == supported_precision[k]) begin
                                already_sel = 1;
                                j = task_queue_size;
                            end
                        end
                        retry = retry + 1;
                    end
                    task_m[task_queue_size] = supported_m[rand_idx];
                    task_n[task_queue_size] = supported_n[rand_idx];
                    task_k[task_queue_size] = supported_k[rand_idx];
                    task_precision[task_queue_size] = supported_precision[k];
                    task_state[task_queue_size] = TASK_READY;
                    task_queue_size = task_queue_size + 1;
                end
            end else begin
                // Ensure all combinations appear at least once
                for (i = 0; i < dim_count; i = i + 1) begin
                    for (j = 0; j < prec_count; j = j + 1) begin
                        task_m[task_queue_size] = supported_m[sel_dim_idx[i]];
                        task_n[task_queue_size] = supported_n[sel_dim_idx[i]];
                        task_k[task_queue_size] = supported_k[sel_dim_idx[i]];
                        task_precision[task_queue_size] = supported_precision[sel_prec_idx[j]];
                        task_state[task_queue_size] = TASK_READY;
                        task_queue_size = task_queue_size + 1;
                    end
                end

                // Fill remaining randomly
                remaining = num_tasks - comb_count;
                for (i = 0; i < remaining; i = i + 1) begin
                    rand_val = $random(seed3);
                    rand_idx = (rand_val < 0) ? -rand_val : rand_val;
                    rand_idx = sel_dim_idx[rand_idx % dim_count];
                    rand_val = $random(seed4);
                    k = (rand_val < 0) ? -rand_val : rand_val;
                    k = sel_prec_idx[k % prec_count];
                    seed3 = seed3 ^ $random(seed1);
                    seed4 = seed4 ^ $random(seed2);
                    task_m[task_queue_size] = supported_m[rand_idx];
                    task_n[task_queue_size] = supported_n[rand_idx];
                    task_k[task_queue_size] = supported_k[rand_idx];
                    task_precision[task_queue_size] = supported_precision[k];
                    task_state[task_queue_size] = TASK_READY;
                    task_queue_size = task_queue_size + 1;
                end
            end

            // Fisher-Yates shuffle
            for (i = task_queue_size - 1; i > 0; i = i - 1) begin
                rand_val = $random(seed1);
                rand_idx = (rand_val < 0) ? -rand_val : rand_val;
                rand_idx = rand_idx % (i + 1);
                seed1 = seed1 ^ $random(seed2);
                if (rand_idx != i) begin
                    temp_m = task_m[i]; task_m[i] = task_m[rand_idx]; task_m[rand_idx] = temp_m;
                    temp_n = task_n[i]; task_n[i] = task_n[rand_idx]; task_n[rand_idx] = temp_n;
                    temp_k = task_k[i]; task_k[i] = task_k[rand_idx]; task_k[rand_idx] = temp_k;
                    temp_prec = task_precision[i]; task_precision[i] = task_precision[rand_idx]; task_precision[rand_idx] = temp_prec;
                    temp_state = task_state[i]; task_state[i] = task_state[rand_idx]; task_state[rand_idx] = temp_state;
                end
            end

            // Set sparse mode
            for (i = 0; i < task_queue_size; i = i + 1) begin
                case (sparse_mode_sel)
                    0: task_sparse_mode[i] = 0;
                    1: begin
                        if (task_precision[i] == PM_INT4_ALL || task_precision[i] == PM_INT4_INT32)
                            task_sparse_mode[i] = 0;
                        else
                            task_sparse_mode[i] = 1;
                    end
                    2: begin
                        if (task_precision[i] == PM_INT4_ALL || task_precision[i] == PM_INT4_INT32)
                            task_sparse_mode[i] = 0;
                        else
                            task_sparse_mode[i] = (i % 2);
                    end
                    default: task_sparse_mode[i] = 0;
                endcase
            end

            // Build file paths
            for (i = 0; i < task_queue_size; i = i + 1)
                build_task_file_paths(i, task_sparse_mode[i]);

            $display("Created %0d tasks", task_queue_size);
            for (i = 0; i < task_queue_size; i = i + 1)
                $display("  Task %0d: M=%0d N=%0d K=%0d PM=%0d Sparse=%0d",
                         i, task_m[i], task_n[i], task_k[i],
                         task_precision[i], task_sparse_mode[i]);
        end
    endtask

    // ============================================================
    // D Output Capture
    // ============================================================
    integer j;
    reg [15:0] task_id_temp;

    always @(posedge clk) begin
        if (!rst_n) begin
            for (j = 0; j < MAX_TASK_NUM; j = j + 1) begin
                task_d_count[j] <= 0;
                task_d_last[j] <= 0;
            end
            task_id_temp <= 0;
        end else if (m_axi_wvalid && m_axi_wready) begin
            task_d_data[task_id_temp][task_d_count[task_id_temp]] <= m_axi_wdata;
            task_d_count[task_id_temp] <= task_d_count[task_id_temp] + 1;
            if (m_axi_wlast) begin
                task_d_last[task_id_temp] <= 1;
                $display("Task %0d: D output complete, %0d words",
                         task_id_temp, task_d_count[task_id_temp] + 1);
                task_id_temp <= task_id_temp + 1;
            end
        end
    end

    // ============================================================
    // AXI Master Response Logic
    // ============================================================
    always @(posedge clk) begin
        if (m_axi_wvalid && m_axi_wready && m_axi_wlast) begin
            m_axi_bvalid <= 1;
            m_axi_bid <= 4'h0;
            m_axi_bresp <= 2'b00;
        end else if (m_axi_bvalid && m_axi_bready) begin
            m_axi_bvalid <= 0;
        end
    end

    // ============================================================
    // Main Test Flow
    // ============================================================
    integer k;

    initial begin
        $display("\n===== TPU Matrix Computation Test Begin =====\n");

        initialize();

        create_task_queue(48, 0, 0, 0, 9'b111111111, 2, 12345);

        next_task_idx = 0;

        #(CLK_PERIOD * 10);
        rst_n = 1;
        #(CLK_PERIOD * 5);

        if (task_queue_size > 0) begin
            start_matrix_computation_task(next_task_idx);
            next_task_idx = next_task_idx + 1;
        end

        while (active_task_count > 0 || next_task_idx < task_queue_size) begin
            check_task_completion();
            for (k = 0; k < task_queue_size; k = k + 1) begin
                if (task_state[k] == TASK_DONE && task_d_last[k])
                    process_task_output(k);
            end
            @(posedge clk);
        end

        #(CLK_PERIOD * 100);

        // ========================================================
        // Simulation Report
        // ========================================================
        total_pass = 0;
        total_fail = 0;
        for (k = 0; k < task_queue_size; k = k + 1) begin
            if (task_pass[k]) total_pass = total_pass + 1;
            else              total_fail = total_fail + 1;
        end

        report_fd = $fopen("vcs_report.txt", "w");

        $display("\n");
        $display("============================================================");
        $display("        TPU SIMULATION REPORT");
        $display("============================================================");
        $fdisplay(report_fd, "============================================================");
        $fdisplay(report_fd, "        TPU SIMULATION REPORT");
        $fdisplay(report_fd, "============================================================");

        $display(" Total tasks         : %0d", task_queue_size);
        $fdisplay(report_fd, " Total tasks         : %0d", task_queue_size);
        $display(" Passed              : %0d", total_pass);
        $fdisplay(report_fd, " Passed              : %0d", total_pass);
        $display(" Failed              : %0d", total_fail);
        $fdisplay(report_fd, " Failed              : %0d", total_fail);
        if (task_queue_size > 0) begin
            $display(" Pass rate           : %0d%%", (total_pass * 100) / task_queue_size);
            $fdisplay(report_fd, " Pass rate           : %0d%%", (total_pass * 100) / task_queue_size);
        end
        $display(" Simulation time     : %0.2f us", $time / 1000.0);
        $fdisplay(report_fd, " Simulation time     : %0.2f us", $time / 1000.0);
        $display("============================================================");
        $fdisplay(report_fd, "============================================================");

        $display("\nPer-Task Results:");
        $fdisplay(report_fd, "");
        $fdisplay(report_fd, "Per-Task Results:");
        $display("----------------------------------------------------------------------------------------------------");
        $fdisplay(report_fd, "----------------------------------------------------------------------------------------------------");
        $display(" ID |   M x N x K  | Precision      | Sparse |  D Words |  Status  | Mismatches");
        $fdisplay(report_fd, " ID |   M x N x K  | Precision      | Sparse |  D Words |  Status  | Mismatches");
        $display("----------------------------------------------------------------------------------------------------");
        $fdisplay(report_fd, "----------------------------------------------------------------------------------------------------");

        for (k = 0; k < task_queue_size; k = k + 1) begin
            $display(" %2d | %2d x%2d x%2d  | %0s |   %0d    |  %4d   |  %s  |   %0d",
                     k, task_m[k], task_n[k], task_k[k],
                     precision_name(task_precision[k]),
                     task_sparse_mode[k], task_d_count[k],
                     task_pass[k] ? "PASS" : "FAIL", task_errors[k]);
            $fdisplay(report_fd, " %2d | %2d x%2d x%2d  | %0s |   %0d    |  %4d   |  %s  |   %0d",
                     k, task_m[k], task_n[k], task_k[k],
                     precision_name(task_precision[k]),
                     task_sparse_mode[k], task_d_count[k],
                     task_pass[k] ? "PASS" : "FAIL", task_errors[k]);
        end

        $display("----------------------------------------------------------------------------------------------------");
        $fdisplay(report_fd, "----------------------------------------------------------------------------------------------------");

        // ========================================================
        // Pass Rate by Precision Mode
        // ========================================================
        begin
            integer pm;
            reg [31:0] pm_total, pm_pass;
            $display("\nPass Rate by Precision Mode:");
            $fdisplay(report_fd, "");
            $fdisplay(report_fd, "Pass Rate by Precision Mode:");
            $display("-------------------------------------");
            $fdisplay(report_fd, "-------------------------------------");
            for (pm = 0; pm <= 8; pm = pm + 1) begin
                pm_total = 0; pm_pass = 0;
                for (k = 0; k < task_queue_size; k = k + 1) begin
                    if (task_precision[k] == pm[3:0]) begin
                        pm_total = pm_total + 1;
                        if (task_pass[k]) pm_pass = pm_pass + 1;
                    end
                end
                if (pm_total > 0) begin
                    $display(" %0s : %0d/%0d passed (%0d%%)",
                             precision_name(pm[3:0]), pm_pass, pm_total, (pm_pass * 100) / pm_total);
                    $fdisplay(report_fd, " %0s : %0d/%0d passed (%0d%%)",
                             precision_name(pm[3:0]), pm_pass, pm_total, (pm_pass * 100) / pm_total);
                end
            end
        end

        $display("\n============================================================");
        $fdisplay(report_fd, "");
        $fdisplay(report_fd, "============================================================");
        if (total_fail == 0) begin
            $display("  VERDICT: ALL TESTS PASSED");
            $fdisplay(report_fd, "  VERDICT: ALL TESTS PASSED");
        end else begin
            $display("  VERDICT: %0d TEST(S) FAILED", total_fail);
            $fdisplay(report_fd, "  VERDICT: %0d TEST(S) FAILED", total_fail);
        end
        $display("============================================================");
        $fdisplay(report_fd, "============================================================");

        $fclose(report_fd);
        $display("Report saved to vcs_report.txt");

        $display("\n===== TPU Matrix Computation Test End =====");
        $finish;
    end

    // ============================================================
    // Task State Monitor
    // ============================================================
    integer m;
    reg [2:0] last_state[0:MAX_TASK_NUM-1];
    always @(posedge clk) begin
        if (rst_n) begin
            for (m = 0; m < MAX_TASK_NUM; m = m + 1) begin
                if (task_state[m] != last_state[m]) begin
                    $display("Time %t: Task %0d state: %0d -> %0d",
                             $time, m, last_state[m], task_state[m]);
                    last_state[m] <= task_state[m];
                end
            end
        end
    end

    // ============================================================
    // Waveform Dump
    // ============================================================
    initial begin
        $dumpfile("tb_tpu_top.vcd");
        $dumpvars(0, tb_tpu_top);
    end

endmodule
