`timescale 1ns/1ps
// Audio-only RPM interpolation and closed-throttle mix control at 32 kHz.
// Vehicle RPM, speed, gears and brake force are not fed back from this block.
module engine_audio_control(
 input wire clk100,rst,sample_tick,
 input wire [15:0] rpm_in,input wire [11:0] throttle_in,
 output wire [15:0] rpm_audio,output reg [10:0] coast_bias,
 output reg overrun
);
 wire [15:0] rpm_target=(rpm_in<800)?16'd800:(rpm_in>6000)?16'd6000:rpm_in;
 reg [20:0] rpm_q8;
 wire signed [21:0] rpm_error=$signed({1'b0,rpm_target[12:0],8'd0})-$signed({1'b0,rpm_q8});
 wire signed [21:0] divided_step=rpm_error>>>8; // ~8 ms time constant.
 wire signed [21:0] rpm_step=(rpm_error>0 && divided_step==0)?22'sd1:divided_step;
 wire signed [21:0] rpm_next=$signed({1'b0,rpm_q8})+rpm_step;
 assign rpm_audio={3'd0,rpm_q8[20:8]};
 // Preserve the high recording farther down the rev range on lift-off.
 // Taper the bias to zero near idle, then restore the normal acceleration mix.
 wire [10:0] bias_target=!overrun?11'd0:(rpm_audio>=3600)?11'd1600:
     (rpm_audio<=2000)?11'd0:rpm_audio-16'd2000;
 always @(posedge clk100)begin
  if(rst)begin rpm_q8<=21'd204800;coast_bias<=0;overrun<=0;end
  else if(sample_tick)begin
   rpm_q8<=rpm_next[20:0];
   // Hysteresis uses the existing vehicle throttle deadband at release.
   if(throttle_in>=256 || rpm_target<=2000)overrun<=0;
   else if(throttle_in<=128 && rpm_target>=3200)overrun<=1;
   if(coast_bias<bias_target)coast_bias<=coast_bias+1'b1;
   else if(coast_bias>bias_target)coast_bias<=coast_bias-1'b1;
  end
 end
endmodule
