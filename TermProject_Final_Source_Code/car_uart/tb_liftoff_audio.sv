`timescale 1ns/1ps
module tb_liftoff_audio;
 reg clk=0,rst=1;always #5 clk=~clk;
 reg [3:0] counter=0;always @(posedge clk)if(rst)counter<=0;else counter<=counter+1'b1;
 wire sample_tick=(counter==15);
 reg [15:0] rpm=6000;reg [11:0] throttle=4095;
 reg [3:0] mode=0;
 wire [7:0] pcm,old_pcm;wire valid,old_valid,pwm,old_pwm;
 engine_sound dut(.clk100(clk),.rst(rst),.rpm_in(rpm),.throttle_in(throttle),
  .mode_select(mode),.sound_enable(1'b1),.pcm_u8(pcm),.pcm_valid(valid),.aud_pwm(pwm));
 engine_sound_before previous(.clk100(clk),.rst(rst),.rpm_in(rpm),
  .mode_select(mode),.sound_enable(1'b1),.pcm_u8(old_pcm),.pcm_valid(old_valid),.aud_pwm(old_pwm));
 integer n,a,b,old_pitch,last_pitch,changed_pitch,raw_jump,smooth_jump;
 integer after_file,before_file,bin_n=0;
 real bin_before=0,bin_after=0,low_before=999,high_before=0,low_after=999,high_after=0,rms_before,rms_after;
 reg [30:0] last_phase,expected_phase;
 task next_sample;
  begin @(negedge clk);while(!sample_tick)@(negedge clk);end
 endtask
 task hold_samples;
  input integer count;
  integer i;
  begin for(i=0;i<count;i=i+1)next_sample();end
 endtask
 always @(negedge clk)if(!rst)begin
  if(dut.legacy_sample!==previous.legacy_sample)$fatal(1,"Original synthetic engine changed");
  if(dut.centered<4 || dut.centered>252)$fatal(1,"New audio exceeds unclipped PCM headroom");
  if(dut.idle_weight+dut.high_weight>256)$fatal(1,"Non-convex bank mix");
  if(dut.u_audio_control.rpm_audio<800 || dut.u_audio_control.rpm_audio>6000)$fatal(1,"Audio RPM outside limits");
 end
 initial begin
  force dut.audio_tick=sample_tick;force previous.audio_tick=sample_tick;
  repeat(8)@(negedge clk);rst=0;
  hold_samples(8192);
  if(dut.rpm_safe!=6000 || dut.coast_bias!=0 || dut.startup_gain!=256)$fatal(1,"Loaded high RPM did not settle");
  // Align both recording phases once before measurement; lift-off must not reset them.
  force dut.idle_phase=0;force dut.mid_phase=0;force dut.high_phase=0;
  force previous.idle_phase=0;force previous.mid_phase=0;force previous.high_phase=0;
  @(negedge clk);
  release dut.idle_phase;release dut.mid_phase;release dut.high_phase;
  release previous.idle_phase;release previous.mid_phase;release previous.high_phase;
  before_file=$fopen("lift_before_u8.raw","wb");after_file=$fopen("lift_after_u8.raw","wb");
  throttle=0;
  for(n=0;n<256000;n=n+1)begin
   rpm=6000-n/128;next_sample();
   $fwrite(before_file,"%c",old_pcm);$fwrite(after_file,"%c",pcm);
   a=old_pcm-128;b=pcm-128;
   if(n>=16000)begin
    bin_before=bin_before+a*a;bin_after=bin_after+b*b;bin_n=bin_n+1;
    if(bin_n==3200)begin
     rms_before=$sqrt(bin_before/3200.0);rms_after=$sqrt(bin_after/3200.0);
     if(rms_before<low_before)low_before=rms_before;if(rms_before>high_before)high_before=rms_before;
     if(rms_after<low_after)low_after=rms_after;if(rms_after>high_after)high_after=rms_after;
     bin_before=0;bin_after=0;bin_n=0;
    end
   end
   last_phase=dut.high_phase;expected_phase=last_phase+dut.high_step;
   @(negedge clk);
   if(dut.high_phase!==expected_phase)$fatal(1,"Phase discontinuity on lift-off");
  end
  $fclose(before_file);$fclose(after_file);
  $display("LIFTOFF_RMS_100MS before_min=%0.3f before_max=%0.3f after_min=%0.3f after_max=%0.3f",low_before,high_before,low_after,high_after);
  if(low_after/high_after<=low_before/high_before)$fatal(1,"Coast mix did not reduce measured level dips");
  if(!dut.u_audio_control.overrun || dut.coast_bias!=1600)$fatal(1,"Closed throttle was not detected");
  // Noise around the release threshold must not switch the overrun mix on/off.
  throttle=200;hold_samples(320);
  if(!dut.u_audio_control.overrun)$fatal(1,"Throttle hysteresis failed");
  throttle=4095;hold_samples(4096);
  if(dut.u_audio_control.overrun || dut.coast_bias!=0)$fatal(1,"Reapplication did not restore normal mix");
  if(dut.high_target!=(dut.rpm_safe-3648)/8)$fatal(1,"Normal RPM bank mix changed");
  // Reject a small alternating RPM step at the 10ms vehicle update cadence.
  rpm=5000;hold_samples(4096);last_pitch=dut.rpm_safe;raw_jump=0;smooth_jump=0;
  for(n=0;n<6400;n=n+1)begin
   rpm=((n/320)%2)?4960:5000;next_sample();
   changed_pitch=(dut.rpm_safe>last_pitch)?dut.rpm_safe-last_pitch:last_pitch-dut.rpm_safe;
   smooth_jump=smooth_jump+changed_pitch;if(n%320==0 && n!=0)raw_jump=raw_jump+40;
   last_pitch=dut.rpm_safe;
  end
  if(smooth_jump>=raw_jump)$fatal(1,"Audio RPM staircase was not smoothed");
  $display("AUDIO_RPM_VARIATION raw=%0d smoothed=%0d RPM over alternating 10ms steps",raw_jump,smooth_jump);
  rpm=0;hold_samples(8192);
  if(dut.rpm_safe!=800 || dut.coast_bias!=0 || dut.u_audio_control.overrun)$fatal(1,"Idle clamp/overrun exit failed");
  rpm=65535;hold_samples(8192);
  if(dut.rpm_safe!=6000)$fatal(1,"Maximum RPM clamp failed");
  mode=1;hold_samples(1024);
  if(dut.active_mode!=1 || dut.startup_gain!=256)$fatal(1,"Synth mode fade failed");
  $display("LIFTOFF_AUDIO_TESTS_PASSED");$finish;
 end
 initial begin #100000000;$fatal(1,"Lift-off simulation timeout");end
endmodule

