`timescale 1ns/1ps
// 100 MHz / 217 = 460829 baud (+0.0064%). A byte takes 2170 clocks,
// below the 3125-clock sample period. Raw unsigned PCM, no text or headers.
module uart_audio_tx(input wire clk100, input wire rst,
    input wire [7:0] sample, input wire valid, output wire tx);
    reg [9:0] frame;
    reg [7:0] divider;
    reg [3:0] remaining;
    assign tx = remaining != 0 ? frame[0] : 1'b1;
    always @(posedge clk100 or posedge rst) begin
        if(rst) begin frame<=10'h3ff; divider<=0; remaining<=0; end
        else if(remaining==0) begin
            if(valid) begin frame<={1'b1,sample,1'b0}; remaining<=10; divider<=216; end
        end else if(divider==0) begin
            frame<={1'b1,frame[9:1]}; remaining<=remaining-1'b1; divider<=216;
        end else divider<=divider-1'b1;
    end
endmodule
