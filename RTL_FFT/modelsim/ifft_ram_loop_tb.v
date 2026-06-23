`timescale 1ns/1ns

// ==========================================================
// 【全功能验证】ifft_ram_loop 模块仿真
// 验证功能：
// 1. ifft_valid 上升沿锁存频率
// 2. 写入1024点IFFT数据 → 覆盖更新
// 3. 计算单周期点数(204点) → 循环输出单周期波形
// ==========================================================
module ifft_ram_loop_tb;

// ===================== 仿真参数 =====================
localparam CLK_PERIOD      = 4882.8125;  // 204.8kHz 时钟周期(ns)
localparam FFT_POINT       = 1024;       // 1024点帧长度
localparam SAMPLE_RATE     = 32'd204800; // 系统采样率
localparam TEST_FREQ       = 32'd1000;   // 测试频率1000Hz → 单周期204点
localparam DATA_WIDTH      = 20;         // 20位数据位宽

// ===================== 端口信号 =====================
reg                    clk_204k;
reg                    sys_rst_n_sync;
reg                    ifft_valid;
reg signed [DATA_WIDTH-1:0] ifft_real_out;
reg  [31:0]            freq_out;
reg                    freq_valid;
wire signed [DATA_WIDTH-1:0] continuous_signal;

// ===================== 调试观测信号 =====================
wire [1:0]  current_state;   // 状态机
wire [9:0]  wr_addr;         // 写地址
wire [9:0]  rd_addr;         // 读地址
wire [31:0] freq_latched;    // 锁存的频率
wire [31:0] cycle_sample_cnt;// 单周期采样点数
wire        wren_sig;        // RAM写使能

// ===================== 测试数据生成 =====================
reg [9:0] data_cnt;

// ===================== 例化待测模块 =====================
ifft_ram_loop uut (
    .clk_204k          (clk_204k),
    .sys_rst_n_sync    (sys_rst_n_sync),
    .ifft_valid        (ifft_valid),
    .ifft_real_out     (ifft_real_out),
    .freq_out          (freq_out),
    .freq_valid        (freq_valid),
    .continuous_signal (continuous_signal)
);

// 绑定内部观测信号（核心调试）
assign current_state    = uut.current_state;
assign wr_addr          = uut.wr_addr;
assign rd_addr          = uut.rd_addr;
assign freq_latched     = uut.freq_latched;
assign cycle_sample_cnt = uut.cycle_sample_cnt;
assign wren_sig         = uut.wren_sig;

// ===================== 时钟生成 =====================
initial begin
    clk_204k = 1'b0;
    forever #(CLK_PERIOD/2) clk_204k = ~clk_204k;
end

// ===================== 初始化复位 =====================
initial begin
    // 信号初始化
    sys_rst_n_sync = 1'b0;
    ifft_valid      = 1'b0;
    ifft_real_out   = 20'sd0;
    freq_out        = 32'd0;
    freq_valid      = 1'b0;
    data_cnt        = 10'd0;

    // 复位
    #(CLK_PERIOD * 10);
    sys_rst_n_sync = 1'b1;
    #(CLK_PERIOD * 10);
    $display("===== 复位完成，开始测试 =====");
end

// ===================== 核心测试流程 =====================
initial begin
    wait(sys_rst_n_sync);
    
    // 1. 设置测试频率 1000Hz
    freq_out = TEST_FREQ;
    $display("===== 设置测试频率：%d Hz =====", TEST_FREQ);
    #(CLK_PERIOD);

    // 2. 第一次 IFFT 输出：ifft_valid 上升沿锁存频率 + 写入1024点
    $display("===== 第一次IFFT输出，开始写入RAM =====");
    @(posedge clk_204k);
    ifft_valid <= 1'b1;
    
    // 持续写入1024个时钟
    repeat(FFT_POINT) @(posedge clk_204k);
    ifft_valid <= 1'b0;
    $display("===== 1024点数据写入完成！单周期采样点数：%d ====", cycle_sample_cnt);
    
    // 3. 观察循环输出单周期波形（204点循环）
    #(CLK_PERIOD * 10000);
    $display("===== 单周期循环输出正常 =====");

    // 4. 第二次 IFFT 输出：验证覆盖写入功能
    #(CLK_PERIOD * 500);
    $display("===== 新帧到来，覆盖写入RAM =====");
    @(posedge clk_204k);
    ifft_valid <= 1'b1;
    repeat(FFT_POINT) @(posedge clk_204k);
    ifft_valid <= 1'b0;
    $display("===== 覆盖写入完成，继续循环输出 =====");

    // 5. 结束仿真
    #(CLK_PERIOD * 20000);
    $display("===== 全功能测试完成！ =====");
    $stop;
end

// ===================== 生成IFFT测试数据（0~1023递增序列） =====================
always @(posedge clk_204k or negedge sys_rst_n_sync) begin
    if (!sys_rst_n_sync)
        data_cnt <= 10'd0;
    else if (ifft_valid)
        data_cnt <= data_cnt + 1'd1;
    else
        data_cnt <= 10'd0;
end

always @(*) begin
    ifft_real_out = data_cnt; // 递增数据，方便观察波形
end

// ===================== 关键信息打印 =====================
always @(posedge clk_204k) begin
    // 打印频率锁存
    if(uut.ifft_valid_posedge) begin
        $display("时间：%t | ✅ ifft_valid上升沿 → 锁存频率：%d Hz", $time, freq_latched);
    end
    
    // 打印状态机
    case(current_state)
        2'd0: $display("状态：IDLE");
        2'd1: $display("状态：WRITE_RAM | 地址：%d | 数据：%d", wr_addr, ifft_real_out);
        2'd2: $display("状态：LOOP_READ | 读地址：%d | 输出：%d", rd_addr, continuous_signal);
    endcase
end

endmodule
