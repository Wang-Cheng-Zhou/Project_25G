// ==========================================================
// FFT峰值检测与RAM控制模块（最终修复频谱错位版）
// 功能：1024点FFT分析、频谱峰值检测、频率计算、时序对齐RAM写入
// 配置：硬件时钟 204.8kHz | ADC采样率 204.8kHz | 频率分辨率 200Hz
// 仿真加速：仿真时使用204.8MHz时钟，不影响逻辑功能
// 最终修复：彻底解决RAM写入地址整体偏移+1位的问题
// ==========================================================
module fft_ram_ctrl (
    input         clk_204k,          // 硬件时钟 204800Hz（仿真时用204.8MHz加速）
    input         sys_rst_n_ext,     // 外部异步复位(低有效)
    input  signed [13:0] adc_data,   // 14位ADC采样输入
    output reg [31:0] freq_out,      // 输出频率(Hz)
    output reg    result_valid,      // 频率有效标志

    // RAM读写接口
    input         ram_rd_en,         // RAM读使能
    input  [9:0]  ram_rd_addr,       // RAM读地址
    output signed [13:0] ram_real_out,  // RAM实部输出
    output signed [13:0] ram_imag_out,  // RAM虚部输出

    // IFFT接口
    output reg    ram_write_allow,   // RAM写入标志
    output reg    sys_rst_n_sync,    // 同步复位
    output reg [5:0] fft_exp,        // FFT块浮点指数
    output reg    fft_exp_valid      // 指数有效标志
);

// ===================== 核心参数 =====================
localparam FFT_POINT      = 10'd1024;    // FFT变换点数
localparam FFT_HALF       = 9'd511;      // 有效正频率范围（0~511）
localparam ERROR_CNT_MAX  = 4'd15;       // FFT错误自动复位阈值
localparam SAMPLE_FREQ    = 32'd204800;  // ADC采样率 204.8kHz
localparam FREQ_RES       = 32'd200;     // 频率分辨率 200Hz
localparam SKIP_FRAMES    = 2'd2;        // 上电稳定跳帧数

// ===================== FFT IP接口 =====================
wire        fft_sink_ready;
wire        fft_source_valid;
wire        fft_source_sop;
wire        fft_source_eop;
wire signed [13:0] fft_source_real;
wire signed [13:0] fft_source_imag;
wire signed [5:0]  fft_source_exp;
wire [1:0]  fft_source_error;

// ===================== 控制信号 =====================
reg sys_rst_n_sync1;
reg [3:0] error_cnt;
reg [1:0] frame_cnt;

reg  [9:0] input_cnt;
reg        sink_valid;
reg        sink_sop;
reg        sink_eop;

// 幅值计算相关信号（对齐1级乘法器流水线）
wire [29:0] real_sq;              // 实部平方（乘法器输出，延迟1拍）
wire [29:0] imag_sq;              // 虚部平方（乘法器输出，延迟1拍）
reg  [29:0] real_sq_d1;           // 实部平方打拍
reg  [29:0] imag_sq_d1;           // 虚部平方打拍
reg  [5:0]  fft_exp_d1;           // 指数打拍1
reg  [5:0]  fft_exp_d2;           // 指数打拍2
reg         fft_valid_d1;          // 有效信号打拍1
reg         fft_valid_d2;          // 有效信号打拍2
reg  [9:0]  fft_index_d1;          // 索引打拍1
reg  [9:0]  fft_index_d2;          // 索引打拍2（与幅值对齐）
reg  [57:0] current_amp_sq;        // 最终幅值平方（总延迟2拍）

reg  [9:0]  output_cnt;            // FFT输出原始索引
reg  [9:0]  output_cnt_d1;         // 索引打拍1
reg  [9:0]  output_cnt_d2;         // 索引打拍2（与幅值对齐）

reg  [57:0] max_amp_sq;
reg  [9:0]  peak_index;
reg        peak_found;

// RAM写入控制信号（时序对齐版）
reg  [9:0]  ram_wr_addr;
reg         ram_real_wren;
reg         ram_imag_wren;
wire [9:0]  ram_real_addr;
wire [9:0]  ram_imag_addr;

reg [9:0]  last_peak_index;
reg        ram_write_pending;
reg [1:0]  skip_frame_cnt;
reg        skip_current_frame;
reg        next_skip_current_frame;
reg        ram_writing;

// ==========================================================
// 复位同步 + FFT错误自动复位
// ==========================================================
always @(posedge clk_204k or negedge sys_rst_n_ext) begin
    if (!sys_rst_n_ext) begin
        error_cnt      <= 4'd0;
        sys_rst_n_sync1<= 1'b0;
        sys_rst_n_sync <= 1'b0;
        frame_cnt      <= 2'd0;
    end else if (fft_source_error != 2'b00) begin
        error_cnt <= error_cnt + 1'd1;
        if (error_cnt == ERROR_CNT_MAX) begin
            sys_rst_n_sync1 <= 1'b0;
            sys_rst_n_sync  <= 1'b0;
            error_cnt       <= 4'd0;
            frame_cnt       <= 2'd0;
        end
    end else begin
        error_cnt       <= 4'd0;
        sys_rst_n_sync1 <= 1'b1;
        sys_rst_n_sync  <= sys_rst_n_sync1;  
        
        if (fft_source_eop && frame_cnt < SKIP_FRAMES) begin
            frame_cnt <= frame_cnt + 1'd1;
        end
    end
end

// ==========================================================
// FFT输入时序控制
// ==========================================================
always @(posedge clk_204k or negedge sys_rst_n_sync) begin
    if (!sys_rst_n_sync) begin
        input_cnt  <= 10'd0;
        sink_valid <= 1'b0;
        sink_sop   <= 1'b0;
        sink_eop   <= 1'b0;
    end else begin
        sink_valid <= 1'b1;
        if (fft_sink_ready) begin
            input_cnt <= input_cnt + 1'd1;
            sink_sop <= (input_cnt == 10'd0);
            sink_eop <= (input_cnt == FFT_POINT - 1'd1);
        end
    end
end

// ==========================================================
// FFT IP例化 (正向FFT)
// ==========================================================
fft u0 (
	.clk          (clk_204k),       
	.reset_n      (sys_rst_n_sync),  
	.sink_valid   (sink_valid),      
	.sink_ready   (fft_sink_ready),  
	.sink_error   (2'b00),           
	.sink_sop     (sink_sop),        
	.sink_eop     (sink_eop),        
	.sink_real    (adc_data),        
	.sink_imag    (14'sd0),          
	.inverse      (1'b0),            
	.source_valid (fft_source_valid),
	.source_ready (1'b1),            
	.source_error (fft_source_error),
	.source_sop   (fft_source_sop),  
	.source_eop   (fft_source_eop),  
	.source_real  (fft_source_real), 
	.source_imag  (fft_source_imag), 
	.source_exp   (fft_source_exp)   
);

// ==========================================================
// 实部平方计算（使用你配置的1级流水线LPM_MULT）
// ==========================================================
mult_fft mult_real_inst (
	.clock ( clk_204k ),
	.dataa ( fft_source_real ),
	.result ( real_sq )
);

// ==========================================================
// 虚部平方计算（相同配置的1级流水线LPM_MULT）
// ==========================================================
mult_fft mult_imag_inst (
	.clock ( clk_204k ),
	.dataa ( fft_source_imag ),
	.result ( imag_sq )
);

// ==========================================================
// 全局时序打拍（解决所有错位问题的核心）
// ==========================================================
always @(posedge clk_204k or negedge sys_rst_n_sync) begin
    if (!sys_rst_n_sync) begin
        // 幅值计算打拍
        real_sq_d1 <= 30'd0;
        imag_sq_d1 <= 30'd0;
        fft_exp_d1 <= 6'd0;
        fft_exp_d2 <= 6'd0;
        fft_valid_d1 <= 1'b0;
        fft_valid_d2 <= 1'b0;
        fft_index_d1 <= 10'd0;
        fft_index_d2 <= 10'd0;
        
        // FFT输出索引打拍
        output_cnt <= 10'd0;
        output_cnt_d1 <= 10'd0;
        output_cnt_d2 <= 10'd0;
    end else begin
        // 第一级打拍（对齐乘法器1级流水线）
        real_sq_d1 <= real_sq;
        imag_sq_d1 <= imag_sq;
        fft_exp_d1 <= fft_source_exp;
        fft_valid_d1 <= fft_source_valid;
        fft_index_d1 <= output_cnt;
        
        // 第二级打拍（对齐加法和指数缩放）
        fft_exp_d2 <= fft_exp_d1;
        fft_valid_d2 <= fft_valid_d1;
        fft_index_d2 <= fft_index_d1;
        
        // FFT输出索引计数（全局唯一基准）
        if (fft_source_valid) begin
            output_cnt <= fft_source_sop ? 10'd0 : output_cnt + 1'd1;
        end
        output_cnt_d1 <= output_cnt;
        output_cnt_d2 <= output_cnt_d1;
    end
end

// ==========================================================
// 幅值平方计算 + 块浮点缩放（总延迟2拍）
// ==========================================================
always @(posedge clk_204k or negedge sys_rst_n_sync) begin
    if (!sys_rst_n_sync) begin
        current_amp_sq <= 58'd0;
    end else if (fft_valid_d1) begin
        // 实部平方+虚部平方 + 块浮点指数缩放
        current_amp_sq <= ({28'd0, real_sq_d1} + {28'd0, imag_sq_d1}) << (2 * (-$signed(fft_exp_d2)));
    end
end

// ==========================================================
// 频谱峰值检测（与幅值同步，使用延迟2拍的索引）
// ==========================================================
always @(posedge clk_204k or negedge sys_rst_n_sync) begin
    if (!sys_rst_n_sync) begin
        max_amp_sq <= 58'd0;
        peak_index <= 10'd0;
        peak_found <= 1'b0;
    end else if (fft_valid_d2 && frame_cnt == SKIP_FRAMES) begin
        if (fft_index_d2 == 10'd0) begin
            max_amp_sq <= current_amp_sq;
            peak_index <= 10'd0;
            peak_found <= 1'b0;
        end
        else if (fft_index_d2 <= FFT_HALF) begin
            if (current_amp_sq > max_amp_sq) begin
                max_amp_sq <= current_amp_sq;
                peak_index <= fft_index_d2;
            end
            peak_found <= (fft_index_d2 == FFT_HALF);
        end
        else begin
            peak_found <= 1'b0;
        end
    end else begin
        peak_found <= 1'b0;
    end
end

// ==========================================================
// 频率计算输出
// ==========================================================
always @(posedge clk_204k or negedge sys_rst_n_sync) begin
    if (!sys_rst_n_sync) begin
        freq_out     <= 32'd0;
        result_valid <= 1'b0;
    end else if (peak_found) begin
        freq_out     <= peak_index * FREQ_RES;
        result_valid <= 1'b1;
    end else begin
        result_valid <= 1'b0;
    end
end

// ==========================================================
// 频率检测 + RAM写入控制
// ==========================================================
always @(posedge clk_204k or negedge sys_rst_n_sync) begin
    if (!sys_rst_n_sync) begin
        last_peak_index        <= 10'd0;
        ram_write_pending      <= 1'b1;
        skip_frame_cnt         <= SKIP_FRAMES;
        skip_current_frame     <= 1'b1;
        next_skip_current_frame<= 1'b1;
        ram_writing            <= 1'b0;
    end 
    else if (fft_source_eop && fft_source_valid && frame_cnt == SKIP_FRAMES) begin
        skip_current_frame <= next_skip_current_frame;
        if (skip_frame_cnt > 2'd0) begin
            skip_frame_cnt <= skip_frame_cnt - 1'd1;
            next_skip_current_frame <= 1'b1;
        end else begin
            next_skip_current_frame <= 1'b0;
        end
    end
    else if (peak_found && frame_cnt == SKIP_FRAMES && !ram_writing) begin
        if ((last_peak_index == 10'd0) || (peak_index != last_peak_index)) begin
            last_peak_index      <= peak_index;
            ram_write_pending    <= 1'b1;
            skip_frame_cnt       <= SKIP_FRAMES;
            next_skip_current_frame <= 1'b1;
        end
    end
    else if (fft_source_sop && fft_source_valid && !skip_current_frame && ram_write_pending) begin
        ram_writing <= 1'b1;
    end
    else if (ram_writing && fft_source_valid && ram_wr_addr == FFT_POINT - 1'd1) begin
        ram_write_pending <= 1'b0;
        ram_writing       <= 1'b0;
    end
end

// ==========================================================
// 【最终修复】RAM写时序控制（彻底解决偏移+1位问题）
// 核心修改：
// 1. 直接使用原始FFT输出数据写入RAM，去掉额外打拍
// 2. 使用原始fft_source_sop触发写入，地址从0开始
// 3. ram_wr_addr与output_cnt完全同步，一一对应
// ==========================================================
always @(posedge clk_204k or negedge sys_rst_n_sync) begin
    if (!sys_rst_n_sync) begin
        ram_wr_addr    <= 10'd0;
        ram_real_wren  <= 1'b0;
        ram_imag_wren  <= 1'b0;
        ram_write_allow<= 1'b0;
    end 
    // 检测到FFT帧起始，且需要写入RAM时，初始化地址和写使能
    else if (fft_source_sop && fft_source_valid) begin
        if (!skip_current_frame && ram_write_pending && !ram_writing) begin
            ram_wr_addr    <= 10'd0;          // 地址从0开始
            ram_real_wren  <= 1'b1;           // 立即开启写使能
            ram_imag_wren  <= 1'b1;
            ram_write_allow<= 1'b1;
        end else begin
            ram_real_wren  <= 1'b0;
            ram_imag_wren  <= 1'b0;
            ram_write_allow<= 1'b0;
        end
    end
    // 写入过程中，地址与FFT输出同步递增
    // ✅ 修复：先判断最后一个地址，再递增，保证时序完全正确
    else if (ram_write_allow && fft_source_valid) begin
        if (ram_wr_addr == FFT_POINT - 1'd1) begin
            ram_real_wren  <= 1'b0;
            ram_imag_wren  <= 1'b0;
            ram_write_allow<= 1'b0;
        end else begin
            ram_wr_addr <= ram_wr_addr + 1'd1;
        end
    end
    else begin
        ram_real_wren  <= 1'b0;
        ram_imag_wren  <= 1'b0;
    end
end

// ==========================================================
// RAM地址仲裁 (读写互斥)
// ==========================================================
assign ram_real_addr = ram_rd_en ? ram_rd_addr : ram_wr_addr;
assign ram_imag_addr = ram_rd_en ? ram_rd_addr : ram_wr_addr;

// ==========================================================
// 实部RAM例化（直接写入原始FFT输出数据，无额外延迟）
// ==========================================================
ram_fft ram_real_inst (
    .address ( ram_real_addr ),
    .clock   ( clk_204k ),
    .data    ( fft_source_real ),  // 直接使用FFT输出，去掉打拍
    .wren    ( ram_real_wren ),
    .q       ( ram_real_out )
);

// ==========================================================
// 虚部RAM例化（直接写入原始FFT输出数据，无额外延迟）
// ==========================================================
ram_fft ram_imag_inst (
    .address ( ram_imag_addr ),
    .clock   ( clk_204k ),
    .data    ( fft_source_imag ),  // 直接使用FFT输出，去掉打拍
    .wren    ( ram_imag_wren ),
    .q       ( ram_imag_out )
);

// ==========================================================
// FFT指数锁存（与RAM写入同步）
// ==========================================================
always @(posedge clk_204k or negedge sys_rst_n_sync) begin
    if (!sys_rst_n_sync) begin
        fft_exp <= 6'd0;
        fft_exp_valid <= 1'b0;
    end 
    else if (fft_source_sop && fft_source_valid && !skip_current_frame && ram_write_pending && !ram_writing) begin
        fft_exp <= fft_source_exp;
        fft_exp_valid <= 1'b1;
    end
end

endmodule
