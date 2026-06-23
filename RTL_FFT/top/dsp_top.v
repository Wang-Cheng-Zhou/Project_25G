// ==========================================================
// 顶层模块：完整信号处理链路（ROM版，仅顶层修改）
// ✅ 所有子模块100%保留，未做任何修改
// ✅ 仅删除RAM写端口和读写仲裁逻辑
// ✅ 直接替换为你提供的ROM IP核接口
// ==========================================================
module dsp_top (
    input               clk_204k,
    input               sys_rst_n_ext,
    
    input  signed [13:0] adc_data,
    
    output [31:0]       freq_out,
    output              freq_valid,
    
    // ✅ 删除所有增益RAM写端口（ROM只读）
    // input               gain_wr_en,
    // input  [9:0]        gain_wr_addr,
    // input  signed [13:0] gain_wr_data,
    
    output signed [19:0] ifft_real_out,
    output signed [19:0] ifft_imag_out,
    output              ifft_valid,          
    output              ifft_busy,           
    output              ifft_done,
    
    output signed [19:0] continuous_wave  
);

// ===================== 内部信号 =====================
wire               sys_rst_n_sync;
wire               ram_write_allow;
wire               fft_ram_rd_en;
wire [9:0]         fft_ram_rd_addr;
wire signed [13:0] fft_ram_real_out;
wire signed [13:0] fft_ram_imag_out;
wire [9:0]         gain_rd_addr;
wire signed [13:0] gain_data;
// ✅ 删除读写仲裁中间信号
// wire [9:0]         gain_ram_addr;
wire               mult_done;
wire               ifft_ram_rd_en;
wire [9:0]         ifft_ram_rd_addr;
wire signed [13:0] gain_real_out;
wire signed [13:0] gain_imag_out;
wire [5:0]          fft_exp;
wire                fft_exp_valid;

// ✅ 删除RAM读写仲裁逻辑（ROM只有读操作）
// assign gain_ram_addr = gain_wr_en ? gain_wr_addr : gain_rd_addr;

// ===================== 子模块例化（全部100%保留，未修改） =====================
// 1. FFT RAM控制模块（完全不变）
fft_ram_ctrl u_fft_ram_ctrl (
    .clk_204k        (clk_204k), .sys_rst_n_ext (sys_rst_n_ext),
    .adc_data        (adc_data), .freq_out (freq_out), .result_valid (freq_valid),
    .ram_rd_en       (fft_ram_rd_en), .ram_rd_addr (fft_ram_rd_addr),
    .ram_real_out    (fft_ram_real_out), .ram_imag_out (fft_ram_imag_out),
    .ram_write_allow (ram_write_allow), .sys_rst_n_sync (sys_rst_n_sync),
    .fft_exp         (fft_exp), .fft_exp_valid (fft_exp_valid)
);

// ✅ 2. 替换为你提供的ROM IP核（仅修改例化名和端口）
// 原RAM例化：
// ram_fft u_gain_ram (
// 	.address (gain_ram_addr), .clock (clk_204k),
// 	.data    (gain_wr_data), .wren (gain_wr_en), .q (gain_data)
// );
// 新ROM例化（完全匹配你的接口）：
rom rom_inst (
	.address ( gain_rd_addr ),  // 只读地址，直接连接频域增益模块的读地址
	.clock   ( clk_204k ),      // 系统时钟
	.q       ( gain_data )      // 增益系数输出
);

// 3. 频域增益校正模块（完全不变）
freq_domain_gain u_freq_gain (
    .clk_204k        (clk_204k), .sys_rst_n_sync (sys_rst_n_sync),
    .ram_rd_en       (fft_ram_rd_en), .ram_rd_addr (fft_ram_rd_addr),
    .ram_real_out    (fft_ram_real_out), .ram_imag_out (fft_ram_imag_out),
    .ram_write_allow (ram_write_allow), .gain_data_in (gain_data),
    .gain_rd_addr    (gain_rd_addr), .result_rd_en (ifft_ram_rd_en),
    .result_rd_addr  (ifft_ram_rd_addr), .result_real_out (gain_real_out),
    .result_imag_out (gain_imag_out), .mult_done (mult_done)
);

// 4. IFFT读取控制模块（完全不变）
ifft_reader u_ifft_reader (
    .clk_204k        (clk_204k), .sys_rst_n_sync (sys_rst_n_sync),
    .ram_rd_en       (ifft_ram_rd_en), .ram_rd_addr (ifft_ram_rd_addr),
    .ram_real_out    (gain_real_out), .ram_imag_out (gain_imag_out),
    .mult_done       (mult_done), .fft_exp (fft_exp), .fft_exp_valid (fft_exp_valid),
    .ifft_busy       (ifft_busy), .ifft_done (ifft_done),
    .ifft_real_out   (ifft_real_out), .ifft_imag_out (ifft_imag_out),
    .ifft_valid      (ifft_valid)
);

// 5. IFFT波形输出模块（完全不变）
ifft_ram_loop u_wave_gen (
    .clk_204k         (clk_204k), .sys_rst_n_sync (sys_rst_n_sync),
    .ifft_valid       (ifft_valid), .ifft_real_out (ifft_real_out),
    .freq_out         (freq_out), .freq_valid (freq_valid),
    .continuous_signal(continuous_wave)
);

endmodule
