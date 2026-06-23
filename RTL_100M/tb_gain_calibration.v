// ==========================================================
// 增益校准系统修复验证版仿真测试平台
// 功能：专门验证本次修复的3个问题：增益溢出、奈奎斯特写入、峰峰值计算
// 特点：完整观测RAM写入所有信号，实时打印关键数据
// ==========================================================
`timescale 1ns/1ns

module tb_gain_calibration;

// 仿真端口信号
reg               clk_50m;
reg               sys_rst_n;
reg               calib_start;
wire              calib_done;
wire              calib_busy;
wire  [9:0]       current_freq_index;
reg  signed [13:0] adc_data;
wire signed [13:0] dac_data;
reg   [9:0]       gain_rd_addr;
wire signed [13:0] gain_data_out;

// ===================== 新增：RAM写入全信号观测 =====================
wire [9:0]        ram_wr_addr;    // RAM写入地址（核心观测）
wire signed [13:0] ram_wr_data;    // RAM写入数据（核心观测，现在应为4096）
wire              ram_wren;        // RAM写使能（高=写入）
wire [31:0]       nco_phi_inc;     // NCO相位增量（验证频率正确性）
wire [14:0]       avg_peak_to_peak;// 平均峰峰值（验证采集逻辑）
wire [26:0]       full_quotient;   // 除法器输出（验证增益计算）
wire signed [13:0] dc_gain_latched;// 锁存的直流增益（验证奈奎斯特写入）

// ===================== 1. 生成50MHz系统时钟 =====================
initial begin
    clk_50m = 1'b0;
    forever #10 clk_50m = ~clk_50m;
end

// ===================== 2. 仿真激励（完全不变） =====================
initial begin
    // 初始化所有信号
    sys_rst_n = 1'b0;
    calib_start = 1'b0;
    adc_data = 14'sd0;
    gain_rd_addr = 10'd0;
    
    // 复位保持100ns
    #100;
    sys_rst_n = 1'b1;      // 释放复位 → 自动启动扫频校准
    
    // 模拟ADC输入：±8191峰峰值方波（与DAC峰峰值相等，增益理论值=1）
    #1000;
    adc_simulate();
    
    // 仿真运行时间：覆盖前10个频率点的校准（快速验证修复效果）
    // 如需完整扫频到511，请改为 #200000000
    #20000000;
    $display("\n=== 仿真完成 ===");
    $display("验证要点：");
    $display("1. RAM写入数据应为 4096（Q12格式的1）");
    $display("2. 正频率地址：0,1,2... 负频率地址：1023,1022,1021...");
    $display("3. 奈奎斯特频率（地址512）写入数据也应为 4096");
    $stop;
end

// ===================== 3. ADC模拟任务（完全不变） =====================
task adc_simulate();
    integer i;
begin
    for(i=0; i<1000000; i=i+1) begin
        #40;
        adc_data = (i%2 == 0) ? 14'sd8191 : -14'sd8191;
    end
end
endtask

// ===================== 4. 例化被测模块（完全不变） =====================
gain_calibration u_gain_calibration (
    .clk_50m            (clk_50m),
    .sys_rst_n          (sys_rst_n),
    .calib_start        (calib_start),
    .calib_done         (calib_done),
    .calib_busy         (calib_busy),
    .current_freq_index (current_freq_index),
    .adc_data           (adc_data),
    .dac_data           (dac_data),
    .gain_rd_addr       (gain_rd_addr),
    .gain_data_out      (gain_data_out)
);

// ===================== 5. 内部信号映射（用于观测修复效果） =====================
assign ram_wr_addr = u_gain_calibration.ram_wr_addr;
assign ram_wr_data = u_gain_calibration.ram_wr_data;
assign ram_wren = u_gain_calibration.ram_wren;
assign nco_phi_inc = u_gain_calibration.nco_phi_inc;
assign avg_peak_to_peak = u_gain_calibration.avg_peak_to_peak;
assign full_quotient = u_gain_calibration.full_quotient;
assign dc_gain_latched = u_gain_calibration.dc_gain_latched;

// ===================== 6. 实时打印RAM写入数据（核心验证） =====================
initial begin
    $display("Time(ns) | Freq_Index | RAM_Wr_Addr | RAM_Wr_Data | Wren | DC_Gain_Latched");
    $display("---------|------------|-------------|-------------|------|----------------");
    forever begin
        @(posedge clk_50m);
        if(ram_wren) begin
            $display("%8d | %10d | %11d | %11d | %4b | %16d",
                     $time/1000, // 转换为微秒显示
                     current_freq_index,
                     ram_wr_addr,
                     ram_wr_data,
                     ram_wren,
                     dc_gain_latched);
        end
    end
end

endmodule
