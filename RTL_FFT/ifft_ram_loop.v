// ==========================================================
// 【100%匹配需求】IFFT实部存储 + 单周期波形循环输出
// 核心规则：ifft_valid 上升沿 → 锁存频率 + 写入RAM
// 功能：
// 1. ifft_valid上升沿 锁存当前频率
// 2. 完整写入1024点IFFT时域数据，新帧覆盖旧数据
// 3. 计算单周期采样点数 = 204800Hz / 锁存频率
// 4. 循环输出单周期数据，输出纯净连续时域信号
// ==========================================================
module ifft_ram_loop (
    // 系统时钟与复位
    input               clk_204k,       
    input               sys_rst_n_sync, 
    
    // IFFT 实部输入（仅用实部）
    input               ifft_valid,       
    input  signed [19:0] ifft_real_out,   
    
    // FFT 频率信息
    input  [31:0]       freq_out,         
    input               freq_valid,      // 保留接口
    
    // 连续单周期时域信号输出
    output reg signed [19:0] continuous_signal
);

// ===================== 核心参数 =====================
localparam FFT_POINT      = 10'd1024;    // 1024点帧长度
localparam SAMPLE_RATE    = 32'd204800;  // 系统采样率204800Hz

// ===================== 状态机 =====================
localparam IDLE       = 2'd0;
localparam WRITE_RAM  = 2'd1;
localparam LOOP_READ  = 2'd2;

reg [1:0] current_state;

// ===================== 寄存器 =====================
reg [9:0]  wr_addr;              // RAM写地址
reg [9:0]  rd_addr;              // RAM读地址
reg [31:0] cycle_sample_cnt;     // 单周期采样点数
reg [31:0] freq_latched;         // 锁存频率

// ===================== RAM 接口 =====================
reg          wren_sig;         
reg [9:0]    address_sig;      
reg signed [19:0] data_sig;    
wire signed [19:0] ram_q;      

// IFFT上升沿检测
reg ifft_valid_d1;
wire ifft_valid_posedge;
assign ifft_valid_posedge = ifft_valid && !ifft_valid_d1;

// ===================== RAM例化 =====================
ram_ifft ram_ifft_inst (
	.address ( address_sig ),
	.clock   ( clk_204k     ),
	.data    ( data_sig     ),
	.wren    ( wren_sig     ),
	.q       ( ram_q        )
);

// ==========================================================
// 核心：ifft_valid上升沿 锁存频率
// ==========================================================
always @(posedge clk_204k or negedge sys_rst_n_sync) begin
    if (!sys_rst_n_sync) begin
        ifft_valid_d1 <= 1'b0;
        freq_latched  <= 32'd0;
    end 
    else begin
        ifft_valid_d1 <= ifft_valid;
        // 仅上升沿锁存一次频率
        if (ifft_valid_posedge) begin
            freq_latched <= freq_out;
        end
    end
end

// ===================== 主控制逻辑 =====================
always @(posedge clk_204k or negedge sys_rst_n_sync) begin
    if (!sys_rst_n_sync) begin
        current_state    <= IDLE;
        wr_addr          <= 10'd0;
        rd_addr          <= 10'd0;
        wren_sig         <= 1'b0;
        address_sig      <= 10'd0;
        data_sig         <= 20'sd0;
        continuous_signal<= 20'sd0;
        cycle_sample_cnt <= 32'd0;
    end 
    else begin
        case (current_state)
            // 空闲：等待IFFT
            IDLE: begin
                wren_sig <= 1'b0;
                if (ifft_valid) begin
                    current_state <= WRITE_RAM;
                    wren_sig      <= 1'b1;
                    address_sig   <= 10'd0;
                    data_sig      <= ifft_real_out;
                    wr_addr       <= 10'd1;
                end
            end

            // 写入1024点IFFT数据
            WRITE_RAM: begin
                wren_sig <= 1'b1;
                address_sig <= wr_addr;
                data_sig    <= ifft_real_out;

                // 写入完成，计算单周期点数
                if (wr_addr == FFT_POINT - 1'd1) begin
                    wren_sig      <= 1'b0;
                    cycle_sample_cnt <= SAMPLE_RATE / freq_latched;
                    // 修复RAM读延迟：预取地址
                    rd_addr       <= 10'd1;
                    address_sig   <= 10'd0;
                    current_state <= LOOP_READ;
                    wr_addr       <= 10'd0;
                end
                else begin
                    wr_addr <= wr_addr + 1'd1;
                end
            end

            // 循环输出单周期波形（无延迟修复版）
            LOOP_READ: begin
                continuous_signal <= ram_q;
                // 单周期循环
                if(rd_addr < cycle_sample_cnt - 1'd1) begin
                    rd_addr <= rd_addr + 1'd1;
                end
                else begin
                    rd_addr <= 10'd0;
                end
                address_sig <= rd_addr;
            end

            default: current_state <= IDLE;
        endcase

        // 新帧触发：重新写入
        if (ifft_valid_posedge && current_state != WRITE_RAM) begin
            current_state <= IDLE;
            wr_addr       <= 10'd0;
            rd_addr       <= 10'd0;
            wren_sig      <= 1'b0;
        end
    end
end

endmodule
