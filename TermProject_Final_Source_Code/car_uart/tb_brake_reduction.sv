`timescale 1ns/1ps
// Compare observable speed changes against the saved, previous firmware.
module tb_brake_reduction;
 reg clk=0;always #5 clk=~clk;
 reg rst=1,brake=0;
 reg [3:0] counter=0;
 wire tick=(counter==9);
 always @(posedge clk)if(rst)counter<=0;else if(tick)counter<=0;else counter<=counter+1;
 reg [11:0] throttle=4095,coast_throttle=4095;
 wire [15:0] new_speed,old_speed,coast_speed;
 vehicle_dynamics changed(.clk100(clk),.rst(rst),.tick_10ms(tick),.throttle(throttle),.brake_active(brake),.speed_q8(new_speed));
 vehicle_dynamics_brake_reference previous(.clk100(clk),.rst(rst),.tick_10ms(tick),.throttle(throttle),.brake_active(brake),.speed_q8(old_speed));
 vehicle_dynamics coasting(.clk100(clk),.rst(rst),.tick_10ms(tick),.throttle(coast_throttle),.brake_active(1'b0),.speed_q8(coast_speed));
 task ticks;
  input integer n;integer i;
  begin for(i=0;i<n;i=i+1)begin @(negedge clk);while(!tick)@(negedge clk);@(negedge clk);end end
 endtask
 integer i,new_start,old_start,coast_start,new_force,old_force,coast_loss;
 integer old_stop=-1,new_stop=-1;
 initial begin
  repeat(4)@(negedge clk);rst=0;
  for(i=0;i<5000 && new_speed<46080;i=i+1)begin
   ticks(1);
   if(new_speed!==old_speed || new_speed!==coast_speed)$fatal(1,"Acceleration changed with brake released");
  end
  if(new_speed!=46080)$fatal(1,"Could not reach test speed");
  // At this speed road drag is identical in all three models over the
  // next five ticks. Subtract the coasting loss to isolate braking force.
  brake=1;coast_throttle=0;ticks(2);
  new_start=new_speed;old_start=old_speed;coast_start=coast_speed;
  ticks(5);
  coast_loss=coast_start-coast_speed;
  new_force=new_start-new_speed-coast_loss;
  old_force=old_start-old_speed-coast_loss;
  if(old_force!=240 || new_force!=192 || new_force*5!=old_force*4)
   $fatal(1,"Brake is not exactly 80%%: new=%0d old=%0d",new_force,old_force);
  $display("PASS: brake-only impulse over 50ms = %0d vs %0d Q8 counts, exactly 80%%",new_force,old_force);
  for(i=0;i<3000 && new_stop<0;i=i+1)begin
   ticks(1);
   if(old_stop<0 && old_speed==0)old_stop=i;
   if(new_stop<0 && new_speed==0)new_stop=i;
  end
  if(old_stop<0 || new_stop<=old_stop || new_speed!=0)$fatal(1,"Reduced brake did not stop more gently");
  $display("PASS: both brakes stop against full throttle; new brake takes %0d extra 10ms ticks",new_stop-old_stop);
  $display("BRAKE_REDUCTION_20_PERCENT_PASSED");$finish;
 end
 initial begin #2000000;$fatal(1,"Brake reduction test timeout");end
endmodule
