`timescale 1ns / 1ps

module xadc_wrapper (
    input  wire        clk100,
    input  wire        rst,
    input  wire        vauxp3,
    input  wire        vauxn3,

    output reg  [11:0] adc_data,
    output reg         adc_valid,

    // Debug outputs
    output reg         debug_vaux3_seen,
    output reg         debug_drp_seen
);

   (* mark_debug = "true" *) wire [15:0] drp_data;
(* mark_debug = "true" *) wire        drp_ready;
(* mark_debug = "true" *) wire        end_of_conversion;
(* mark_debug = "true" *) wire [4:0]  channel_out;

    // XADC Wizard IP
    xadc_wiz_0 u_xadc_wiz_0 (
        .dclk_in    (clk100),
        .reset_in   (rst),

        .vauxp3     (vauxp3),
        .vauxn3     (vauxn3),

        .vp_in      (1'b0),
        .vn_in      (1'b0),

        // DRP interface
        .daddr_in   (7'h13),
        .den_in     (end_of_conversion),
        .di_in      (16'h0000),
        .dwe_in     (1'b0),

        .do_out     (drp_data),
        .drdy_out   (drp_ready),

        // Status outputs
        .eoc_out    (end_of_conversion),
        .channel_out(channel_out)
    );

    always @(posedge clk100) begin
        if (rst) begin
            adc_data         <= 12'd0;
            adc_valid        <= 1'b0;
            debug_vaux3_seen <= 1'b0;
            debug_drp_seen   <= 1'b0;
        end
        else begin
            adc_valid <= 1'b0;

            // VAUX3 conversion detected
            if (end_of_conversion &&
                channel_out == 5'h13) begin
                debug_vaux3_seen <= 1'b1;
            end

            // DRP read completed
            if (drp_ready) begin
                adc_data       <= drp_data[15:4];
                adc_valid      <= 1'b1;
                debug_drp_seen <= 1'b1;
            end
        end
    end

endmodule