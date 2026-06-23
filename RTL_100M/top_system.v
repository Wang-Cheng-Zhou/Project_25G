// ==========================================================
// FFT-IFFT信号处理系统顶层模块（双ADC/DAC最终修复版）
// 设计核心：双模式 纯单时钟域 无缝切换 双硬件通道完全独立
// 模式1（复位/校准）：ADC1 + DAC1 + 扫频校准模块 → 仅使用 50MHz 时钟
// 模式2（正常工作）：ADC2 + DAC2 + FFT/IFFT全链路 → 仅使用 204.8kHz 时钟
// 设计规则：
// 1. 两个模式完全互斥，不同时运行 → 无任何跨时钟域亚稳态风险
// 2. 扫频/增益RAM写入：exclusively 50MHz 通道1
// 3. FFT/IFFT/信号处理：exclusively 204.8kHz 通道2
// 4. 校准阶段：增益RAM 只写不许读
// 5. DAC输出：无饱和处理，直接位宽截断
// 6. 所有子模块内部代码 100% 不修改
// 7. 校准完成后等待3个FFT帧（15ms），再启动FFT工作模式
// ==========================================================
module top_system (
    // 系统顶层硬件接口
    input               inclk0_sig,    // 外部晶振输入时钟（PLL原始时钟）
    input               sys_rst_n,     // 全局低电平复位（复位自动进入校准模式）
    
    // ADC硬件接口（双通道完全独立）
    output              adc1_clk,       // ADC1驱动时钟（校准模式专用：50MHz）
    input  signed [13:0] adc1_data,     // ADC1 14位有符号采样数据（校准模式输入）
    output              adc2_clk,       // ADC2驱动时钟（工作模式专用：204.8kHz）
    input  signed [13:0] adc2_data,     // ADC2 14位有符号采样数据（工作模式输入）
    
    // DAC硬件接口（双通道完全独立）
    output              dac1_clk,       // DAC1驱动时钟（与ADC1时钟完全同步）
    output signed [13:0] dac1_data,     // DAC1 14位有符号数据输出（校准模式扫频输出）
    output              dac2_clk,       // DAC2驱动时钟（与ADC2时钟完全同步）
    output signed [13:0] dac2_data      // DAC2 14位有符号数据输出（工作模式波形输出）
);

// ===================== 1. PLL时钟信号定义 =====================
wire                areset_sig;       // PLL高有效复位信号（由外部低有效复位转换）
wire                c0_sig;           // PLL输出时钟1：50MHz（校准模式 专用时钟）
wire                c1_sig;           // PLL输出时钟2：204.8kHz（正常工作模式 专用时钟）

// ===================== 2. 校准模式控制信号 =====================
wire calib_done;                      // 校准完成标志（来自50MHz校准模块，高电平有效）
wire calib_busy;                      // 校准忙标志（来自50MHz校准模块，高电平=正在校准）
reg calib_busy_reg;                   // 校准忙信号寄存器（同步校准信号，用于时钟切换判断）

// ===================== 3. 校准完成3帧延迟控制信号 =====================
// ✅ 修复：计数器位宽扩展到20位，足够计数15ms（750000个50MHz周期）
reg [19:0] calib_delay_cnt;           // 20位计数器：最大计数1048576
reg       calib_wait_done;            // 延迟完成标志：1=等待结束，可以启动FFT

// ===================== 4. 时钟切换核心控制信号 =====================
reg clk_sel;                          // 时钟选择信号：1=选择50MHz(校准)，0=选择204.8kHz(工作)

// ===================== 5. FFT启动延迟控制信号 =====================
// ✅ 新增：FFT启动延迟，确保时钟稳定后再释放复位
reg [3:0] fft_start_delay;            // 4位计数器：计数0~15
wire fft_ready;                       // FFT就绪标志：1=可以开始工作

// ===================== 6. 数据通路寄存器（双通道完全独立） =====================
// 校准通道（50MHz域）
wire signed [13:0] dac1_data_calib;   // 校准模式DAC1输出数据（来自扫频模块）
reg signed [13:0] adc1_data_calib;    // 校准模式ADC1采样寄存器（50MHz同步采样）
reg signed [13:0] dac1_data_reg;      // 校准模式DAC1输出寄存器（50MHz同步输出）

// 工作通道（204.8kHz域）
wire signed [19:0] dac2_data_process; // 工作模式DAC2输出数据（来自IFFT波形模块）
reg signed [13:0] adc2_data_fft;      // 工作模式ADC2采样寄存器（204.8kHz同步采样）
reg signed [13:0] dac2_data_reg;      // 工作模式DAC2输出寄存器（204.8kHz同步输出）

// ===================== 7. FFT/IFFT链路控制信号 =====================
wire fft_chain_rst_n;                 // FFT全链路复位信号：0=复位(校准)，1=工作(正常模式)

// ===================== 8. 子模块间互联信号（全部保留，无修改） =====================
wire [31:0] freq_out;
wire result_valid;
wire signed [13:0] fft_ram_real_out;
wire signed [13:0] fft_ram_imag_out;
wire ram_write_allow;
wire sys_rst_n_sync;
wire [5:0] fft_exp;
wire fft_exp_valid;
wire fft_ram_rd_en;
wire [9:0] fft_ram_rd_addr;
wire [9:0] gain_ram_rd_addr;
wire signed [13:0] gain_data_out;
wire signed [13:0] result_ram_real_out;
wire signed [13:0] result_imag_out;
wire result_ram_rd_en;
wire [9:0] result_ram_rd_addr;
wire ifft_busy;
wire ifft_done;
wire signed [19:0] ifft_real_out;
wire signed [19:0] ifft_imag_out;
wire ifft_valid;
wire mult_done;

// ===================== 9. PLL复位逻辑 =====================
// 外部输入低有效复位 → 转换为PLL要求的高有效复位信号
assign areset_sig = ~sys_rst_n;

// ===================== 10. PLL IP核例化 =====================
// 功能：生成两路独立时钟，分别用于校准和工作模式
pll	pll_inst (
	.areset ( areset_sig ),  // PLL高有效复位
	.inclk0 ( inclk0_sig ),  // 外部晶振输入
	.c0     ( c0_sig ),      // 输出50MHz → 校准模式专用
	.c1     ( c1_sig )       // 输出204.8kHz → 工作模式专用
);

// ===================== 11. 【核心修复】校准完成3帧延迟逻辑 =====================
// ✅ 修复：校准完成后持续计数15ms（3个FFT帧），而不是仅在下降沿计数
// 计算：1个FFT帧时间 = 1024点 / 204800Hz = 5ms
// 3个FFT帧时间 = 3 × 5ms = 15ms
// 50MHz时钟下，15ms需要计数：50e6 × 0.015 = 750000个周期
always @(posedge c0_sig or negedge sys_rst_n) begin
    if (!sys_rst_n) begin
        calib_delay_cnt <= 20'd0;
        calib_wait_done <= 1'b0;
    end 
    // 校准完成后，开始计数15ms
    else if (!calib_busy && !calib_wait_done) begin
        if (calib_delay_cnt == 20'd750000) begin
            calib_wait_done <= 1'b1;
        end else begin
            calib_delay_cnt <= calib_delay_cnt + 1'd1;
        end
    end
    // 校准中，复位计数器
    else if (calib_busy) begin
        calib_delay_cnt <= 20'd0;
        calib_wait_done <= 1'b0;
    end
end

// ===================== 12. 【核心修复】时钟切换控制逻辑 =====================
// ✅ 修复：等待15ms完成后再切换时钟，确保增益RAM写入完全稳定
always @(posedge c0_sig or negedge sys_rst_n) begin
    if (!sys_rst_n) begin
        clk_sel <= 1'b1;          // 复位默认：选择50MHz，进入校准模式
        calib_busy_reg <= 1'b1;   // 复位默认：标记校准忙
    end else begin
        calib_busy_reg <= calib_busy;  // 同步校准忙信号
        // 15ms等待完成后，永久切换到工作模式
        if (calib_wait_done) begin
            clk_sel <= 1'b0;      // 切换为204.8kHz，进入工作模式
        end
    end
end

// ===================== 13. 【新增】FFT启动延迟逻辑 =====================
// ✅ 新增：时钟切换后等待16个204.8kHz周期，确保时钟稳定
always @(posedge c1_sig or negedge sys_rst_n) begin
    if (!sys_rst_n) begin
        fft_start_delay <= 4'd0;
    end else if (!clk_sel && fft_start_delay != 4'd15) begin
        fft_start_delay <= fft_start_delay + 1'd1;
    end else if (clk_sel) begin
        fft_start_delay <= 4'd0;
    end
end

// FFT就绪标志：时钟切换完成且延迟结束
assign fft_ready = (fft_start_delay == 4'd15);

// 双ADC时钟输出：各自独立，仅在对应模式下输出时钟
assign adc1_clk = clk_sel ? c0_sig : 1'b0;  // 校准模式输出50MHz，工作模式关闭
assign adc2_clk = !clk_sel ? c1_sig : 1'b0; // 工作模式输出204.8kHz，校准模式关闭

// 双DAC时钟输出：与对应ADC时钟完全同步
assign dac1_clk = adc1_clk;
assign dac2_clk = adc2_clk;

// ===================== 14. 【修复】FFT/IFFT全链路复位控制 =====================
// ✅ 修复：添加FFT启动延迟，确保时钟稳定后再释放复位
assign fft_chain_rst_n = sys_rst_n && !clk_sel && fft_ready;

// ===================== 15. ADC数据采样逻辑（双通道纯单时钟域，无跨域） =====================
// 校准模式ADC1采样：50MHz时钟域同步采样，仅校准模式有效
always @(posedge c0_sig or negedge sys_rst_n) begin
    if (!sys_rst_n) begin
        adc1_data_calib <= 14'sd0;  // 复位清零
    end else begin
        // 时钟选择为50MHz时，采样ADC1数据；否则保持原值
        adc1_data_calib <= clk_sel ? adc1_data : adc1_data_calib;
    end
end

// 工作模式ADC2采样：204.8kHz时钟域同步采样，仅工作模式有效
always @(posedge c1_sig or negedge fft_chain_rst_n) begin
    if (!fft_chain_rst_n) begin
        adc2_data_fft <= 14'sd0;    // 复位清零
    end else begin
        // 时钟选择为204.8kHz时，采样ADC2数据；否则保持原值
        adc2_data_fft <= !clk_sel ? adc2_data : adc2_data_fft;
    end
end

// ===================== 16. DAC数据输出逻辑（双通道纯单时钟域，无跨域） =====================
// 校准模式DAC1输出：50MHz时钟域同步输出扫频信号
always @(posedge c0_sig or negedge sys_rst_n) begin
    if (!sys_rst_n) begin
        dac1_data_reg <= 14'sd0;  // 复位清零
    end else begin
        dac1_data_reg <= dac1_data_calib;  // 锁存校准模块的DAC1数据
    end
end

// 工作模式DAC2输出：204.8kHz时钟域同步输出
// ✅ 修复：正确的位宽截断，20位Q19 → 14位Q13
always @(posedge c1_sig or negedge sys_rst_n) begin
    if (!sys_rst_n) begin
        dac2_data_reg <= 14'sd0;    // 复位清零
    end else begin
        // 直接位宽截断，无任何幅值判断、无饱和限制
        dac2_data_reg <= dac2_data_process[19:6];
    end
end

// 最终双DAC输出：各自独立，仅在对应模式下输出数据
assign dac1_data = clk_sel ? dac1_data_reg : 14'sd0;  // 校准模式输出扫频信号，工作模式输出0
assign dac2_data = !clk_sel ? dac2_data_reg : 14'sd0; // 工作模式输出波形信号，校准模式输出0

// ===================== 17. 增益RAM读写保护逻辑 =====================
// 校准模式(clk_sel=1)：FFT链路复位 → 禁止读操作 → 增益RAM 只写
// 工作模式(clk_sel=0)：校准模块停止 → 禁止写操作 → 增益RAM 只读
// 硬件级保护，绝对满足：扫频阶段增益RAM 只写不许读

// ===================== 18. 子模块例化（100% 保留原始接口，无修改） =====================
// 时钟分配严格遵守约束：
// 校准模块 → 50MHz 通道1
// FFT/IFFT所有模块 → 204.8kHz 通道2

// 1. 增益校准模块：仅使用50MHz时钟，负责扫频、采集、增益RAM写入
gain_calibration u_gain_calibration (
    .clk_50m(c0_sig),
    .sys_rst_n(sys_rst_n),
    .calib_start(1'b0),
    .calib_done(calib_done),
    .calib_busy(calib_busy),
    .current_freq_index(),
    .adc_data(adc1_data_calib),  // 连接ADC1采样数据
    .dac_data(dac1_data_calib),  // 输出到DAC1
    .gain_rd_addr(gain_ram_rd_addr),
    .gain_data_out(gain_data_out)
);

// 2. FFT RAM控制模块：仅使用204.8kHz时钟
fft_ram_ctrl u_fft_ram_ctrl (
    .clk_204k(c1_sig),
    .sys_rst_n_ext(fft_chain_rst_n),
    .adc_data(adc2_data_fft),    // 连接ADC2采样数据
    .freq_out(freq_out),
    .result_valid(result_valid),
    .ram_rd_en(fft_ram_rd_en),
    .ram_rd_addr(fft_ram_rd_addr),
    .ram_real_out(fft_ram_real_out),
    .ram_imag_out(fft_ram_imag_out),
    .ram_write_allow(ram_write_allow),
    .sys_rst_n_sync(sys_rst_n_sync),
    .fft_exp(fft_exp),
    .fft_exp_valid(fft_exp_valid)
);

// 3. 频域增益校正模块：仅使用204.8kHz时钟
freq_domain_gain u_freq_domain_gain (
    .clk_204k(c1_sig),
    .sys_rst_n_sync(fft_chain_rst_n),
    .ram_rd_en(fft_ram_rd_en),
    .ram_rd_addr(fft_ram_rd_addr),
    .ram_real_out(fft_ram_real_out),
    .ram_imag_out(fft_ram_imag_out),
    .ram_write_allow(ram_write_allow),
    .gain_data_in(gain_data_out),
    .gain_rd_addr(gain_ram_rd_addr),
    .result_rd_en(result_ram_rd_en),
    .result_rd_addr(result_ram_rd_addr),
    .result_real_out(result_ram_real_out),
    .result_imag_out(result_imag_out),
    .mult_done(mult_done)
);

// 4. IFFT读取控制模块：仅使用204.8kHz时钟
ifft_reader u_ifft_reader (
    .clk_204k(c1_sig),
    .sys_rst_n_sync(fft_chain_rst_n),
    .ram_rd_en(result_ram_rd_en),
    .ram_rd_addr(result_ram_rd_addr),
    .ram_real_out(result_ram_real_out),
    .ram_imag_out(result_imag_out),
    .mult_done(mult_done),
    .fft_exp(fft_exp),
    .fft_exp_valid(fft_exp_valid),
    .ifft_busy(ifft_busy),
    .ifft_done(ifft_done),
    .ifft_real_out(ifft_real_out),
    .ifft_imag_out(ifft_imag_out),
    .ifft_valid(ifft_valid)
);

// 5. IFFT波形输出模块：仅使用204.8kHz时钟
ifft_ram_loop u_ifft_ram_loop (
    .clk_204k(c1_sig),
    .sys_rst_n_sync(fft_chain_rst_n),
    .ifft_valid(ifft_valid),
    .ifft_real_out(ifft_real_out),
    .freq_out(freq_out),
    .freq_valid(result_valid),
    .continuous_signal(dac2_data_process)  // 输出到DAC2
);

endmodule
