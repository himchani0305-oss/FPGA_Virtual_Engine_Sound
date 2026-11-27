`timescale 1ns/1ps
module tb_gear_timing;
 reg clk=0;
 always #5 clk=~clk;
 reg rst=1;
 reg [3:0] count=0;
 wire tick=(count==9);
 always @(posedge clk)if(rst)count<=0;else if(tick)count<=0;else count<=count+1;
 reg [15:0] rpm=800;
 wire [2:0] gear;
 wire pulse;
 gear_fsm dut(.clk100(clk),.rst(rst),.tick_10ms(tick),.rpm(rpm),.gear(gear),.shift_pulse(pulse));
 integer ticks=0,last_up=-1,last_down=-1,ups=0,downs=0;
 reg last_pulse=0;
 reg [2:0] last_gear=1;
 always @(posedge clk)if(!rst && tick)ticks=ticks+1;
 always @(negedge clk)begin
  if(rst)begin last_pulse=0;last_gear=1;end
  else begin
   if(pulse && last_pulse)$fatal(1,"Shift pulse longer than one clock");
   if(gear!=last_gear)begin
    if(!pulse)$fatal(1,"Gear changed without shift pulse");
    if(gear==last_gear+1)begin
     if(last_up>=0 && ticks-last_up!=50)$fatal(1,"Upshift interval changed");
     last_up=ticks;ups=ups+1;
    end else if(gear==last_gear-1)begin
     if(last_down>=0 && ticks-last_down!=80)$fatal(1,"Downshift interval is not 800ms");
     last_down=ticks;downs=downs+1;
    end else $fatal(1,"Skipped gear during shift");
   end
   if(gear<1 || gear>6)$fatal(1,"Gear outside 1..6");
   last_pulse=pulse;last_gear=gear;
  end
 end
 initial begin
  repeat(4)@(negedge clk);rst=0;rpm=6000;
  wait(gear==6);repeat(1200)@(negedge clk);
  if(ups!=5)$fatal(1,"Wrong upshift count");
  rpm=1801;repeat(1200)@(negedge clk);
  if(gear!=6)$fatal(1,"Downshift above threshold");
  rpm=1800;wait(gear==1);repeat(1200)@(negedge clk);
  if(downs!=5)$fatal(1,"Wrong downshift count");
  $display("TWO_MODES_GEAR_TIMING_PASSED upshift=500ms downshift=800ms all_gears=6..1");$finish;
 end
 initial begin #200000;$fatal(1,"Gear timing timeout");end
endmodule
