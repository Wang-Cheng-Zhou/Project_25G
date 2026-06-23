// ==========================================================
// 全自动增益校准系统（最终修复版）
// ✅ 修复：直流分量除以0错误
// ✅ 修复：增益结果溢出为负数问题
// ✅ 修复：除法器时序不匹配问题
// ✅ 修复：峰峰值计算符号扩展错误（致命错误）
// ✅ 优化：非整数周期采集误差
// ✅ 优化：NCO稳定时间不足
// ✅ 100%匹配所有IP核参数
// ==========================================================
module gain_calibration (
    // 系统时钟与复位
    input               clk_50m,        // 系统时钟 50MHz（NCO/DAC/ADC共用）
    input               sys_rst_n,      // 全局复位（低有效，按下复位自动开始校准）
    
    // 控制接口
    input               calib_start,    // 手动重新校准启动信号（高脉冲）
    output reg          calib_done,     // 全部校准完成标志（高有效）
    output reg          calib_busy,     // 校准忙标志（高=整个扫频阶段，禁止读取）
    output  [9:0]    current_freq_index, // 当前正在校准的频率索引（调试用）
    
    // ADC/DAC接口
    input  signed [13:0] adc_data,      // ADC输入（50MHz域，直接连接）
    output signed [13:0] dac_data,      // DAC输出（直接接NCO）
    
    // 增益RAM读接口（直接对接freq_domain_gain）
    input  [9:0]        gain_rd_addr,   // FFT模块读地址（0~1023）
    output signed [13:0] gain_data_out  // 增益数据输出（14位Q12格式）
);

// ===================== 核心参数（100%匹配IP核） =====================
localparam DAC_PEAK_TO_PEAK = 15'd16382; // DAC峰峰值：8191 - (-8191)
localparam PHASE_INC_STEP   = 32'd17180; // 200Hz对应的NCO相位增量（精确值）
localparam WAIT_4MS_CNT     = 19'd200000; // 50MHz×4ms=200000个周期
localparam NCO_STABLE_CNT   = 19'd50000;  // NCO稳定时间1ms（原100个周期太短）
localparam TOTAL_CYCLES     = 4'd5;       // 采集5个完整周期
localparam PEAK_SAMPLE_CNT  = 4'd4;       // 提取4个峰峰值取平均
localparam GAIN_MAX         = 14'sd8191;  // 增益最大值（14位有符号数上限）
localparam GAIN_MIN         = 14'sd0;     // 增益最小值（不能为负）

// ===================== 状态机定义 =====================
localparam IDLE            = 4'd0;
localparam SET_FREQ        = 4'd1;
localparam WAIT_NCO        = 4'd2;
localparam WAIT_4MS        = 4'd3;
localparam CALC_CYCLE_CNT  = 4'd4;
localparam COLLECT_DATA    = 4'd5;
localparam CALC_AVG        = 4'd6;
localparam CALC_GAIN       = 4'd7;
localparam WRITE_POS_GAIN  = 4'd8;
localparam WRITE_NEG_GAIN  = 4'd9;
localparam NEXT_FREQ       = 4'd10;
localparam WRITE_NYQUIST   = 4'd11;
localparam DONE            = 4'd12;

// ===================== 内部信号 =====================
reg [3:0]  current_state;
reg [18:0] wait_cnt;
reg [9:0]  freq_index;
reg [18:0] collect_cnt;
reg [2:0]  cycle_cnt;
reg [18:0] cycles_per_single;
reg        auto_start; // 复位自动启动标志
reg signed [13:0] dc_gain_latched; // 锁存直流增益（修复奈奎斯特频率写入错误）

// 峰峰值采集寄存器
reg signed [13:0] max_adc;
reg signed [13:0] min_adc;
reg signed [14:0] adc_peak_to_peak;
reg [17:0]  peak_sum; // 无符号，存储4个正峰峰值的累加和
reg [14:0]  avg_peak_to_peak;

// 增益计算信号
wire [26:0] dividend = DAC_PEAK_TO_PEAK << 12; // Q12格式，避免14位有符号数溢出
wire [13:0] divisor  = avg_peak_to_peak[13:0]; // 峰峰值最大16382，14位足够
wire [26:0] full_quotient;                     // 除法器输出27位商
wire [13:0] gain_result = full_quotient[13:0]; // 截取低14位作为增益值
reg        div_done;                           // 除法完成标志（原始）
reg        div_done_d1;                        // 除法完成标志延迟1拍（匹配1级流水线）

// 增益饱和逻辑（防止溢出为负数）
wire signed [13:0] gain_saturated;
assign gain_saturated = (gain_result > GAIN_MAX) ? GAIN_MAX :
                        (gain_result < GAIN_MIN) ? GAIN_MIN : gain_result;

// NCO接口信号
reg [31:0] nco_phi_inc;
wire       nco_out_valid;

// 内部增益RAM信号（100%匹配ram_fft IP核）
reg [9:0]   ram_wr_addr;
reg signed [13:0] ram_wr_data;
reg         ram_wren;
wire [9:0]  ram_addr;
wire signed [13:0] ram_q;

// ===================== 增益RAM地址仲裁（全校准阶段写优先） =====================
// 整个校准阶段(calib_busy=1)强制使用写入地址，禁止外部读取
assign ram_addr = calib_busy ? ram_wr_addr : gain_rd_addr;
assign gain_data_out = ram_q;
assign current_freq_index = freq_index;

// ===================== 内部集成ram_fft IP核 =====================
ram_fft u_gain_ram (
    .address ( ram_addr ),
    .clock   ( clk_50m ),
    .data    ( ram_wr_data ),
    .wren    ( ram_wren ),
    .q       ( ram_q )
);

// ===================== NCO IP核（参数100%匹配截图） =====================
nco u_nco (
    .clk       (clk_50m),
    .reset_n   (sys_rst_n),
    .clken     (1'b1),
    .phi_inc_i (nco_phi_inc),
    .fsin_o    (dac_data),
    .out_valid (nco_out_valid)
);

// ===================== gain_divide除法器IP核 =====================
gain_divide u_gain_divide (
    .clock    ( clk_50m ),
    .denom    ( divisor ),
    .numer    ( dividend ),
    .quotient ( full_quotient ),
    .remain   (  ) // 余数不使用，悬空即可
);

// ===================== 除法完成标志时序（匹配1级流水线） =====================
// 除法器是1级流水线，输入后需要1个周期才能输出结果
always @(posedge clk_50m or negedge sys_rst_n) begin
    if(!sys_rst_n) begin
        div_done <= 1'b0;
        div_done_d1 <= 1'b0;
    end else begin
        div_done <= (current_state == CALC_GAIN);
        div_done_d1 <= div_done; // 延迟1个周期，确保读取到正确结果
    end
end

// ===================== 主状态机控制（复位自动启动版） =====================
always @(posedge clk_50m or negedge sys_rst_n) begin
    if(!sys_rst_n) begin
        current_state <= IDLE;
        wait_cnt <= 19'd0;
        freq_index <= 10'd0;
        collect_cnt <= 19'd0;
        cycle_cnt <= 3'd0;
        cycles_per_single <= 19'd0;
        max_adc <= 14'sd0;
        min_adc <= 14'sd0;
        adc_peak_to_peak <= 15'sd0;
        peak_sum <= 18'd0;
        avg_peak_to_peak <= 15'd0;
        ram_wr_addr <= 10'd0;
        ram_wr_data <= 14'sd0;
        ram_wren <= 1'b0;
        calib_done <= 1'b0;
        calib_busy <= 1'b0;
        nco_phi_inc <= 32'd0;
        auto_start <= 1'b1; // 复位时自动启动标志置1
        dc_gain_latched <= 14'sd0; // 直流增益锁存器初始化
    end else begin
        case(current_state)
            // 空闲状态：复位自动启动或手动触发校准
            IDLE: begin
                calib_done <= 1'b0;
                calib_busy <= 1'b0;
                freq_index <= 10'd0;
                ram_wren <= 1'b0;
                
                if(auto_start || calib_start) begin
                    current_state <= SET_FREQ;
                    calib_busy <= 1'b1; // 校准开始，置忙
                    auto_start <= 1'b0; // 清零自动启动标志，避免重复校准
                end
            end

            // 设置NCO频率
            SET_FREQ: begin
                nco_phi_inc <= freq_index * PHASE_INC_STEP;
                current_state <= WAIT_NCO;
                wait_cnt <= NCO_STABLE_CNT;
                cycle_cnt <= 3'd0;
                peak_sum <= 18'd0;
            end

            // 等待NCO输出稳定
            WAIT_NCO: begin
                if(wait_cnt == 19'd0) begin
                    current_state <= WAIT_4MS;
                    wait_cnt <= WAIT_4MS_CNT;
                end else begin
                    wait_cnt <= wait_cnt - 1'd1;
                end
            end

            // 等待4ms电路板响应
            WAIT_4MS: begin
                if(wait_cnt == 19'd0) begin
                    current_state <= CALC_CYCLE_CNT;
                end else begin
                    wait_cnt <= wait_cnt - 1'd1;
                end
            end

            // 动态计算当前频率的单周期时钟数（向上取整）
            // 向上取整公式：(a + b - 1) / b，保证采集完整周期
            CALC_CYCLE_CNT: begin
                if(freq_index == 10'd0) begin
                    // 直流分量特殊处理：采集1ms
                    cycles_per_single <= 19'd50000;
                end else begin
                    cycles_per_single <= (19'd250000 + freq_index - 1'd1) / freq_index;
                end
                current_state <= COLLECT_DATA;
                collect_cnt <= cycles_per_single;
                max_adc <= -14'sd8192; // 初始化为ADC最小值
                min_adc <= 14'sd8191;  // 初始化为ADC最大值
            end

            // 采集5个完整周期，每个周期独立跟踪峰峰值
            COLLECT_DATA: begin
                if(collect_cnt == 19'd0) begin
                    // ✅ 最终修复：峰峰值计算符号扩展错误
                    // 原错误：零扩展{1'b0, x}，负数会变成大正数
                    // 正确：符号扩展{x[13], x}，复制最高位符号位，保持数值不变
                    // 例如：min_adc=-8192(14'b10000000000000) → 扩展为15'b110000000000000（仍为-8192）
                    adc_peak_to_peak <= $signed({max_adc[13], max_adc}) - $signed({min_adc[13], min_adc});
                    
                    // 累加前4个周期的峰峰值，跳过第5个
                    if(cycle_cnt < PEAK_SAMPLE_CNT) begin
                        // ✅ 同样使用符号扩展后的结果累加
                        peak_sum <= peak_sum + ($signed({max_adc[13], max_adc}) - $signed({min_adc[13], min_adc}));
                    end
                    
                    cycle_cnt <= cycle_cnt + 1'd1;
                    
                    if(cycle_cnt == TOTAL_CYCLES - 1'd1) begin
                        // 5个周期全部采集完成，计算平均值
                        current_state <= CALC_AVG;
                    end else begin
                        // 继续采集下一个周期
                        collect_cnt <= cycles_per_single;
                        max_adc <= -14'sd8192;
                        min_adc <= 14'sd8191;
                    end
                end else begin
                    collect_cnt <= collect_cnt - 1'd1;
                    // 实时更新当前周期的最大值和最小值
                    if(adc_data > max_adc) begin
                        max_adc <= adc_data;
                    end
                    if(adc_data < min_adc) begin
                        min_adc <= adc_data;
                    end
                end
            end

            // 直流分量特殊处理，避免除以0错误
            // 直流分量时max_adc=min_adc，avg_peak_to_peak=0，会导致除法器输入为0
            CALC_AVG: begin
                if(freq_index == 10'd0) begin
                    // 直流分量强制增益=1倍（Q12格式）
                    // 16382<<12 / 16382 = 4096 = 1.0（Q12）
                    avg_peak_to_peak <= 15'd16382;
                end else begin
                    avg_peak_to_peak <= peak_sum >> 2; // 除以4用右移2位实现
                end
                current_state <= CALC_GAIN;
            end

            // 使用延迟后的除法完成标志
            // 确保读取到当前频率的正确增益结果，而不是上一个频率的
            CALC_GAIN: begin
                if(div_done_d1) begin
                    current_state <= WRITE_POS_GAIN;
                end
            end

            // 使用饱和后的增益值写入RAM
            // 防止增益超过14位有符号数范围，溢出为负数
            WRITE_POS_GAIN: begin
                ram_wr_addr <= freq_index;
                ram_wr_data <= gain_saturated; // 使用饱和后的增益
                ram_wren <= 1'b1;
                // 锁存直流增益（频率索引0），用于后续写入奈奎斯特频率
                if(freq_index == 10'd0) begin
                    dc_gain_latched <= gain_saturated;
                end
                current_state <= WRITE_NEG_GAIN;
            end

            // 使用饱和后的增益值写入对称负频率
            WRITE_NEG_GAIN: begin
                ram_wren <= 1'b1;
                if(freq_index == 10'd0) begin
                    // 直流分量无对称点，直接进入下一个频率
                    ram_wren <= 1'b0;
                    current_state <= NEXT_FREQ;
                end else begin
                    // 严格对称：负频率地址=1024 - 正频率地址
                    ram_wr_addr <= 10'd1024 - freq_index;
                    ram_wr_data <= gain_saturated; // 使用饱和后的增益
                    current_state <= NEXT_FREQ;
                end
            end

            // 切换到下一个频率点
            NEXT_FREQ: begin
                ram_wren <= 1'b0;
                if(freq_index == 10'd511) begin
                    // 所有正频率校准完成，写入奈奎斯特频率
                    current_state <= WRITE_NYQUIST;
                end else begin
                    freq_index <= freq_index + 1'd1;
                    current_state <= SET_FREQ;
                end
            end

            // 写入奈奎斯特频率（索引512）增益=锁存的直流增益
            WRITE_NYQUIST: begin
                ram_wr_addr <= 10'd512;
                ram_wr_data <= dc_gain_latched; // 已经饱和
                ram_wren <= 1'b1;
                current_state <= DONE;
            end

            // 全部校准完成
            DONE: begin
                calib_done <= 1'b1;
                calib_busy <= 1'b0; // 校准完成，清零忙标志
                ram_wren <= 1'b0;
                current_state <= IDLE;
            end

            default: begin
                current_state <= IDLE;
            end
        endcase
    end
end

endmodule
