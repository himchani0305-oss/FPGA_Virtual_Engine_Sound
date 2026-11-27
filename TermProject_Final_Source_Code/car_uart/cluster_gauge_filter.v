`timescale 1ns/1ps
// Display-only animation. Neither vehicle speed nor engine RPM is modified.
module cluster_gauge_filter(
 input wire clk100,rst,frame_tick,
 input wire [7:0] speed_kmh,input wire [15:0] rpm,
 output wire [8:0] speed_height,rpm_height
);
 wire [7:0] speed_safe=(speed_kmh>180)?8'd180:speed_kmh;
 wire [15:0] rpm_safe=(rpm>6000)?16'd6000:rpm;
 reg [9:0] speed_scaled;
 reg [10:0] rpm_quarter;
 reg [21:0] rpm_product;
 reg [8:0] speed_target,rpm_target;
 always @(posedge clk100)begin
  if(rst)begin
   speed_scaled<=0;rpm_quarter<=0;rpm_product<=0;speed_target<=0;rpm_target<=0;
  end else begin
   speed_scaled<={2'd0,speed_safe}*10'd5;
   speed_target<=speed_scaled/10'd3;
   rpm_quarter<=rpm_safe[12:2];
   // Exact floor(RPM/20) over 0..6000, with a registered reciprocal multiply.
   rpm_product<=rpm_quarter*11'd1639;
   rpm_target<=rpm_product[21:13];
  end
 end
 reg [17:0] speed_level,rpm_level;
 function [17:0] approach;
  input [17:0] current,target;
  reg [17:0] difference,step;
  begin
   difference=(target>current)?target-current:current-target;
   step=difference>>2;
   if(step>3072)step=3072; // At most twelve pixels per displayed frame.
   if(difference!=0 && step==0)step=1;
   approach=(target>=current)?current+step:current-step;
  end
 endfunction
 always @(posedge clk100)begin
  if(rst)begin speed_level<=0;rpm_level<=0;end
  else if(frame_tick)begin
   speed_level<=approach(speed_level,{1'b0,speed_target,8'd0});
   rpm_level<=approach(rpm_level,{1'b0,rpm_target,8'd0});
  end
 end
 assign speed_height=speed_level[16:8];
 assign rpm_height=rpm_level[16:8];
endmodule
