`timescale 1ns/1ns
// ==========================================================
// 全工程仿真测试平台 (每次处理完成自动读取版)
// 功能：
// 1. 复位后初始化增益RAM
// 2. 生成1kHz/3kHz动态正弦波信号
// 3. 验证FFT峰值检测、频率计算、增益校正功能
// 4. ✅ 每次频域校正完成后自动读取全帧1024点数据
// 5. 所有关键信号引出至波形图
// ==========================================================
module top_fft_gain_tb;

// ===================== 仿真参数配置 =====================
localparam CLK_PERIOD  = 4.8828125;   // 204.8kHz时钟周期
localparam FFT_POINT   = 1024;        // FFT变换点数
localparam DATA_WIDTH  = 14;          // ADC数据位宽
localparam FREQ_RES    = 32'd200;     // 频率分辨率
localparam SIN_AMP     = 14'sd8191;   // 正弦波幅值
localparam GAIN_VALUE  = 14'sd8191;   // 增益值 = 2^13-1

// ===================== 顶层接口信号 =====================
reg                        clk_204k;
reg                        sys_rst_n_ext;
reg  signed [DATA_WIDTH-1:0] adc_data;
wire [31:0]                freq_out;
wire                       freq_valid;

// 结果RAM读取接口
reg                        result_rd_en;
reg  [9:0]                 result_rd_addr;
wire signed [13:0]         result_real_out;
wire signed [13:0]         result_imag_out;

// 控制信号
wire                       mult_done;
reg                        gain_wr_en;
reg  [9:0]                 gain_wr_addr;
reg signed [13:0]          gain_wr_data;

// ===================== 内部观测信号（波形调试） =====================
wire                       sys_rst_n_sync = u_top.sys_rst_n_sync;
wire                       fft_source_valid  = u_top.u_fft_ram_ctrl.fft_source_valid;
wire signed [13:0]         fft_source_real   = u_top.u_fft_ram_ctrl.fft_source_real;
wire signed [13:0]         fft_source_imag   = u_top.u_fft_ram_ctrl.fft_source_imag;
wire  [9:0]                 peak_index        = u_top.u_fft_ram_ctrl.peak_index;
wire                       ram_write_allow   = u_top.ram_write_allow;
wire  [9:0]                 ram_wr_addr       = u_top.u_fft_ram_ctrl.ram_wr_addr;
wire                       ram_real_wren     = u_top.u_fft_ram_ctrl.ram_real_wren;
wire                       ram_imag_wren     = u_top.u_fft_ram_ctrl.ram_imag_wren;

wire  [1:0]                 gain_state        = u_top.u_freq_gain.state;
wire  [9:0]                 gain_cnt          = u_top.u_freq_gain.cnt;
wire                       ram_rd_en         = u_top.ram_rd_en;
wire  [9:0]                 ram_rd_addr       = u_top.ram_rd_addr;
wire signed [13:0]         ram_real_out      = u_top.ram_real_out;
wire signed [13:0]         ram_imag_out      = u_top.ram_imag_out;
wire signed [13:0]         gain_data         = u_top.gain_data;
wire signed [27:0]         real_mul          = u_top.u_freq_gain.real_mul;
wire signed [27:0]         imag_mul          = u_top.u_freq_gain.imag_mul;
wire                       res_wr_en         = u_top.u_freq_gain.res_wr_en;
wire  [9:0]                 res_wr_addr       = u_top.u_freq_gain.res_real_addr; // ✅ 修复：cnt_dly2→cnt_dly1
wire signed [27:0]         real_shift        = u_top.u_freq_gain.real_shift;
wire signed [27:0]         imag_shift        = u_top.u_freq_gain.imag_shift;
wire signed [13:0]         real_result       = u_top.u_freq_gain.real_result;
wire signed [13:0]         imag_result       = u_top.u_freq_gain.imag_result;
wire  [9:0]                 gain_ram_addr     = u_top.gain_ram_addr;

// ===================== 仿真控制信号 =====================
reg [2:0]  sim_state;         // 仿真主状态机
reg [9:0]  gain_init_cnt;     // 增益RAM初始化计数器
reg [9:0]  auto_read_cnt;     // 自动读取计数器
reg        read_trigger;      // 读取触发信号
reg [3:0]  read_count;        // 读取次数统计

// 仿真状态定义
localparam SIM_RESET      = 3'd0;
localparam INIT_GAIN_RAM  = 3'd1;
localparam SIM_RUN        = 3'd2;
localparam AUTO_READ      = 3'd3;  // ✅ 新增：自动读取状态
localparam SIM_DONE       = 3'd4;

// ===================== 顶层模块例化 =====================
top_fft_gain u_top (
    .clk_204k        (clk_204k),
    .sys_rst_n_ext   (sys_rst_n_ext),
    .adc_data        (adc_data),
    .freq_out        (freq_out),
    .freq_valid      (freq_valid),
    
    .result_rd_en    (result_rd_en),
    .result_rd_addr  (result_rd_addr),
    .result_real_out (result_real_out),
    .result_imag_out (result_imag_out),
    
    .mult_done       (mult_done),
    
    .gain_wr_en      (gain_wr_en),
    .gain_wr_addr    (gain_wr_addr),
    .gain_wr_data    (gain_wr_data)
);

// ===================== 时钟生成 =====================
initial begin
    clk_204k = 1'b0;
    forever #(CLK_PERIOD/2) clk_204k = ~clk_204k;
end

// ===================== 仿真主流程 =====================
reg [9:0] test_index;
initial begin
    // 信号初始化
    sys_rst_n_ext   = 1'b0;
    adc_data        = 'd0;
    result_rd_en    = 1'b0;
    result_rd_addr  = 10'd0;
    gain_wr_en      = 1'b0;
    gain_wr_addr    = 10'd0;
    gain_wr_data    = 14'sd0;
    test_index      = 10'd5;    // 初始频率：1kHz
    sim_state       = SIM_RESET;
    gain_init_cnt   = 10'd0;
    auto_read_cnt   = 10'd0;
    read_trigger    = 1'b0;
    read_count      = 4'd0;
    
    #200;
    sys_rst_n_ext = 1'b1;
    $display("===== 系统复位完成，开始初始化增益RAM =====");
    sim_state = INIT_GAIN_RAM;
    
    // 等待增益RAM初始化完成
    wait(sim_state == SIM_RUN);
    $display("===== 增益RAM初始化完成，开始FFT测试 =====");
    
    // 测试1kHz信号
    #60000;
    test_index = 10'd15;  // 切换到3kHz
    $display("\n===== 频率切换：1kHz → 3kHz =====");
    
    // 测试3kHz信号，等待最后一次读取完成
    #60000;
    wait(sim_state == SIM_RUN);
    $display("\n===== 所有测试完成 =====");
    #100;
    $stop;
end

// ===================== 读取触发：检测mult_done下降沿 =====================
always @(posedge clk_204k or negedge sys_rst_n_ext) begin
    if(!sys_rst_n_ext)
        read_trigger <= 1'b0;
    else if(mult_done == 1'b0 && $past(mult_done) == 1'b1)
        read_trigger <= 1'b1;  // 校正完成，触发读取
    else if(sim_state == AUTO_READ)
        read_trigger <= 1'b0;  // 进入读取状态后清除触发
end

// ===================== 仿真主状态机 =====================
always @(posedge clk_204k or negedge sys_rst_n_ext) begin
    if(!sys_rst_n_ext) begin
        sim_state       <= SIM_RESET;
        gain_init_cnt   <= 10'd0;
        gain_wr_en      <= 1'b0;
        result_rd_en    <= 1'b0;
        result_rd_addr  <= 10'd0;
        auto_read_cnt   <= 10'd0;
        read_count      <= 4'd0;
    end
    else begin
        case(sim_state)
            SIM_RESET: begin
                sim_state <= INIT_GAIN_RAM;
            end
            
            INIT_GAIN_RAM: begin
                // 初始化增益RAM
                gain_wr_en   <= 1'b1;
                gain_wr_addr <= gain_init_cnt;
                gain_wr_data <= GAIN_VALUE;
                
                if(gain_init_cnt == FFT_POINT - 1'd1) begin
                    gain_wr_en <= 1'b0;
                    sim_state  <= SIM_RUN;
                    $display("===== 增益RAM初始化完成 =====");
                end
                else begin
                    gain_init_cnt <= gain_init_cnt + 1'd1;
                end
            end
            
            SIM_RUN: begin
                result_rd_en <= 1'b0;
                // 检测到读取触发，进入自动读取状态
                if(read_trigger) begin
                    sim_state     <= AUTO_READ;
                    auto_read_cnt <= 10'd0;
                    read_count    <= read_count + 1'd1;
                    $display("\n===== 开始读取第 %d 次校正后频域数据 =====", read_count);
                end
            end
            
            // ✅ 自动读取全帧频域数据
            AUTO_READ: begin
                result_rd_en   <= 1'b1;
                result_rd_addr <= auto_read_cnt;
                
                // 打印当前地址数据
                $display("【第%d次】地址=%4d | 实部=%6d | 虚部=%6d", 
                          read_count, auto_read_cnt, result_real_out, result_imag_out);
                
                // 读取完1024个点后返回运行状态
                if(auto_read_cnt == FFT_POINT - 1'd1) begin
                    result_rd_en <= 1'b0;
                    sim_state    <= SIM_RUN;
                    $display("===== 第 %d 次频域数据读取完成 =====", read_count);
                end
                else begin
                    auto_read_cnt <= auto_read_cnt + 1'd1;
                end
            end
            
            SIM_DONE: begin
                result_rd_en <= 1'b0;
            end
        endcase
    end
end

// ===================== 正弦波信号生成 =====================
reg [9:0] sin_cnt;
always @(posedge clk_204k or negedge sys_rst_n_ext) begin
    if(!sys_rst_n_ext)
        sin_cnt <= 10'd0;
    else if(sim_state >= SIM_RUN)
        sin_cnt <= sin_cnt + 1'b1;
end

// 14位无泄漏正弦波
always @(posedge clk_204k or negedge sys_rst_n_ext) begin
    if(!sys_rst_n_ext)
        adc_data <= 14'sd0;
    else if(sim_state >= SIM_RUN)
        adc_data <= $rtoi(SIN_AMP * $sin(2 * 3.1415926535 * test_index * sin_cnt / FFT_POINT));
end

// ===================== 仿真打印信息 =====================
// 打印FFT频率检测结果
always @(posedge freq_valid) begin
    $display("\n========== FFT频谱检测结果 ==========");
    $display("峰值索引 = %d", peak_index);
    $display("输出频率 = %d Hz", freq_out);
    $display("=====================================\n");
end

// 打印增益校正完成信息
always @(negedge mult_done) begin
    $display("\n========== 频域增益校正完成 ==========");
    $display("峰值位置校正前：实部 = %d, 虚部 = %d", 
              u_top.u_fft_ram_ctrl.ram_real_inst.q,
              u_top.u_fft_ram_ctrl.ram_imag_inst.q);
    $display("增益值 = %d", GAIN_VALUE);
    $display("理论校正后：实部 = %d, 虚部 = %d", 
              (u_top.u_fft_ram_ctrl.ram_real_inst.q * GAIN_VALUE) >>> 13,
              (u_top.u_fft_ram_ctrl.ram_imag_inst.q * GAIN_VALUE) >>> 13);
    $display("=====================================\n");
end

// 打印峰值校正结果
always @(posedge clk_204k) begin
    if(result_rd_en && result_rd_addr == peak_index) begin
        $display("\n========== 校正后峰值结果验证 ==========");
        $display("峰值地址=%d | 实部=%d | 虚部=%d", 
                  peak_index, result_real_out, result_imag_out);
        $display("=====================================\n");
    end
end

endmodule
