// ==========================================================
// IFFT数据读取与逆变换控制模块 (精简版)
// 功能：检测频域增益校正完成 → 等待1帧数据稳定 → 读取校正后RAM → 送入IFFT核逆变换
// 约束：100%保留IP核原生时序，兼容Verilog-2001语法标准
// 时钟：204.8kHz 系统时钟
// ==========================================================
module ifft_reader (
    input         clk_204k,         // 系统时钟 204.8kHz
    input         sys_rst_n_sync,   // 低电平有效同步复位信号
    
    // 增益校正结果RAM 读接口
    output reg    ram_rd_en,        // 结果RAM读使能信号
    output reg [9:0] ram_rd_addr,   // 结果RAM读地址(10bit, 1024点)
    input  signed [13:0] ram_real_out, // RAM输出：频域校正后实部数据
    input  signed [13:0] ram_imag_out, // RAM输出：频域校正后虚部数据
    
    // 频域处理完成标志
    input         mult_done,        // 频域写入标志：高=写入中，低=写入完成
    
    // FFT块浮点指数信号
    input  [5:0]  fft_exp,          // FFT输出块浮点指数
    input         fft_exp_valid,    // FFT指数有效标志
    
    // IFFT工作状态接口
    output reg    ifft_busy,        // IFFT忙标志：高=正在处理
    output reg    ifft_done,        // IFFT完成标志：高=逆变换完成
    
    // IFFT时域输出接口(20位有符号数)
    output reg signed [19:0] ifft_real_out, // 逆变换输出：时域实部
    output reg signed [19:0] ifft_imag_out, // 逆变换输出：时域虚部
    output reg    ifft_valid        // 时域输出数据有效标志
);

// ===================== 核心参数定义 =====================
localparam FFT_POINT    = 11'd1024;  // FFT/IFFT变换点数：1024点
localparam EXP_WIDTH    = 6;         // 块浮点指数位宽
localparam SCALE_DIV_N  = 5'sd10;    // 固定缩放参数(1024点IFFT归一化用)

// ===================== IFFT IP核 信号接口 =====================
wire        ifft_sink_ready;         // IFFT核就绪信号(可接收数据)
wire        ifft_source_valid;       // IFFT核输出有效信号
wire        ifft_source_sop;         // IFFT输出帧起始标志
wire        ifft_source_eop;         // IFFT输出帧结束标志
wire signed [13:0] ifft_source_real; // IFFT核输出：时域实部
wire signed [13:0] ifft_source_imag; // IFFT核输出：时域虚部
wire signed [EXP_WIDTH-1:0] ifft_source_exp; // IFFT输出块浮点指数
wire [1:0]  ifft_source_error;       // IFFT核错误标志

reg         ifft_sink_valid;         // 向IFFT核发送：数据有效
reg         ifft_sink_sop;           // 向IFFT核发送：帧起始
reg         ifft_sink_eop;           // 向IFFT核发送：帧结束
reg signed [13:0] ifft_sink_real;    // 向IFFT核发送：频域实部
reg signed [13:0] ifft_sink_imag;    // 向IFFT核发送：频域虚部

// ===================== 状态机 状态定义 =====================
localparam IDLE          = 3'd0; // 空闲状态：等待启动信号
localparam WAIT_1FRAME   = 3'd1; // 等待1帧：保证频域数据完全稳定
localparam READ_RAM      = 3'd2; // 读取RAM：读取校正后的频域数据
localparam WAIT_IFFT     = 3'd3; // 等待IFFT：等待IP核开始输出数据
localparam OUTPUT        = 3'd4; // 数据输出：IFFT结果缩放+饱和输出
localparam DONE          = 3'd5; // 转换完成：状态复位

reg [2:0] current_state;  // 状态机当前状态寄存器

// ===================== 计数寄存器 =====================
reg [10:0] ram_read_cnt;     // RAM读取地址计数器
reg [9:0]  ifft_output_cnt;  // IFFT输出数据计数器
reg [9:0]  wait_frame_cnt;   // 1帧等待计数器

// ===================== 控制与运算寄存器 =====================
reg         ifft_start_latch;    // IFFT启动锁存标志
reg signed [5:0]   fft_exp_latched; // 锁存FFT块浮点指数
reg signed [10:0] total_shift;      // 总移位位宽(指数运算)
reg signed [31:0] scaled_real;       // 实部缩放中间值
reg signed [31:0] scaled_imag;       // 虚部缩放中间值

// ===================== mult_done 下降沿检测 =====================
reg mult_done_d1;                      // 打拍寄存器
wire ram_write_done_internal;          // RAM写入完成标志(下降沿有效)

assign ram_write_done_internal = mult_done_d1 && !mult_done;

// ==========================================================
// 信号同步与启动锁存
// 功能：检测频域写入完成，锁存FFT指数，产生IFFT启动信号
// ==========================================================
always @(posedge clk_204k or negedge sys_rst_n_sync) begin
    if (!sys_rst_n_sync) begin
        mult_done_d1       <= 1'b0;
        ifft_start_latch   <= 1'b0;
        fft_exp_latched    <= 6'sd0;
    end 
    else begin
        mult_done_d1 <= mult_done;
        
        // 条件：频域写入完成 + 指数有效 + 模块空闲 → 锁存启动信号
        if (ram_write_done_internal && fft_exp_valid && current_state == IDLE) begin
            ifft_start_latch <= 1'b1;
            fft_exp_latched   <= $signed(fft_exp);
        end 
        // 进入读RAM状态后，清除启动锁存
        else if (current_state == READ_RAM) begin
            ifft_start_latch <= 1'b0;
            // ===================== 【唯一修改】 =====================
            // IFFT开始运转时，重新读取最新的FFT指数，其余代码完全不变
            if(fft_exp_valid) begin
                fft_exp_latched <= $signed(fft_exp);
            end
            // ========================================================
        end
    end
end

// ==========================================================
// 主状态机控制逻辑
// 功能：控制整个IFFT读取、变换、输出的全流程
// ==========================================================
always @(posedge clk_204k or negedge sys_rst_n_sync) begin
    if (!sys_rst_n_sync) begin
        // 复位初始化所有寄存器
        current_state    <= IDLE;
        ram_rd_en        <= 1'b0;
        ram_rd_addr      <= 10'd0;
        ram_read_cnt     <= 11'd0;
        ifft_sink_valid  <= 1'b0;
        ifft_sink_sop    <= 1'b0;
        ifft_sink_eop    <= 1'b0;
        ifft_sink_real   <= 14'sd0;
        ifft_sink_imag   <= 14'sd0;
        ifft_real_out    <= 20'sd0;
        ifft_imag_out    <= 20'sd0;
        ifft_valid       <= 1'b0;
        ifft_output_cnt  <= 10'd0;
        ifft_busy        <= 1'b0;
        ifft_done        <= 1'b0;
        total_shift      <= 11'sd0;
        scaled_real      <= 32'sd0;
        scaled_imag      <= 32'sd0;
        wait_frame_cnt   <= 10'd0;
    end 
    else if (ifft_source_error != 2'b00 && current_state == IDLE) begin
        // IFFT核报错，强制复位到空闲状态
        current_state <= IDLE;
        ram_rd_en     <= 1'b0;
        ram_read_cnt  <= 11'd0;
        ifft_sink_valid <= 1'b0;
        ifft_busy      <= 1'b0;
        ifft_done      <= 1'b0;
    end 
    else begin
        case (current_state)
            // 空闲状态：等待启动锁存信号
            IDLE: begin
                ifft_busy <= 1'b0;
                ifft_done <= 1'b0;
                ram_rd_en <= 1'b0;
                ram_read_cnt <= 11'd0;
                ifft_sink_valid <= 1'b0;
                ifft_sink_sop <= 1'b0;
                ifft_sink_eop <= 1'b0;
                wait_frame_cnt <= 10'd0;
                
                if (ifft_start_latch) begin
                    current_state <= WAIT_1FRAME;
                    ifft_busy <= 1'b1;
                end
            end
            
            // 等待1帧：确保频域数据稳定后再读取
            WAIT_1FRAME: begin
                if (wait_frame_cnt == FFT_POINT - 1'd1) begin
                    // 等待完成，启动RAM读取
                    current_state <= READ_RAM;
                    ram_rd_en <= 1'b1;
                    ram_rd_addr <= 10'd0;
                    ram_read_cnt <= 11'd1;
                end
                else begin
                    wait_frame_cnt <= wait_frame_cnt + 1'd1;
                end
            end
            
            // 读取RAM：逐点读取频域数据，送入IFFT核
            READ_RAM: begin
                if (ifft_sink_ready) begin
                    ifft_sink_valid <= ram_rd_en;
                    ifft_sink_sop <= (ram_read_cnt == 11'd1);
                    ifft_sink_eop <= (ram_read_cnt == FFT_POINT);
                    ifft_sink_real <= ram_real_out;
                    ifft_sink_imag <= ram_imag_out;
                    
                    if (ram_read_cnt < FFT_POINT) begin
                        ram_rd_en <= 1'b1;
                        ram_rd_addr <= ram_read_cnt[9:0];
                        ram_read_cnt <= ram_read_cnt + 1'd1;
                    end 
                    else begin
                        ram_rd_en <= 1'b0;
                        if (ifft_sink_eop && ifft_sink_valid) begin
                            current_state <= WAIT_IFFT;
                            ifft_sink_valid <= 1'b0;
                            ifft_sink_sop <= 1'b0;
                            ifft_sink_eop <= 1'b0;
                        end
                    end
                end
            end
            
            // 等待IFFT：等待IP核完成逆变换，开始输出数据
            WAIT_IFFT: begin
                ram_rd_en <= 1'b0;
                ifft_sink_valid <= 1'b0;
                ifft_sink_sop <= 1'b0;
                ifft_sink_eop <= 1'b0;
                
                if (ifft_source_sop && ifft_source_valid) begin
                    current_state <= OUTPUT;
                end
            end
            
            // 数据输出：IFFT结果缩放、饱和处理后输出
            OUTPUT: begin
                if (ifft_source_valid) begin
                    // 计算总移位位宽
                    total_shift  <= fft_exp_latched + ifft_source_exp + SCALE_DIV_N;
                    
                    scaled_real = $signed(ifft_source_real);
                    scaled_imag = $signed(ifft_source_imag);
                    
                    // 移位缩放：左移/右移
                    if (total_shift > 0) begin
                        scaled_real = scaled_real >>> total_shift;
                        scaled_imag = scaled_imag >>> total_shift;
                    end else begin
                        scaled_real = scaled_real <<< (-total_shift);
                        scaled_imag = scaled_imag <<< (-total_shift);
                    end
                    
                    // 20位有符号数饱和输出
                    ifft_real_out <= (scaled_real > 20'sh7FFFF) ? 20'sh7FFFF :
                                    (scaled_real < 20'sh80000) ? 20'sh80000 : scaled_real[19:0];
                    ifft_imag_out <= (scaled_imag > 20'sh7FFFF) ? 20'sh7FFFF :
                                    (scaled_imag < 20'sh80000) ? 20'sh80000 : scaled_imag[19:0];
                    
                    ifft_valid <= 1'b1;
                    ifft_output_cnt <= ifft_output_cnt + 1'd1;
                    
                    // 检测帧结束，切换状态
                    if (ifft_source_eop) begin
                        current_state <= DONE;
                    end
                end
                else begin
                    ifft_valid <= 1'b0;
                end
            end
            
            // 完成状态：输出完成标志，复位到空闲
            DONE: begin
                ifft_valid <= 1'b0;
                ifft_done <= 1'b1;
                ifft_output_cnt <= 10'd0;
                current_state <= IDLE;
            end
            
            // 默认状态：异常时回到空闲
            default: begin
                current_state <= IDLE;
            end
        endcase
    end
end

// ==========================================================
// IFFT IP核 例化
// 配置：inverse=1 工作在IFFT逆变换模式
// ==========================================================
fft ifft_inst (
	.clk          (clk_204k),       // IFFT核时钟
	.reset_n      (sys_rst_n_sync),  // 同步复位
	.sink_valid   (ifft_sink_valid),      // 输入数据有效
	.sink_ready   (ifft_sink_ready),      // 核就绪信号
	.sink_error   (2'b00),           // 输入错误(固定无错)
	.sink_sop     (ifft_sink_sop),        // 输入帧起始
	.sink_eop     (ifft_sink_eop),        // 输入帧结束
	.sink_real    (ifft_sink_real),        // 输入实部
	.sink_imag    (ifft_sink_imag),        // 输入虚部
	.inverse      (1'b1),            // 1=IFFT模式, 0=FFT模式
	.source_valid (ifft_source_valid),// 输出数据有效
	.source_ready (1'b1),            // 输出就绪(固定有效)
	.source_error (ifft_source_error),// 输出错误标志
	.source_sop   (ifft_source_sop),  // 输出帧起始
	.source_eop   (ifft_source_eop),  // 输出帧结束
	.source_real  (ifft_source_real), // 输出实部
	.source_imag  (ifft_source_imag), // 输出虚部
	.source_exp   (ifft_source_exp)   // 输出块浮点指数
);

endmodule
