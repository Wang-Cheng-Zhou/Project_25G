// ==========================================================
// 顶层整合模块：FFT采集 + 频域增益校正 + IFFT逆变换
// 集成：fft_ram_ctrl + 增益RAM + freq_domain_gain + ifft_reader
// 时钟：204.8MHz | 位宽：14位频域/20位时域
// ==========================================================
module fft_gain_ifft_top (
    // 系统时钟与复位
    input               clk_204k,
    input               sys_rst_n_ext,
    
    // ADC 数据输入
    input  signed [13:0] adc_data,
    
    // 峰值频率输出（FFT）
    output [31:0]       freq_out,
    output              freq_valid,
    
    // ========== 增益RAM 配置接口（在线读写） ==========
    input               gain_wr_en,         // 增益RAM写使能
    input  [9:0]        gain_wr_addr,       // 增益RAM写地址
    input  signed [13:0] gain_wr_data,       // 增益RAM写数据
    
    // ========== IFFT 时域输出接口 ==========
    output signed [19:0] ifft_real_out,  // ✅ 修复：reg → wire
    output signed [19:0] ifft_imag_out,  // ✅ 修复：reg → wire
    output              ifft_valid,          
    output              ifft_busy,           
    output              ifft_done            
);

// ===================== 内部互联信号 =====================
wire               sys_rst_n_sync;          // 同步复位
wire               ram_write_allow;         // FFT RAM写入标志
wire               fft_ram_rd_en;           // FFT RAM读使能
wire [9:0]         fft_ram_rd_addr;         // FFT RAM读地址
wire signed [13:0] fft_ram_real_out;        // FFT实部输出
wire signed [13:0] fft_ram_imag_out;        // FFT虚部输出

// 增益RAM 内部信号
wire [9:0]         gain_rd_addr;            // 增益模块读地址
wire signed [13:0] gain_data;               // 增益系数输出
wire [9:0]         gain_ram_addr;           // 增益RAM地址仲裁

// 频域校正模块 → IFFT 接口
wire               mult_done;               // 频域写入完成标志
wire               ifft_ram_rd_en;           // IFFT读校正RAM使能
wire [9:0]         ifft_ram_rd_addr;         // IFFT读校正RAM地址
wire signed [13:0] gain_real_out;            // 校正后实部数据
wire signed [13:0] gain_imag_out;            // 校正后虚部数据

// FFT 块浮点指数（连接IFFT模块）
wire [5:0]          fft_exp;
wire                fft_exp_valid;

// ===================== 增益RAM地址仲裁（写优先） =====================
assign gain_ram_addr = gain_wr_en ? gain_wr_addr : gain_rd_addr;

// ==========================================================
// 例化1：FFT 采集与RAM控制模块
// ==========================================================
fft_ram_ctrl u_fft_ram_ctrl (
    .clk_204k        (clk_204k),
    .sys_rst_n_ext   (sys_rst_n_ext),
    .adc_data        (adc_data),
    .freq_out        (freq_out),
    .result_valid    (freq_valid),

    .ram_rd_en       (fft_ram_rd_en),
    .ram_rd_addr     (fft_ram_rd_addr),
    .ram_real_out    (fft_ram_real_out),
    .ram_imag_out    (fft_ram_imag_out),

    .ram_write_allow (ram_write_allow),
    .sys_rst_n_sync  (sys_rst_n_sync),
    .fft_exp         (fft_exp),          // 输出指数给IFFT
    .fft_exp_valid   (fft_exp_valid)     // 指数有效标志
);

// ==========================================================
// 例化2：可读写增益RAM（在线配置）
// ==========================================================
ram_fft u_gain_ram (
    .address (gain_ram_addr),
    .clock   (clk_204k),
    .data    (gain_wr_data),
    .wren    (gain_wr_en),
    .q       (gain_data)
);

// ==========================================================
// 例化3：频域增益校正模块
// ==========================================================
freq_domain_gain u_freq_gain (
    .clk_204k        (clk_204k),
    .sys_rst_n_sync  (sys_rst_n_sync),

    .ram_rd_en       (fft_ram_rd_en),
    .ram_rd_addr     (fft_ram_rd_addr),
    .ram_real_out    (fft_ram_real_out),
    .ram_imag_out    (fft_ram_imag_out),
    .ram_write_allow (ram_write_allow),

    .gain_data_in    (gain_data),
    .gain_rd_addr    (gain_rd_addr),

    // IFFT 读取校正后数据接口
    .result_rd_en    (ifft_ram_rd_en),
    .result_rd_addr  (ifft_ram_rd_addr),
    .result_real_out (gain_real_out),
    .result_imag_out (gain_imag_out),

    .mult_done       (mult_done)  // 校正完成标志→IFFT
);

// ==========================================================
// 例化4：IFFT 读取与逆变换模块（精简命名版）
// ==========================================================
ifft_reader u_ifft_reader (
    .clk_204k        (clk_204k),
    .sys_rst_n_sync  (sys_rst_n_sync),
    
    // 连接增益校正后的RAM
    .ram_rd_en       (ifft_ram_rd_en),
    .ram_rd_addr     (ifft_ram_rd_addr),
    .ram_real_out    (gain_real_out),
    .ram_imag_out    (gain_imag_out),
    
    // 校正完成触发信号
    .mult_done       (mult_done),
    
    // FFT 块浮点指数
    .fft_exp         (fft_exp),
    .fft_exp_valid   (fft_exp_valid),
    
    // IFFT 控制与输出
    .ifft_busy       (ifft_busy),
    .ifft_done       (ifft_done),
    .ifft_real_out   (ifft_real_out),
    .ifft_imag_out   (ifft_imag_out),
    .ifft_valid      (ifft_valid)
);

endmodule
