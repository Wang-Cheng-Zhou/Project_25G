`timescale 1ns/1ns
// ==========================================================
// 全工程仿真测试平台（ROM版，仅删除增益初始化）
// ==========================================================
module dsp_top_tb;

// ===================== 仿真参数 =====================
localparam CLK_PERIOD  = 4.8828125;   // 204.8kHz时钟周期
localparam FFT_POINT   = 1024;        // FFT变换点数
localparam DATA_WIDTH  = 14;          // ADC数据位宽
localparam FREQ_RES    = 32'd200;     // 频率分辨率
localparam SIN_AMP     = 14'sd8191;   // 正弦波幅值

// ===================== 新顶层模块接口 =====================
reg                        clk_204k;
reg                        sys_rst_n_ext;
reg  signed [DATA_WIDTH-1:0] adc_data;
wire [31:0]                freq_out;
wire                       freq_valid;

// ✅ 删除增益RAM写接口相关信号
// reg                        gain_wr_en;
// reg  [9:0]                 gain_wr_addr;
// reg signed [13:0]          gain_wr_data;

// IFFT 时域输出接口
wire signed [19:0]         ifft_real_out;
wire signed [19:0]         ifft_imag_out;
wire                       ifft_valid;
wire                       ifft_busy;
wire                       ifft_done;

// 单周期连续波形输出
wire signed [19:0]         continuous_wave;

// ===================== 仿真控制信号 =====================
reg [2:0]  sim_state;         // 仿真主状态机
// ✅ 删除增益初始化计数器
// reg [9:0]  gain_init_cnt;
reg [9:0]  final_read_cnt;    // 最终读取计数器

// ===================== 全链路频域变化观测信号（全部保留） =====================
// 系统信号
wire                       sys_rst_n_sync;

// 1. 原始FFT输出频域数据
wire signed [13:0]         fft_source_real;
wire signed [13:0]         fft_source_imag;
wire                       fft_source_valid;

// 2. FFT RAM存储的原始频域数据
wire signed [13:0]         fft_ram_real_out;
wire signed [13:0]         fft_ram_imag_out;
wire                       ram_write_allow;
wire [9:0]                 ram_wr_addr;
wire [9:0]                 fft_ram_rd_addr;
wire                       fft_ram_rd_en;

// 3. 增益系数频域数据
wire signed [13:0]         gain_data;
wire [9:0]                 gain_rd_addr;
// ✅ 删除增益RAM地址信号
// wire [9:0]                 gain_ram_addr;

// 4. 频域增益运算中间信号
wire signed [27:0]         real_mul;
wire signed [27:0]         imag_mul;
wire signed [27:0]         real_shift;
wire signed [27:0]         imag_shift;
wire signed [13:0]         real_result;
wire signed [13:0]         imag_result;

// 5. 校正后RAM频域数据
wire signed [13:0]         gain_real_out;
wire signed [13:0]         gain_imag_out;
wire                       res_wr_en;
wire [9:0]                 res_wr_addr;
wire                       mult_done;

// 6. IFFT读取频域控制信号
wire                       ifft_ram_rd_en;
wire [9:0]                 ifft_ram_rd_addr;

// 7. 其他辅助信号
wire  [9:0]                 peak_index;
wire  [5:0]                 fft_exp;
wire  [1:0]                 gain_state;
wire  [2:0]                 ifft_state;

// ===================== 顶层模块例化（适配ROM版） =====================
dsp_top u_top (
    .clk_204k        (clk_204k),
    .sys_rst_n_ext   (sys_rst_n_ext),
    .adc_data        (adc_data),
    
    .freq_out        (freq_out),
    .freq_valid      (freq_valid),
    
    // ✅ 删除增益写端口连接
    // .gain_wr_en      (gain_wr_en),
    // .gain_wr_addr    (gain_wr_addr),
    // .gain_wr_data    (gain_wr_data),
    
    .ifft_real_out   (ifft_real_out),
    .ifft_imag_out   (ifft_imag_out),
    .ifft_valid      (ifft_valid),
    .ifft_busy       (ifft_busy),
    .ifft_done       (ifft_done),
    
    .continuous_wave (continuous_wave)
);

// ===================== 全频域信号路径绑定（全部保留） =====================
// 系统复位
assign sys_rst_n_sync   = u_top.sys_rst_n_sync;

// 1. 原始FFT频域信号
assign fft_source_real  = u_top.u_fft_ram_ctrl.fft_source_real;
assign fft_source_imag  = u_top.u_fft_ram_ctrl.fft_source_imag;
assign fft_source_valid = u_top.u_fft_ram_ctrl.fft_source_valid;

// 2. FFT RAM原始频域信号
assign fft_ram_real_out = u_top.fft_ram_real_out;
assign fft_ram_imag_out = u_top.fft_ram_imag_out;
assign ram_write_allow  = u_top.ram_write_allow;
assign ram_wr_addr      = u_top.u_fft_ram_ctrl.ram_wr_addr;
assign fft_ram_rd_addr  = u_top.fft_ram_rd_addr;
assign fft_ram_rd_en    = u_top.fft_ram_rd_en;

// 3. 增益系数信号
assign gain_data        = u_top.gain_data;
assign gain_rd_addr     = u_top.gain_rd_addr;
// ✅ 删除增益RAM地址绑定
// assign gain_ram_addr    = u_top.gain_ram_addr;

// 4. 频域运算中间信号
assign real_mul         = u_top.u_freq_gain.real_mul;
assign imag_mul         = u_top.u_freq_gain.imag_mul;
assign real_shift       = u_top.u_freq_gain.real_shift;
assign imag_shift       = u_top.u_freq_gain.imag_shift;
assign real_result      = u_top.u_freq_gain.real_result;
assign imag_result      = u_top.u_freq_gain.imag_result;

// 5. 校正后频域RAM信号
assign gain_real_out    = u_top.gain_real_out;
assign gain_imag_out    = u_top.gain_imag_out;
assign res_wr_en        = u_top.u_freq_gain.res_wr_en;
assign res_wr_addr      = u_top.u_freq_gain.res_real_addr;
assign mult_done        = u_top.mult_done;

// 6. IFFT读取频域信号
assign ifft_ram_rd_en   = u_top.ifft_ram_rd_en;
assign ifft_ram_rd_addr = u_top.ifft_ram_rd_addr;

// 7. 辅助信号
assign peak_index       = u_top.u_fft_ram_ctrl.peak_index;
assign fft_exp          = u_top.fft_exp;
assign gain_state       = u_top.u_freq_gain.state;
assign ifft_state       = u_top.u_ifft_reader.current_state;

// ===================== 时钟生成 =====================
initial begin
    clk_204k = 1'b0;
    forever #(CLK_PERIOD/2) clk_204k = ~clk_204k;
end

// ===================== 仿真主流程 =====================
reg [9:0] test_index;
initial begin
    // 初始化信号
    sys_rst_n_ext   = 1'b0;
    adc_data        = 'd0;
    // ✅ 删除增益写信号初始化
    // gain_wr_en      = 1'b0;
    // gain_wr_addr    = 10'd0;
    // gain_wr_data    = 14'sd0;
    test_index      = 10'd5;   // 1kHz
    sim_state       = 0;
    // gain_init_cnt   = 10'd0;
    final_read_cnt  = 10'd0;
    
    #200;
    sys_rst_n_ext = 1'b1;
    $display("===== 系统复位完成 =====");
    // ✅ 直接进入正常运行状态，跳过增益初始化
    sim_state = 2;
    $display("===== ROM已预加载增益系数，开始FFT+IFFT测试 =====");
    
    // 
    #60000;
    test_index = 10'd50;  // 3.4kHz
    $display("\n===== 频率切换：1kHz → 3.4kHz =====");
    
    // 3.4kHz信号测试
    #60000;
    $display("\n===== 测试完成，全频域数据采集完毕 =====");
    #1000;
    $stop;
end

// ===================== 仿真状态机（删除增益初始化状态） =====================
always @(posedge clk_204k or negedge sys_rst_n_ext) begin
    if(!sys_rst_n_ext) begin
        sim_state       <= 0;
        // gain_init_cnt   <= 10'd0;
        // gain_wr_en      <= 1'b0;
    end
    else begin
        case(sim_state)
            0: sim_state <= 2; // 复位后直接进入正常运行
            
            2: ; // 正常运行
            
            default: ;
        endcase
    end
end

// ===================== 正弦波信号生成（完全不变） =====================
reg [9:0] sin_cnt;
always @(posedge clk_204k or negedge sys_rst_n_ext) begin
    if(!sys_rst_n_ext) sin_cnt <= 10'd0;
    else if(sim_state == 2) sin_cnt <= sin_cnt + 1'b1;
end

always @(posedge clk_204k or negedge sys_rst_n_ext) begin
    if(!sys_rst_n_ext)
        adc_data <= 14'sd0;
    else if(sim_state == 2)
        adc_data <= $rtoi(SIN_AMP * $sin(2 * 3.1415926 * test_index * sin_cnt / FFT_POINT));
end

// ===================== 仿真打印（完全不变） =====================
// FFT频率检测打印
always @(posedge freq_valid) begin
    $display("\n========== FFT检测结果 ==========");
    $display("峰值索引：%d  | 输出频率：%d Hz", peak_index, freq_out);
end

// 增益校正完成打印
always @(posedge mult_done) begin
    $display("\n========== 频域增益校正完成 ==========");
end

// IFFT状态打印
always @(posedge ifft_done) begin
    $display("\n========== IFFT逆变换完成 ==========");
end

endmodule
