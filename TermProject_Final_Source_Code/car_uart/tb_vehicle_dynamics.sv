`timescale 1ns/1ps
module tb_vehicle_dynamics;
 reg clk=0;always #5 clk=~clk;
 reg rst=1,button=0;
 reg [3:0] divider=0;
 wire tick=(divider==9);
 always @(posedge clk)if(rst)divider<=0;else if(tick)divider<=0;else divider<=divider+1;
 reg [11:0] throttle=0;
 wire brake;
 brake_input #(.DEBOUNCE_CYCLES(8)) bi(clk,rst,button,brake);
 wire [15:0] speed_q8,rpm;
 wire [7:0] speed;
 wire [2:0] gear;
 wire shift;
 vehicle_dynamics dut(clk,rst,tick,throttle,brake,speed_q8,speed,rpm,gear,shift);
 reg tick_used,brake_used;
 always @(posedge clk)begin tick_used<=tick;brake_used<=brake;end
 integer tick_number=0,last_up=-1,last_down=-1,ups=0,downs=0;
 integer last_speed=0,last_rpm=800,delta;
 reg [2:0] last_gear=1;
 reg last_pulse=0;
 always @(posedge clk)if(!rst && tick)tick_number=tick_number+1;
 always @(negedge clk)begin
  if(rst)begin last_speed=0;last_rpm=800;last_gear=1;last_pulse=0;end
  else begin
   if(speed_q8>46080 || rpm<800 || rpm>6000 || gear<1 || gear>6)$fatal(1,"Vehicle state out of bounds");
   delta=$signed({1'b0,speed_q8})-last_speed;
   if(delta>80 || delta < -80)$fatal(1,"Vehicle speed jumped during gear change");
   if(speed_q8!=last_speed && !tick_used)$fatal(1,"Speed changed outside 10ms tick");
   if(brake_used && delta>0)$fatal(1,"Throttle overrode brake");
   if(rpm>last_rpm+50 || rpm+80<last_rpm)$fatal(1,"RPM transition was not smooth");
   if(shift && last_pulse)$fatal(1,"Long shift pulse");
   if(gear!=last_gear)begin
    if(!shift)$fatal(1,"Gear change missing pulse");
    if(gear==last_gear+1)begin
     if(brake_used)$fatal(1,"Upshift while braking");
     if(last_up>=0 && tick_number-last_up<50)$fatal(1,"Upshifts too close");
     last_up=tick_number;ups=ups+1;
    end else if(gear==last_gear-1)begin
     if(last_down>=0 && tick_number-last_down<80)$fatal(1,"Downshifts too close");
     last_down=tick_number;downs=downs+1;
    end else $fatal(1,"Gear skipped");
   end
   last_speed=speed_q8;last_rpm=rpm;last_gear=gear;last_pulse=shift;
  end
 end
 task ticks;
  input integer n;integer i;
  begin for(i=0;i<n;i=i+1)begin @(negedge clk);while(!tick)@(negedge clk);@(negedge clk);end end
 endtask
 task reset_vehicle;
  begin rst=1;repeat(4)@(negedge clk);rst=0;repeat(4)@(negedge clk);end
 endtask
 integer attempts,start_speed,coast_drop,brake_drop,full_at_1000;
 initial begin
  reset_vehicle;
  button=1;repeat(3)@(negedge clk);button=0;repeat(24)@(negedge clk);
  if(brake)$fatal(1,"Brake bounce accepted");
  button=1;repeat(24)@(negedge clk);if(!brake)$fatal(1,"Held brake not accepted");
  button=0;repeat(24)@(negedge clk);if(brake)$fatal(1,"Brake release failed");
  throttle=128;ticks(100);if(speed_q8!=0)$fatal(1,"Accelerator dead zone failed");
  throttle=4095;ticks(1000);full_at_1000=speed_q8;
  attempts=1000;
  while(speed_q8<46080 && attempts<15000)begin ticks(1);attempts=attempts+1;end
  ticks(100);
  if(speed!=180 || gear!=6 || rpm!=6000 || ups!=5)$fatal(1,"Full accelerator did not reach 180km/h, 6th, 6000RPM");
  $display("PASS: speed integrates to 180km/h, six gears, continuous vehicle speed; virtual time=%0.2fs",attempts*0.01);
  start_speed=speed_q8;throttle=0;ticks(200);coast_drop=start_speed-speed_q8;
  if(coast_drop<=0 || speed_q8<100*256 || rpm<=800)$fatal(1,"Inertial coasting or road-coupled RPM failed");
  $display("PASS: 2s coasting loses %0.2fkm/h, remaining speed=%0.2f",coast_drop/256.0,speed_q8/256.0);
  throttle=4095;attempts=0;
  while(speed_q8<46080 && attempts<10000)begin ticks(1);attempts=attempts+1;end
  start_speed=speed_q8;button=1;ticks(200);brake_drop=start_speed-speed_q8;
  if(brake_drop<=coast_drop*2)$fatal(1,"Brake did not decelerate more strongly than coasting");
  attempts=0;
  while((speed_q8!=0 || gear!=1 || rpm!=800) && attempts<3000)begin ticks(1);attempts=attempts+1;end
  ticks(100);
  if(speed_q8!=0 || rpm!=800 || gear!=1 || downs!=5)$fatal(1,"Brake failed to stop or return to first/idle");
  $display("PASS: brake overrides full throttle, stops without underflow, 800ms minimum downshifts; 2s loss=%0.2fkm/h",brake_drop/256.0);
  button=0;ticks(100);if(speed_q8<5*256)$fatal(1,"Brake release did not restore acceleration");
  reset_vehicle;throttle=1024;ticks(1000);
  if(speed_q8==0 || speed_q8>=full_at_1000)$fatal(1,"Partial throttle does not produce less acceleration");
  $display("PASS: partial throttle, brake release, moving reset, bounded smooth RPM");
  $display("VEHICLE_DYNAMICS_TESTS_PASSED");$finish;
 end
 initial begin #30000000;$fatal(1,"Vehicle test timeout");end
endmodule
