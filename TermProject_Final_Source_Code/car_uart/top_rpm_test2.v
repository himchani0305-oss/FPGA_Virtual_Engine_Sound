
`timescale 1ns / 1ps

module top_rpm_test2 #(parameter integer SW_DEBOUNCE_CYCLES=1000000, BRAKE_DEBOUNCE_CYCLES=1000000) (
    input  wire        clk100,
    input  wire        btn_reset,
    input  wire        btn_brake,
    input  wire        vauxp3,
    input  wire        vauxn3,
    input  wire [15:0] sw,

    // VGA outputs
    output wire [3:0]  vgaRed,
    output wire [3:0]  vgaGreen,
    output wire [3:0]  vgaBlue,
    output wire        hsync,
    output wire        vsync,

    // LED and 7-segment outputs
    output wire [15:0] led,
    output reg  [6:0]  seg,
    output reg  [7:0]  an,
    output wire        dp,

    // Audio output
    output wire        uart_tx,
    output wire        aud_pwm
);

    // =====================================
    // 1. Internal Signals
    // =====================================
    wire rst;
    rst_sync u_rst_sync (
        .clk100(clk100),
        .btn_reset(btn_reset),
        .rst(rst)
    );

    wire [11:0] adc_data;
    wire        adc_valid;

    wire debug_vaux3_seen;
    wire debug_drp_seen;

    wire [11:0] throttle;
    wire [15:0] rpm;

    wire [2:0] gear;
    wire       shift_pulse;

    wire pixel_tick;
    wire video_on;
    wire [9:0] pixel_x;
    wire [9:0] pixel_y;

    // =====================================
    // 2. 10ms Tick Generator
    // =====================================
    reg [19:0] tick_counter;

    wire tick_10ms =
        (tick_counter == 20'd999999);

    always @(posedge clk100) begin
        if (rst)
            tick_counter <= 20'd0;
        else if (tick_10ms)
            tick_counter <= 20'd0;
        else
            tick_counter <= tick_counter + 1'b1;
    end

    // =====================================
    // 3. XADC Wrapper
    // =====================================
    xadc_wrapper u_xadc_wrapper (
        .clk100(clk100),
        .rst(rst),
        .vauxp3(vauxp3),
        .vauxn3(vauxn3),

        .adc_data(adc_data),
        .adc_valid(adc_valid),

        .debug_vaux3_seen(debug_vaux3_seen),
        .debug_drp_seen(debug_drp_seen)
    );

    // =====================================
    // 4. Throttle Filter
    // =====================================
    throttle_filter #(
        .ADC_MAX(3970),
        .SAMPLE_DIV(1024)
    ) u_throttle_filter (
        .clk100(clk100),
        .rst(rst),
        .adc_data(adc_data),
        .adc_valid(adc_valid),
        .throttle(throttle)
    );

    // =====================================
    // 5. RPM Controller
    // =====================================
    wire brake_active;
    wire [15:0] speed_q8;
    wire [7:0] speed_kmh;
    brake_input #(.DEBOUNCE_CYCLES(BRAKE_DEBOUNCE_CYCLES)) u_brake_input (
        .clk100(clk100),.rst(rst),.btn_brake(btn_brake),.brake_active(brake_active)
    );
    vehicle_dynamics u_vehicle (
        .clk100(clk100),.rst(rst),.tick_10ms(tick_10ms),.throttle(throttle),
        .brake_active(brake_active),.speed_q8(speed_q8),.speed_kmh(speed_kmh),
        .rpm(rpm),.gear(gear),.shift_pulse(shift_pulse)
    );
    // =====================================
    // 7. RPM LED Bar Graph
    // =====================================
    assign led[0] = (rpm > 16'd800);

    genvar i;

    generate
        for (i = 1; i < 14; i = i + 1) begin : RPM_LED
            assign led[i] =
                (rpm >= (800 + (i * 5200 / 13)));
        end
    endgenerate

    assign led[15]=brake_active;
    assign led[14]=(speed_q8!=0);

    // =====================================
    // 8. RPM Decimal Conversion
    // =====================================
    wire [3:0] digit0 = rpm % 10;
    wire [3:0] digit1 = (rpm / 10) % 10;
    wire [3:0] digit2 = (rpm / 100) % 10;
    wire [3:0] digit3 = (rpm / 1000) % 10;

    // =====================================
    // 9. 7-Segment Refresh Counter
    // =====================================
    reg [18:0] refresh_counter;

    always @(posedge clk100) begin
        if (rst)
            refresh_counter <= 19'd0;
        else
            refresh_counter <= refresh_counter + 1'b1;
    end

    reg [3:0] current_digit;
    reg       digit_blank;

    // =====================================
    // 10. Digit Selection
    // =====================================
    always @(*) begin
        an = 8'b11111111;
        current_digit = 4'd0;
        digit_blank = 1'b0;

        case (refresh_counter[18:16])
            3'd0: begin
                an = 8'b11111110;
                current_digit = digit0;
            end

            3'd1: begin
                an = 8'b11111101;
                current_digit = digit1;
            end

            3'd2: begin
                an = 8'b11111011;
                current_digit = digit2;
            end

            3'd3: begin
                an = 8'b11110111;
                current_digit = digit3;
            end

            3'd4: begin
                digit_blank = 1'b1;
            end

            3'd5: begin
                an = 8'b11011111;
                current_digit = {1'b0, gear};
            end

            3'd6: begin
                digit_blank = 1'b1;
            end

            3'd7: begin
                digit_blank = 1'b1;
            end

            default: begin
                digit_blank = 1'b1;
            end
        endcase
    end

    // =====================================
    // 11. 7-Segment Decoder
    // =====================================
    always @(*) begin
        if (digit_blank) begin
            seg = 7'b1111111;
        end
        else begin
            case (current_digit)
                4'd0: seg = 7'b1000000;
                4'd1: seg = 7'b1111001;
                4'd2: seg = 7'b0100100;
                4'd3: seg = 7'b0110000;
                4'd4: seg = 7'b0011001;
                4'd5: seg = 7'b0010010;
                4'd6: seg = 7'b0000010;
                4'd7: seg = 7'b1111000;
                4'd8: seg = 7'b0000000;
                4'd9: seg = 7'b0010000;
                default: seg = 7'b1111111;
            endcase
        end
    end

    assign dp = 1'b1;

    // =====================================
    // 12. VGA Pixel Timing
    // =====================================
    clk_ctrl u_clk_ctrl (
        .clk100(clk100),
        .rst(rst),
        .pixel_tick(pixel_tick),
        .tick_10ms()
    );

    // =====================================
    // 13. VGA Synchronization
    // =====================================
    vga_sync u_vga_sync (
        .clk100(clk100),
        .rst(rst),
        .pixel_tick(pixel_tick),

        .hsync(hsync),
        .vsync(vsync),
        .video_on(video_on),
        .pixel_x(pixel_x),
        .pixel_y(pixel_y)
    );

    // =====================================
    // 14. VGA Dashboard
    // =====================================
    wire [3:0] selected_mode;
    wire mode_enabled;
    mode_switches #(.DEBOUNCE_CYCLES(SW_DEBOUNCE_CYCLES)) u_mode_switches (
        .clk100(clk100), .rst(rst), .sw(sw),
        .selected_mode(selected_mode), .mode_enabled(mode_enabled)
    );
    wire [3:0] dash_red, dash_green, dash_blue;
    wire label_on;
    mode_label u_mode_label (
        .video_on(video_on), .pixel_x(pixel_x), .pixel_y(pixel_y),
        .selected_mode(selected_mode), .mode_enabled(mode_enabled), .label_on(label_on)
    );
    wire frame_tick=pixel_tick && pixel_x==0 && pixel_y==0;
    assign vgaRed=label_on ? 4'hf : dash_red;
    assign vgaGreen=label_on ? 4'hf : dash_green;
    assign vgaBlue=label_on ? 4'hf : dash_blue;
    cluster_dashboard u_dashboard (
        .clk100(clk100),.rst(rst),.frame_tick(frame_tick),.video_on(video_on),
        .pixel_x(pixel_x),.pixel_y(pixel_y),.speed_kmh(speed_kmh),.rpm(rpm),
        .gear(gear),.brake_active(brake_active),
        .vgaRed(dash_red),.vgaGreen(dash_green),.vgaBlue(dash_blue)
    );
    // =====================================
    // 15. Engine Sound
    // =====================================
    wire [7:0] pcm_u8;
    wire pcm_valid;
    uart_audio_tx u_uart (.clk100(clk100), .rst(rst), .sample(pcm_u8), .valid(pcm_valid), .tx(uart_tx));
    engine_sound u_engine_sound (
        .clk100(clk100),
        .rst(rst),
        .rpm_in(rpm),
        .throttle_in(throttle),
        .mode_select(selected_mode), .sound_enable(mode_enabled),
        .aud_pwm(aud_pwm), .pcm_u8(pcm_u8), .pcm_valid(pcm_valid)
    );

endmodule

`timescale 1ns/1ps
`timescale 1ns/1ps
`timescale 1ns/1ps
module mode_switches #(
    parameter integer DEBOUNCE_CYCLES = 1000000
) (
    input wire clk100, input wire rst, input wire [15:0] sw,
    output reg [3:0] selected_mode, output wire mode_enabled
);
    (* ASYNC_REG="TRUE" *) reg [15:0] sync_a, sync_b;
    reg [15:0] candidate, stable_sw;
    reg [19:0] stable_count;
    integer i;
    always @(posedge clk100) begin
        if (rst) begin
            sync_a<=0;sync_b<=0;candidate<=0;stable_sw<=0;stable_count<=0;
        end else begin
            sync_a<={sw[15:14],14'd0};sync_b<=sync_a;
            if (sync_b != candidate) begin candidate<=sync_b;stable_count<=0;end
            else if (stable_count < DEBOUNCE_CYCLES-1) stable_count<=stable_count+1'b1;
            else stable_sw<=candidate;
        end
    end
    assign mode_enabled = |stable_sw[15:14];
    // Two modes only: SW15/V10 BMW M5, SW14/U11 synthesized engine.
    always @(*) begin
        selected_mode=0;
        for(i=14;i<16;i=i+1) if(stable_sw[i]) selected_mode=4'd15-i;
    end
endmodule

`timescale 1ns/1ps
module mode_label (
 input wire video_on, input wire [9:0] pixel_x,pixel_y,
 input wire [3:0] selected_mode, input wire mode_enabled,
 output wire label_on
);
 reg [191:0] text_line;
 always @(*) begin
  if (!mode_enabled) text_line="      SELECT SOUND      ";
  else case(selected_mode)
   4'd0: text_line="         BMW M5         ";
   4'd1: text_line="      SYNTH ENGINE      ";
   default: text_line="      SELECT SOUND      ";
  endcase
 end
 function [34:0] glyph;
  input [7:0] ch;
  begin case(ch)
   8'h30: glyph=35'b01110_10001_10011_10101_11001_10001_01110;
   8'h31: glyph=35'b00100_01100_00100_00100_00100_00100_01110;
   8'h32: glyph=35'b01110_10001_00001_00010_00100_01000_11111;
   8'h33: glyph=35'b11110_00001_00001_01110_00001_00001_11110;
   8'h34: glyph=35'b00010_00110_01010_10010_11111_00010_00010;
   8'h35: glyph=35'b11111_10000_10000_11110_00001_00001_11110;
   8'h36: glyph=35'b01110_10000_10000_11110_10001_10001_01110;
   8'h37: glyph=35'b11111_00001_00010_00100_01000_01000_01000;
   8'h38: glyph=35'b01110_10001_10001_01110_10001_10001_01110;
   8'h39: glyph=35'b01110_10001_10001_01111_00001_00001_01110;
   8'h41: glyph=35'b01110_10001_10001_11111_10001_10001_10001;
   8'h42: glyph=35'b11110_10001_10001_11110_10001_10001_11110;
   8'h43: glyph=35'b01111_10000_10000_10000_10000_10000_01111;
   8'h44: glyph=35'b11110_10001_10001_10001_10001_10001_11110;
   8'h45: glyph=35'b11111_10000_10000_11110_10000_10000_11111;
   8'h46: glyph=35'b11111_10000_10000_11110_10000_10000_10000;
   8'h47: glyph=35'b01111_10000_10000_10111_10001_10001_01111;
   8'h48: glyph=35'b10001_10001_10001_11111_10001_10001_10001;
   8'h49: glyph=35'b11111_00100_00100_00100_00100_00100_11111;
   8'h4a: glyph=35'b00111_00010_00010_00010_10010_10010_01100;
   8'h4b: glyph=35'b10001_10010_10100_11000_10100_10010_10001;
   8'h4c: glyph=35'b10000_10000_10000_10000_10000_10000_11111;
   8'h4d: glyph=35'b10001_11011_10101_10101_10001_10001_10001;
   8'h4e: glyph=35'b10001_11001_10101_10011_10001_10001_10001;
   8'h4f: glyph=35'b01110_10001_10001_10001_10001_10001_01110;
   8'h50: glyph=35'b11110_10001_10001_11110_10000_10000_10000;
   8'h51: glyph=35'b01110_10001_10001_10001_10101_10010_01101;
   8'h52: glyph=35'b11110_10001_10001_11110_10100_10010_10001;
   8'h53: glyph=35'b01111_10000_10000_01110_00001_00001_11110;
   8'h54: glyph=35'b11111_00100_00100_00100_00100_00100_00100;
   8'h55: glyph=35'b10001_10001_10001_10001_10001_10001_01110;
   8'h56: glyph=35'b10001_10001_10001_10001_10001_01010_00100;
   8'h57: glyph=35'b10001_10001_10001_10101_10101_10101_01010;
   8'h58: glyph=35'b10001_10001_01010_00100_01010_10001_10001;
   8'h59: glyph=35'b10001_10001_01010_00100_00100_00100_00100;
   8'h5a: glyph=35'b11111_00001_00010_00100_01000_10000_11111;
   8'h2d: glyph=35'b00000_00000_00000_11111_00000_00000_00000;
   default: glyph=35'd0;
  endcase end
 endfunction
 wire in_label=video_on && pixel_x>=176 && pixel_x<464 && pixel_y>=24 && pixel_y<38;
 wire [8:0] dx=pixel_x-10'd176;
 wire [4:0] character=dx/9'd12;
 wire [3:0] cell_x=dx%9'd12;
 wire [2:0] row=(pixel_y-10'd24)>>1;
 wire [2:0] column=cell_x>>1;
 wire [7:0] ascii=text_line >> ((23-character)*8);
 wire [34:0] bitmap=glyph(ascii);
 assign label_on=in_label && cell_x<10 && bitmap[34-row*5-column];
endmodule

