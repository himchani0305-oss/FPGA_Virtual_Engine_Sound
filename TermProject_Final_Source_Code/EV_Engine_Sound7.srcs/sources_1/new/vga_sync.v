
`timescale 1ns / 1ps

module vga_sync (
    input  wire       clk100,
    input  wire       rst,
    input  wire       pixel_tick,
    output wire       hsync,
    output wire       vsync,
    output wire       video_on,
    output wire [9:0] pixel_x,
    output wire [9:0] pixel_y
);

    // VGA 640x480 timing
    localparam H_DISPLAY = 640;
    localparam H_FRONT   = 16;
    localparam H_SYNC    = 96;
    localparam H_BACK    = 48;
    localparam H_TOTAL   = 800;

    localparam V_DISPLAY = 480;
    localparam V_FRONT   = 10;
    localparam V_SYNC    = 2;
    localparam V_BACK    = 33;
    localparam V_TOTAL   = 525;

    reg [9:0] h_count;
    reg [9:0] v_count;

    // Pixel position counters
    always @(posedge clk100 or posedge rst) begin
        if (rst) begin
            h_count <= 10'd0;
            v_count <= 10'd0;
        end
        else if (pixel_tick) begin
            if (h_count == H_TOTAL - 1) begin
                h_count <= 10'd0;

                if (v_count == V_TOTAL - 1) begin
                    v_count <= 10'd0;
                end
                else begin
                    v_count <= v_count + 10'd1;
                end
            end
            else begin
                h_count <= h_count + 10'd1;
            end
        end
    end

    // Horizontal sync: active low
    assign hsync =
        ((h_count >= 10'd656) &&
         (h_count < 10'd752)) ? 1'b0 : 1'b1;

    // Vertical sync: active low
    assign vsync =
        ((v_count >= 10'd490) &&
         (v_count < 10'd492)) ? 1'b0 : 1'b1;

    // Visible screen area
    assign video_on =
        (h_count < H_DISPLAY) &&
        (v_count < V_DISPLAY);

    // Current pixel coordinates
    assign pixel_x = h_count;
    assign pixel_y = v_count;

endmodule
