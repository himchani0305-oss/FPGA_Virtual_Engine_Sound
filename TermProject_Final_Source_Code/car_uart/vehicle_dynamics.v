`timescale 1ns/1ps
// Demonstration model: speed is integrated at 10 ms, in km/h * 256.
// Throttle applies drive; drag/coasting/brake remove speed. Gear changes
// affect engine RPM and drive force, never the stored vehicle speed directly.
module vehicle_dynamics(
 input wire clk100,rst,tick_10ms,
 input wire [11:0] throttle,input wire brake_active,
 output reg [15:0] speed_q8,output wire [7:0] speed_kmh,
 output reg [15:0] rpm,output reg [2:0] gear,output reg shift_pulse
);
 localparam [15:0] MAX_SPEED_Q8=16'd46080; // 180 km/h
 // Brake force is 80% of the previous 48 Q8 counts/tick: 38.4.
 // Distribute the 2/5 fractional count across ticks, avoiding a rounded
 // 38-count setting (which would reduce force by 20.83%, rather than 20%).
 localparam [6:0] BRAKE_WHOLE=7'd38;      // average 15 km/h/s + road drag
 reg [2:0] brake_fraction;
 wire brake_extra=(brake_fraction>=3);
 wire [6:0] brake_step=BRAKE_WHOLE+(brake_extra?7'd1:7'd0);
 always @(posedge clk100)begin
  if(rst || !brake_active)brake_fraction<=0;
  else if(tick_10ms)begin
   if(brake_extra)brake_fraction<=brake_fraction-3'd3;
   else brake_fraction<=brake_fraction+3'd2;
  end
 end
 reg [15:0] ratio_q8;
 reg [5:0] gear_drive;
 always @(*)begin
  case(gear)
   1:begin ratio_q8=40960;gear_drive=44;end // 160 RPM per km/h
   2:begin ratio_q8=26624;gear_drive=38;end
   3:begin ratio_q8=18432;gear_drive=34;end
   4:begin ratio_q8=13824;gear_drive=30;end
   5:begin ratio_q8=10496;gear_drive=26;end
   default:begin ratio_q8=8534;gear_drive=24;end // 6000 RPM at 180 km/h
  endcase
 end
 wire [11:0] applied_throttle=(!brake_active && throttle>128)?throttle:12'd0;
 wire [31:0] wheel_product=speed_q8*ratio_q8;
 wire [17:0] drive_product=applied_throttle*gear_drive;
 wire [22:0] launch_product=applied_throttle*11'd1600;
 reg [15:0] wheel_rpm;
 reg [5:0] drive_step;
 reg [15:0] launch_rpm;
 // Arithmetic is registered on the 100 MHz clock, well before the next tick.
 always @(posedge clk100)begin
  if(rst)begin wheel_rpm<=0;drive_step<=0;launch_rpm<=800;end
  else begin
   wheel_rpm<=wheel_product[31:16];drive_step<=drive_product[17:12];
   launch_rpm<=16'd800+{5'd0,launch_product[22:12]};
  end
 end
 wire [6:0] drag_step=7'd2+{3'd0,speed_q8[15:12]}+
     {5'd0,speed_q8[15:14]}+((applied_throttle==0)?7'd2:7'd0);
 wire [6:0] brake_decel=brake_step+drag_step;
 wire [6:0] acceleration={1'b0,drive_step}-drag_step;
 wire [6:0] coast_decel=drag_step-{1'b0,drive_step};
 assign speed_kmh=speed_q8[15:8];
 always @(posedge clk100)begin
  if(rst)speed_q8<=0;
  else if(tick_10ms)begin
   if(brake_active)begin
    if(speed_q8<=brake_decel)speed_q8<=0;else speed_q8<=speed_q8-brake_decel;
   end else if(drive_step>drag_step)begin
    if(MAX_SPEED_Q8-speed_q8<=acceleration)speed_q8<=MAX_SPEED_Q8;
    else speed_q8<=speed_q8+acceleration;
   end else begin
    if(speed_q8<=coast_decel)speed_q8<=0;else speed_q8<=speed_q8-coast_decel;
   end
  end
 end
 reg [6:0] shift_lock;
 always @(posedge clk100)begin
  if(rst)begin gear<=1;shift_pulse<=0;shift_lock<=0;end
  else begin
   shift_pulse<=0;
   if(tick_10ms)begin
    if(shift_lock!=0)shift_lock<=shift_lock-1'b1;
    else if(!brake_active && wheel_rpm>=4500 && gear<6)begin
     gear<=gear+1'b1;shift_pulse<=1;shift_lock<=49;
    end else if(wheel_rpm<=1800 && gear>1)begin
     gear<=gear-1'b1;shift_pulse<=1;shift_lock<=79;
    end
   end
  end
 end
 wire [15:0] coupled_rpm=(gear==1 && !brake_active && launch_rpm>wheel_rpm)?launch_rpm:wheel_rpm;
 wire [15:0] target_rpm_calc=(coupled_rpm<800)?16'd800:(coupled_rpm>6000)?16'd6000:coupled_rpm;
 reg [15:0] target_rpm;
 always @(posedge clk100)begin
  if(rst)target_rpm<=800;else target_rpm<=target_rpm_calc;
 end
 // Follow the new gear ratio smoothly. Downshifts can raise RPM naturally;
 // there is no artificial 900-RPM drop on every shift.
 always @(posedge clk100)begin
  if(rst)rpm<=800;
  else if(tick_10ms)begin
   if(rpm<target_rpm)rpm<=(target_rpm-rpm<=50)?target_rpm:rpm+16'd50;
   else if(rpm>target_rpm)rpm<=(rpm-target_rpm<=80)?target_rpm:rpm-16'd80;
  end
 end
endmodule
