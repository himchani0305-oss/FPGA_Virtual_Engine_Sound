`timescale 1ns/1ps
module tb_speed_display;
 reg clk=0,rst=1,frame_tick=0;
 always #5 clk=~clk;
 reg [9:0] x=0,y=0;reg video=1,brake=0;
 reg [7:0] speed=0;
 reg [15:0] rpm=800;reg [2:0] gear=1;reg [3:0] mode=0;
 wire label_on;
 wire [3:0] dr,dg,db;
 wire [3:0] r=label_on?4'hf:dr;
 wire [3:0] g=label_on?4'hf:dg;
 wire [3:0] b=label_on?4'hf:db;
 cluster_dashboard dut(clk,rst,frame_tick,video,x,y,speed,rpm,gear,brake,dr,dg,db);
 mode_label label(video,x,y,mode,1'b1,label_on);
 integer fd,xx,yy,white_speed,white_rpm,red,left_fill,right_fill;
 integer old_speed,old_rpm,k,j,expected_speed,expected_rpm;
 task pulse_frame;
  begin
   @(negedge clk);frame_tick=1;@(negedge clk);frame_tick=0;
  end
 endtask
 task settle;
  begin repeat(100)pulse_frame();end
 endtask
 task render;
  input [511:0] name;
  begin
   white_speed=0;white_rpm=0;red=0;left_fill=0;right_fill=0;
   fd=$fopen(name,"wb");if(!fd)$fatal(1,"Could not open preview");
   $fwrite(fd,"P6\n640 480\n255\n");
   for(yy=0;yy<480;yy=yy+1)for(xx=0;xx<640;xx=xx+1)begin
    x=xx;y=yy;#1;$fwrite(fd,"%c%c%c",{r,r},{g,g},{b,b});
    if(y>=223 && y<265 && {r,g,b}==12'hfff)begin
     if(x>=130 && x<270)white_speed=white_speed+1;
     if(x>=365 && x<515)white_rpm=white_rpm+1;
    end
    if(y>=421 && y<435 && x>=291 && x<351 && {r,g,b}==12'hf32)red=red+1;
    if(dut.left_lit)left_fill=left_fill+1;
    if(dut.right_lit)right_fill=right_fill+1;
    if(x>=289 && x<=351 && y>=174 && y<281 && {r,g,b}!==12'h012)$fatal(1,"Removed car region is not empty");
   end
   $fclose(fd);
   if(white_speed<100 || white_rpm<100)$fatal(1,"Left speed/right RPM digits not rendered");
   if(brake && red<100)$fatal(1,"Brake indicator not lit");
   if(!brake && red!=0)$fatal(1,"Brake indicator lit while released");
   if(dut.speed_display!=speed || dut.rpm_display!=rpm || dut.gear_display!=gear)$fatal(1,"Display snapshot mismatch");
   if(left_fill!=dut.speed_height*20 || right_fill!=dut.rpm_height*20)$fatal(1,"Gauge fill does not match height");
   $display("PREVIEW %0s: speed=%0d rpm=%0d gauge=%0d/%0d pixels brake=%0d",name,speed,rpm,dut.speed_height,dut.rpm_height,brake);
  end
 endtask
 initial begin
  repeat(4)@(negedge clk);rst=0;
  // Check every legal RPM and speed against the specified axis mapping.
  for(k=0;k<=6000;k=k+1)begin
   rpm=k;repeat(5)@(negedge clk);
   if(dut.u_filter.rpm_target!=k/20)$fatal(1,"RPM scale error at %0d",k);
  end
  for(k=0;k<=255;k=k+1)begin
   speed=k;repeat(5)@(negedge clk);expected_speed=(k>180)?300:(k*5)/3;
   if(dut.u_filter.speed_target!=expected_speed)$fatal(1,"Speed scale error at %0d",k);
  end
  rpm=65535;repeat(5)@(negedge clk);
  if(dut.u_filter.rpm_target!=300)$fatal(1,"RPM clamp error");
  if(dut.speed_height!=0 || dut.rpm_height!=0)$fatal(1,"Gauge moved without frame tick");
  speed=180;rpm=6000;repeat(5)@(negedge clk);
  for(j=0;j<100;j=j+1)begin
   old_speed=dut.speed_height;old_rpm=dut.rpm_height;pulse_frame();
   if(dut.speed_height<old_speed || dut.rpm_height<old_rpm || dut.speed_height-old_speed>12 || dut.rpm_height-old_rpm>12)$fatal(1,"Rising gauge is discontinuous");
   if(j==0 && (dut.speed_height==300 || dut.rpm_height==300))$fatal(1,"Gauge jumped directly to full");
  end
  if(dut.speed_height!=300 || dut.rpm_height!=300)$fatal(1,"Full scale was not reached");
  speed=0;rpm=0;repeat(5)@(negedge clk);
  for(j=0;j<100;j=j+1)begin
   old_speed=dut.speed_height;old_rpm=dut.rpm_height;pulse_frame();
   if(dut.speed_height>old_speed || dut.rpm_height>old_rpm || old_speed-dut.speed_height>12 || old_rpm-dut.rpm_height>12)$fatal(1,"Falling gauge is discontinuous");
  end
  if(dut.speed_height!=0 || dut.rpm_height!=0)$fatal(1,"Gauge did not empty");
  $display("CLUSTER_GAUGE_ANIMATION_PASSED: exhaustive scales, clamp, monotonic rise/fall, max 12 pixels/frame");
  rpm=800;settle();render("vga_cluster_stopped.ppm");
  speed=104;rpm=4264;gear=5;repeat(10)pulse_frame();render("vga_cluster_rising.ppm");
  settle();render("vga_cluster_moving.ppm");
  speed=68;rpm=3672;gear=4;brake=1;mode=1;settle();render("vga_cluster_braking.ppm");
  speed=180;rpm=6000;gear=6;brake=0;settle();render("vga_cluster_full.ppm");
  video=0;#1;if({r,g,b}!==0)$fatal(1,"VGA blanking not preserved");
  $display("SPEED_DISPLAY_TESTS_PASSED");$finish;
 end
endmodule

