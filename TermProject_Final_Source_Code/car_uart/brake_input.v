`timescale 1ns/1ps
// P18 / BTND is active high while held. Synchronize before debouncing.
module brake_input #(parameter integer DEBOUNCE_CYCLES=1000000)(
 input wire clk100,rst,btn_brake,output reg brake_active
);
 (* ASYNC_REG="TRUE" *) reg sync_a,sync_b;
 reg candidate;
 reg [19:0] stable_count;
 always @(posedge clk100)begin
  if(rst)begin sync_a<=0;sync_b<=0;candidate<=0;stable_count<=0;brake_active<=0;end
  else begin
   sync_a<=btn_brake;sync_b<=sync_a;
   if(sync_b!=candidate)begin candidate<=sync_b;stable_count<=0;end
   else if(stable_count<DEBOUNCE_CYCLES-1)stable_count<=stable_count+1'b1;
   else brake_active<=candidate;
  end
 end
endmodule
