
`timescale 1ns / 1ps

module clk_ctrl(
    input  wire clk100,
    input  wire rst,
    output wire pixel_tick,
    output reg  tick_10ms
);

    // ========================================
    // 1. VGA Pixel Tick (25MHz)
    // ========================================
    reg [1:0] count;

    always @(posedge clk100 or posedge rst) begin
        if (rst)
            count <= 2'd0;
        else
            count <= count + 2'd1;
    end

    assign pixel_tick = (count == 2'd3);


    // ========================================
    // 2. 10ms Tick Generator
    // 100MHz * 0.01s = 1,000,000 cycles
    // ========================================
    reg [19:0] cnt_10ms;

    always @(posedge clk100 or posedge rst) begin
        if (rst) begin
            cnt_10ms  <= 20'd0;
            tick_10ms <= 1'b0;
        end
        else begin
            if (cnt_10ms == 20'd999999) begin
                cnt_10ms  <= 20'd0;
                tick_10ms <= 1'b1;
            end
            else begin
                cnt_10ms  <= cnt_10ms + 1'b1;
                tick_10ms <= 1'b0;
            end
        end
    end

endmodule
