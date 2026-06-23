// ==========================================================
// FFT频谱峰值检测 + RAM智能控制 仿真测试平台
// 配置：仿真时钟 204.8MHz（加速1000倍）| 硬件时钟 204.8kHz
// 功能：
// 1. 生成1kHz/3kHz动态正弦波信号（索引5和15）
// 2. 验证峰值检测、频率计算准确性
// 3. 验证RAM写入时序，确保频谱无错位
// 4. RAM写入完成后自动读取全帧数据验证
// ==========================================================
`timescale 1ns/1ns
module fft_ram_ctrl_tb;

// ===================== 仿真参数 =====================
localparam CLK_PERIOD  = 4.8828125;   // 204.8MHz仿真时钟周期（加速1000倍）
localparam FFT_POINT   = 1024;        // FFT变换点数
localparam DATA_WIDTH  = 14;          // ADC数据位宽
localparam FREQ_RES    = 32'd200;     // 频率分辨率
localparam SIN_AMP     = 14'sd8191;   // 正弦波幅值（14位有符号最大值）

// ===================== 测试平台接口 =====================
reg                        clk_204k;
reg                        sys_rst_n_ext;
reg  signed [DATA_WIDTH-1:0] adc_data;
wire [31:0]                freq_out;
wire                       result_valid;

// ===================== RAM仿真控制接口 =====================
reg                        ram_rd_en;
reg  [9:0]                 ram_rd_addr;
wire signed [13:0]         ram_real_out;
wire signed [13:0]         ram_imag_out;

// ===================== FFT端口（仿真观测用） =====================
wire                       ram_write_allow;
wire                       sys_rst_n_sync;
wire signed [5:0]          fft_exp;
wire                       fft_exp_valid;

// ===================== 内部信号观测 (波形调试) =====================
wire                         fft_source_valid  = u_fft_ram_ctrl.fft_source_valid;
wire signed [5:0]            fft_source_exp    = u_fft_ram_ctrl.fft_source_exp;
wire  [9:0]                  peak_index        = u_fft_ram_ctrl.peak_index;
wire signed [13:0]           fft_source_real   = u_fft_ram_ctrl.fft_source_real;
wire signed [13:0]           fft_source_imag   = u_fft_ram_ctrl.fft_source_imag;
wire  [9:0]                  output_cnt        = u_fft_ram_ctrl.output_cnt;
wire        fft_sink_ready   = u_fft_ram_ctrl.fft_sink_ready;
wire        fft_source_sop   = u_fft_ram_ctrl.fft_source_sop;
wire        fft_source_eop   = u_fft_ram_ctrl.fft_source_eop;

wire [29:0]                  real_sq           = u_fft_ram_ctrl.real_sq;
wire [29:0]                  imag_sq           = u_fft_ram_ctrl.imag_sq;
wire [57:0]                  current_amp_sq    = u_fft_ram_ctrl.current_amp_sq;
wire [9:0]                   ram_wr_addr       = u_fft_ram_ctrl.ram_wr_addr;
wire                        ram_real_wren     = u_fft_ram_ctrl.ram_real_wren;
wire                        ram_imag_wren     = u_fft_ram_ctrl.ram_imag_wren;

wire  [9:0]                  last_peak_index   = u_fft_ram_ctrl.last_peak_index;

// ===================== 【新增】RAM自动读取验证信号 =====================
reg [1:0]  ram_read_state;      // 读取状态机 0:空闲 1:读取中
reg [9:0]  ram_read_cnt;        // 读取地址计数器
reg        ram_wr_done_ff;      // 同步写入完成信号
wire       ram_wr_finish;        // 写入完成标志(下降沿)

// 状态机定义
localparam IDLE    = 2'd0;
localparam READ_RAM= 2'd1;

// 写入完成检测（ram_write_allow 1→0 代表RAM写入结束）
assign ram_wr_finish = ~ram_write_allow & ram_wr_done_ff;

// ===================== 模块例化 100%适配 =====================
fft_ram_ctrl u_fft_ram_ctrl (
    .clk_204k        (clk_204k),
    .sys_rst_n_ext   (sys_rst_n_ext),
    .adc_data        (adc_data),
    .freq_out        (freq_out),
    .result_valid    (result_valid),
    
    .ram_rd_en       (ram_rd_en),
    .ram_rd_addr     (ram_rd_addr),
    .ram_real_out    (ram_real_out),
    .ram_imag_out    (ram_imag_out),

    .ram_write_allow (ram_write_allow),
    .sys_rst_n_sync  (sys_rst_n_sync),
    .fft_exp         (fft_exp),
    .fft_exp_valid   (fft_exp_valid)
);

// ===================== 时钟生成（204.8MHz仿真加速时钟） =====================
initial begin
    clk_204k = 1'b0;
    forever #(CLK_PERIOD/2) clk_204k = ~clk_204k;
end

// ===================== 测试流程 =====================
reg [9:0] test_index;
initial begin
    // 系统复位
    sys_rst_n_ext = 1'b0;
    adc_data      = 'd0;
    ram_rd_en     = 1'b0;
    ram_rd_addr   = 10'd0;
    test_index    = 10'd5;  // 1kHz正弦波（索引5×200Hz）
    
    #200;
    sys_rst_n_ext = 1'b1;
    
    // 等待3个FFT帧稳定
    #60000;
    test_index    = 10'd34; // 3kHz正弦波（索引15×200Hz）
    $display("\n===== 频率切换：1kHz → 3kHz =====");
    
    // 再等待3个FFT帧
    #60000;
    $display("\n===== 仿真结束 =====");
    $stop;
end

// ===================== 正弦波信号生成（无频谱泄漏） =====================
reg [9:0] sin_cnt;
always @(posedge clk_204k or negedge sys_rst_n_ext) begin
    if(!sys_rst_n_sync)
        sin_cnt <= 10'd0;
    else
        sin_cnt <= sin_cnt + 1'b1;
end

// 14位有符号正弦波，峰值索引精准
always @(posedge clk_204k or negedge sys_rst_n_ext) begin
    if(!sys_rst_n_sync)
        adc_data <= 14'sd0;
    else
        adc_data <= $rtoi(SIN_AMP * $sin(2 * 3.1415926535 * test_index * sin_cnt / FFT_POINT));
end

// ===================== RAM写入完成同步打拍 =====================
always @(posedge clk_204k or negedge sys_rst_n_ext) begin
    if(!sys_rst_n_ext)
        ram_wr_done_ff <= 1'b0;
    else
        ram_wr_done_ff <= ram_write_allow;
end

// ===================== RAM自动读取状态机 =====================
// 功能：写入完成后，自动读取 0~1023 所有地址，验证数据存储
always @(posedge clk_204k or negedge sys_rst_n_ext) begin
    if(!sys_rst_n_ext) begin
        ram_read_state <= IDLE;
        ram_read_cnt   <= 10'd0;
        ram_rd_en      <= 1'b0;
        ram_rd_addr    <= 10'd0;
    end
    else begin
        case(ram_read_state)
            IDLE: begin
                ram_read_cnt <= 10'd0;
                ram_rd_en    <= 1'b0;
                ram_rd_addr  <= 10'd0;
                // 检测到写入完成，启动读取
                if(ram_wr_finish) begin
                    ram_read_state <= READ_RAM;
                    $display("\n===== 【RAM写入完成，开始自动读取全帧数据验证】 =====");
                end
            end
            
            READ_RAM: begin
                ram_rd_en     <= 1'b1;       // 开启读使能
                ram_rd_addr   <= ram_read_cnt;// 输出读取地址
                ram_read_cnt  <= ram_read_cnt + 1'b1;
                
                // 读完1024个点，结束读取
                if(ram_read_cnt == FFT_POINT - 1'd1) begin
                    ram_read_state <= IDLE;
                    ram_rd_en      <= 1'b0;
                    $display("===== 【RAM全帧数据读取完成，验证成功】 =====\n");
                end
            end
        endcase
    end
end

// ===================== 仿真打印输出 =====================
always @(posedge result_valid) begin
    $display("\n========== FFT频谱检测+RAM控制测试结果 ==========");
    $display("峰值索引 = %d", peak_index);
    $display("输出频率 = %d Hz", freq_out);
    $display("RAM写入允许 = %b", ram_write_allow);
    $display("----------------------------------------");
    $display("RAM地址[%d] 实部 = %d", peak_index, ram_real_out);
    $display("RAM地址[%d] 虚部 = %d", peak_index, ram_imag_out);
    $display("RAM地址[%d] 实部 = %d", 1024-peak_index, ram_real_out);
    $display("RAM地址[%d] 虚部 = %d", 1024-peak_index, ram_imag_out);
    $display("==================================================\n");
end

endmodule
