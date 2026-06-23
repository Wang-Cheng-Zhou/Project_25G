`timescale 1ns/1ns
// ==========================================================
// 【适配硬件顶层仿真】带PLL/50MHz输入/12位ADC
// ==========================================================
module dsp_fpga_top_tb;

// ===================== 仿真参数 =====================
localparam CLK_50M_PERIOD = 20;          // 50MHz时钟周期 20ns
localparam FFT_POINT      = 1024;        // FFT变换点数
localparam ADC_WIDTH      = 12;          // 硬件ADC位宽 12位
localparam FREQ_RES       = 32'd200;     // 频率分辨率
localparam SIN_AMP_12B    = 12'sd2047;   // 12位有符号最大值

// ===================== 新硬件顶层 物理端口 =====================
reg                        sys_clk;      // 50MHz 系统输入时钟(PLL输入)
reg                        rst_n;        // 低有效复位
reg  signed [ADC_WIDTH-1:0] adc_data_12b; // 12位ADC仿真输入
wire signed [19:0]         dac_data;     // DAC输出
wire                       adc_clk;      // ADC 204.8kHz时钟
wire                       dac_clk;      // DAC 204.8kHz时钟

// ===================== 仿真观测信号（全保留） =====================
wire                       clk_204k;          // PLL输出204.8kHz
wire [31:0]                freq_out;
wire                       freq_valid;
wire signed [19:0]         ifft_real_out;
wire signed [19:0]         ifft_imag_out;
wire                       ifft_valid;
wire                       ifft_busy;
wire                       ifft_done;
wire signed [19:0]         continuous_wave;
wire                       sys_rst_n_sync;
wire signed [13:0]         fft_source_real;
wire signed [13:0]         fft_source_imag;
wire                       fft_source_valid;
wire signed [13:0]         fft_ram_real_out;
wire signed [13:0]         fft_ram_imag_out;
wire                       ram_write_allow;
wire [9:0]                 ram_wr_addr;
wire [9:0]                 fft_ram_rd_addr;
wire                       fft_ram_rd_en;
wire signed [13:0]         gain_data;
wire [9:0]                 gain_rd_addr;
wire signed [27:0]         real_mul;
wire signed [27:0]         imag_mul;
wire signed [27:0]         real_shift;
wire signed [27:0]         imag_shift;
wire signed [13:0]         real_result;
wire signed [13:0]         imag_result;
wire signed [13:0]         gain_real_out;
wire signed [13:0]         gain_imag_out;
wire                       res_wr_en;
wire [9:0]                 res_wr_addr;
wire                       mult_done;
wire                       ifft_ram_rd_en;
wire [9:0]                 ifft_ram_rd_addr;
wire [9:0]                 peak_index;
wire [5:0]                 fft_exp;
wire [1:0]                 gain_state;
wire [2:0]                 ifft_state;

// ===================== 例化【最终硬件顶层】 =====================
dsp_fpga_top u_top (
    .sys_clk        (sys_clk),      // 50MHz输入时钟
    .rst_n          (rst_n),        // 复位
    .adc_data_12b   (adc_data_12b),  // 12位ADC输入
    .dac_data       (dac_data),      // DAC输出
    .adc_clk        (adc_clk),       // ADC 204.8kHz时钟
    .dac_clk        (dac_clk)        // DAC 204.8kHz时钟
);

// ===================== 观测信号绑定（适配新层级） =====================
assign clk_204k         = u_top.clk_204k;
assign freq_out         = u_top.u_dsp_core.freq_out;
assign freq_valid       = u_top.u_dsp_core.freq_valid;
assign ifft_real_out    = u_top.u_dsp_core.ifft_real_out;
assign ifft_imag_out    = u_top.u_dsp_core.ifft_imag_out;
assign ifft_valid       = u_top.u_dsp_core.ifft_valid;
assign ifft_busy        = u_top.u_dsp_core.ifft_busy;
assign ifft_done        = u_top.u_dsp_core.ifft_done;
assign continuous_wave  = u_top.u_dsp_core.continuous_wave;
assign sys_rst_n_sync   = u_top.u_dsp_core.sys_rst_n_sync;
assign fft_source_real  = u_top.u_dsp_core.u_fft_ram_ctrl.fft_source_real;
assign fft_source_imag  = u_top.u_dsp_core.u_fft_ram_ctrl.fft_source_imag;
assign fft_source_valid = u_top.u_dsp_core.u_fft_ram_ctrl.fft_source_valid;
assign fft_ram_real_out = u_top.u_dsp_core.fft_ram_real_out;
assign fft_ram_imag_out = u_top.u_dsp_core.fft_ram_imag_out;
assign ram_write_allow  = u_top.u_dsp_core.ram_write_allow;
assign ram_wr_addr      = u_top.u_dsp_core.u_fft_ram_ctrl.ram_wr_addr;
assign fft_ram_rd_addr  = u_top.u_dsp_core.fft_ram_rd_addr;
assign fft_ram_rd_en    = u_top.u_dsp_core.fft_ram_rd_en;
assign gain_data        = u_top.u_dsp_core.gain_data;
assign gain_rd_addr     = u_top.u_dsp_core.gain_rd_addr;
assign real_mul         = u_top.u_dsp_core.u_freq_gain.real_mul;
assign imag_mul         = u_top.u_dsp_core.u_freq_gain.imag_mul;
assign real_shift       = u_top.u_dsp_core.u_freq_gain.real_shift;
assign imag_shift       = u_top.u_dsp_core.u_freq_gain.imag_shift;
assign real_result      = u_top.u_dsp_core.u_freq_gain.real_result;
assign imag_result      = u_top.u_dsp_core.u_freq_gain.imag_result;
assign gain_real_out    = u_top.u_dsp_core.gain_real_out;
assign gain_imag_out    = u_top.u_dsp_core.gain_imag_out;
assign res_wr_en        = u_top.u_dsp_core.u_freq_gain.res_wr_en;
assign res_wr_addr      = u_top.u_dsp_core.u_freq_gain.res_real_addr;
assign mult_done        = u_top.u_dsp_core.mult_done;
assign ifft_ram_rd_en   = u_top.u_dsp_core.ifft_ram_rd_en;
assign ifft_ram_rd_addr = u_top.u_dsp_core.ifft_ram_rd_addr;
assign peak_index       = u_top.u_dsp_core.u_fft_ram_ctrl.peak_index;
assign fft_exp          = u_top.u_dsp_core.fft_exp;
assign gain_state       = u_top.u_dsp_core.u_freq_gain.state;
assign ifft_state       = u_top.u_dsp_core.u_ifft_reader.current_state;

// ===================== 50MHz 仿真时钟生成 =====================
initial begin
    sys_clk = 1'b0;
    forever #(CLK_50M_PERIOD/2) sys_clk = ~sys_clk;
end

// ===================== 仿真主流程 =====================
reg [9:0] test_index;
initial begin
    // 初始化
    rst_n = 1'b0;
    adc_data_12b = 12'sd0;
    test_index = 10'd5;  // 1kHz
    
    #200;
    rst_n = 1'b1;
    $display("===== 50MHz时钟系统复位完成 =====");
    $display("===== PLL输出204800Hz，开始测试 =====");
    
    #60000;
    test_index = 10'd50; // 10kHz
    $display("\n===== 频率切换：1kHz → 10kHz =====");
    
    #60000;
    $display("\n===== 仿真测试完成 =====");
    #1000;
    $stop;
end

// ===================== 12位正弦波生成（同步204.8kHz） =====================
reg [9:0] sin_cnt;
always @(posedge adc_clk or negedge rst_n) begin
    if(!rst_n) 
        sin_cnt <= 10'd0;
    else 
        sin_cnt <= sin_cnt + 1'b1;
end

always @(posedge adc_clk or negedge rst_n) begin
    if(!rst_n)
        adc_data_12b <= 12'sd0;
    else
        // 生成12位标准正弦波
        adc_data_12b <= $rtoi(SIN_AMP_12B * $sin(2 * 3.1415926 * test_index * sin_cnt / FFT_POINT));
end

// ===================== 仿真打印 =====================
always @(posedge freq_valid) begin
    $display("\n========== FFT检测结果 ==========");
    $display("峰值索引：%d  | 输出频率：%d Hz", peak_index, freq_out);
end

always @(posedge mult_done) begin
    $display("\n========== 频域增益校正完成 ==========");
end

always @(posedge ifft_done) begin
    $display("\n========== IFFT逆变换完成 ==========");
end

endmodule
