// ==========================================================
// 顶层模块：FFT采集 + 频域增益校正
// 功能：整合FFT处理、增益RAM、频域校正，对外提供统一接口
// 增益RAM：顶层例化，支持读写，可在线初始化
// ==========================================================
module top_fft_gain (
    // 系统时钟与复位
    input               clk_204k,            // 204.8kHz系统时钟
    input               sys_rst_n_ext,       // 外部异步复位
    
    // ADC 数据输入
    input  signed [13:0] adc_data,           // 14位ADC采样数据
    
    // 峰值频率输出接口
    output [31:0]       freq_out,            // 检测频率输出
    output              freq_valid,          // 频率有效标志
    
    // IFFT 校正后数据读取接口
    input               result_rd_en,        // 结果RAM读使能
    input  [9:0]        result_rd_addr,      // 结果RAM读地址
    output signed [13:0] result_real_out,     // 校正实部输出
    output signed [13:0] result_imag_out,     // 校正虚部输出
    
    // 增益处理完成标志
    output              mult_done,           // 写入过程指示信号
    
    // ========== 增益RAM读写接口 ==========
    input               gain_wr_en,          // 增益RAM写使能
    input  [9:0]        gain_wr_addr,        // 增益RAM写地址
    input  signed [13:0] gain_wr_data        // 增益RAM写数据
);

// ===================== 模块间互联信号 =====================
wire               sys_rst_n_sync;           // 同步复位信号
wire               ram_write_allow;         // FFT RAM写入允许信号
wire               ram_rd_en;               // FFT RAM读使能
wire [9:0]         ram_rd_addr;             // FFT RAM读地址
wire signed [13:0] ram_real_out;            // FFT实部数据
wire signed [13:0] ram_imag_out;            // FFT虚部数据

// 增益RAM 控制信号
wire [9:0]         gain_rd_addr;            // 增益模块读地址
wire signed [13:0] gain_data;               // 增益数据输出
wire [9:0]         gain_ram_addr;           // 增益RAM最终地址(读写仲裁)

// ===================== 增益RAM地址仲裁：写优先 =====================
assign gain_ram_addr = gain_wr_en ? gain_wr_addr : gain_rd_addr;

// ==========================================================
// 例化1：FFT峰值检测与RAM控制模块
// ==========================================================
fft_ram_ctrl u_fft_ram_ctrl (
    .clk_204k        (clk_204k),
    .sys_rst_n_ext   (sys_rst_n_ext),
    .adc_data        (adc_data),
    .freq_out        (freq_out),
    .result_valid    (freq_valid),

    .ram_rd_en       (ram_rd_en),
    .ram_rd_addr     (ram_rd_addr),
    .ram_real_out    (ram_real_out),
    .ram_imag_out    (ram_imag_out),

    .ram_write_allow (ram_write_allow),
    .sys_rst_n_sync  (sys_rst_n_sync),
    .fft_exp         (),
    .fft_exp_valid   ()
);

// ==========================================================
// 例化2：顶层增益RAM（支持外部读写初始化）
// ==========================================================
ram_fft u_gain_ram_top (
    .address ( gain_ram_addr  ),
    .clock   ( clk_204k       ),
    .data    ( gain_wr_data   ),
    .wren    ( gain_wr_en     ),
    .q       ( gain_data      )
);

// ==========================================================
// 例化3：频域增益校正子模块
// ==========================================================
freq_domain_gain u_freq_gain (
    .clk_204k        (clk_204k),
    .sys_rst_n_sync  (sys_rst_n_sync),

    .ram_rd_en       (ram_rd_en),
    .ram_rd_addr     (ram_rd_addr),
    .ram_real_out    (ram_real_out),
    .ram_imag_out    (ram_imag_out),
    .ram_write_allow (ram_write_allow),

    .gain_data_in    (gain_data),
    .gain_rd_addr    (gain_rd_addr),

    .result_rd_en    (result_rd_en),
    .result_rd_addr  (result_rd_addr),
    .result_real_out (result_real_out),
    .result_imag_out (result_imag_out),

    .mult_done       (mult_done)
);

endmodule
