`timescale 1ns / 1ps

module throttle_filter #(
    parameter integer ADC_MAX = 3970,
    parameter integer SAMPLE_DIV = 1024
)(
    input  wire        clk100,
    input  wire        rst,
    input  wire [11:0] adc_data,
    input  wire        adc_valid,
    output reg  [11:0] throttle
);

    // Minimum input noise threshold
    localparam integer DEAD_ZONE = 20;

    // Count valid ADC samples
    reg [9:0] sample_count;

    // Filtered ADC value with 8 fractional bits
    reg [19:0] filtered_q8;

    wire [11:0] filtered_adc = filtered_q8[19:8];

    // Clamp ADC input to valid measurement range
    wire [11:0] adc_target =
        (adc_data <= DEAD_ZONE) ? 12'd0 :
        (adc_data >= ADC_MAX)   ? ADC_MAX :
                                  adc_data;

    // Difference between input and filtered value
    wire signed [20:0] error_q8 =
        $signed({1'b0, adc_target, 8'b0}) -
        $signed({1'b0, filtered_q8});

    // Scale ADC range 0~3970 to 0~4095
    localparam integer SCALE_Q12 =
        ((4095 * 4096) + (ADC_MAX / 2)) / ADC_MAX;

    wire [31:0] scaled =
        filtered_adc * SCALE_Q12;

    always @(posedge clk100) begin
        if (rst) begin
            sample_count <= 10'd0;
            filtered_q8  <= 20'd0;
            throttle     <= 12'd0;
        end
        else if (adc_valid) begin
            if (sample_count == SAMPLE_DIV - 1) begin
                sample_count <= 10'd0;

                // Low-pass filter: 1/8 of error
                filtered_q8 <=
                    $signed({1'b0, filtered_q8}) +
                    (error_q8 >>> 3);

                // Convert filtered ADC to throttle
                if (filtered_adc <= DEAD_ZONE)
                    throttle <= 12'd0;
                else if (filtered_adc >= ADC_MAX - 1)
                    throttle <= 12'd4095;
                else
                    throttle <= scaled[23:12];
            end
            else begin
                sample_count <= sample_count + 10'd1;
            end
        end
    end

endmodule