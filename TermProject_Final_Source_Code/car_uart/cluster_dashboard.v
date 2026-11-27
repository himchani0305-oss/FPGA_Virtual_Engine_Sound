`timescale 1ns/1ps
// Mirrored angular instruments, drawn directly by FPGA logic at 640x480.
module cluster_dashboard(
 input wire clk100,rst,frame_tick,video_on,
 input wire [9:0] pixel_x,pixel_y,
 input wire [7:0] speed_kmh,input wire [15:0] rpm,
 input wire [2:0] gear,input wire brake_active,
 output reg [3:0] vgaRed,vgaGreen,vgaBlue
);
 reg [7:0] speed_display;
 reg [15:0] rpm_display;
 reg [2:0] gear_display;
 reg brake_display;
 always @(posedge clk100)begin
  if(rst)begin speed_display<=0;rpm_display<=800;gear_display<=1;brake_display<=0;end
  else if(frame_tick)begin
   speed_display<=(speed_kmh>180)?8'd180:speed_kmh;
   rpm_display<=(rpm>6000)?16'd6000:rpm;
   gear_display<=(gear<1)?3'd1:(gear>6)?3'd6:gear;
   brake_display<=brake_active;
  end
 end
 wire [8:0] speed_height,rpm_height;
 cluster_gauge_filter u_filter(clk100,rst,frame_tick,speed_kmh,rpm,speed_height,rpm_height);
 wire [9:0] dy=(pixel_y>=236)?pixel_y-236:236-pixel_y;
 wire [9:0] left_edge=34+(dy>>1)+(dy>>3);
 wire [9:0] right_edge=639-left_edge;
 wire dial_rows=pixel_y>=86 && pixel_y<386;
 wire left_band=dial_rows && pixel_x>=left_edge && pixel_x<left_edge+26;
 wire right_band=dial_rows && pixel_x<=right_edge && pixel_x>right_edge-26;
 wire left_rail=left_band && (pixel_x<left_edge+3 || pixel_x>=left_edge+23);
 wire right_rail=right_band && (pixel_x>right_edge-3 || pixel_x<=right_edge-23);
 wire [9:0] progress=386-pixel_y;
 wire left_lit=left_band && !left_rail && progress<=speed_height;
 wire right_lit=right_band && !right_rail && progress<=rpm_height;
 wire left_tip=left_lit && speed_height-progress<9;
 wire right_tip=right_lit && rpm_height-progress<9;
 wire left_cap=((pixel_y>=82 && pixel_y<86)||(pixel_y>=386 && pixel_y<390)) && pixel_x>=127 && pixel_x<239;
 wire right_cap=((pixel_y>=82 && pixel_y<86)||(pixel_y>=386 && pixel_y<390)) && pixel_x>400 && pixel_x<=512;
 wire left_glow=dial_rows && pixel_x+3>=left_edge && pixel_x<left_edge;
 wire right_glow=dial_rows && pixel_x>right_edge && pixel_x<=right_edge+3;
 wire speed_digits,rpm_digits,gear_digits;
 cluster_number #(.CENTER_X(199),.Y0(223),.SCALE(6),.MAX_DIGITS(3)) speed_num(pixel_x,pixel_y,{8'd0,speed_display},speed_digits);
 cluster_number #(.CENTER_X(441),.Y0(223),.SCALE(6),.MAX_DIGITS(4)) rpm_num(pixel_x,pixel_y,rpm_display,rpm_digits);
 cluster_number #(.CENTER_X(333),.Y0(320),.SCALE(8),.MAX_DIGITS(1)) gear_num(pixel_x,pixel_y,{13'd0,gear_display},gear_digits);
 wire speed_title,rpm_title,speed_units,rpm_units,top_speed_units,top_rpm_units,gear_title,drive_letter,brake_text;
 cluster_text #(.TEXT("SPEED"),.LENGTH(5),.X0(170),.Y0(193),.SCALE(2)) st(pixel_x,pixel_y,speed_title);
 cluster_text #(.TEXT("RPM"),.LENGTH(3),.X0(424),.Y0(193),.SCALE(2)) rt(pixel_x,pixel_y,rpm_title);
 cluster_text #(.TEXT("KM/H"),.LENGTH(4),.X0(176),.Y0(278),.SCALE(2)) su(pixel_x,pixel_y,speed_units);
 cluster_text #(.TEXT("REV/MIN"),.LENGTH(7),.X0(400),.Y0(278),.SCALE(2)) ru(pixel_x,pixel_y,rpm_units);
 cluster_text #(.TEXT("KM/H"),.LENGTH(4),.X0(154),.Y0(60),.SCALE(2)) ts(pixel_x,pixel_y,top_speed_units);
 cluster_text #(.TEXT("X1000"),.LENGTH(5),.X0(430),.Y0(60),.SCALE(2)) tr(pixel_x,pixel_y,top_rpm_units);
 cluster_text #(.TEXT("GEAR"),.LENGTH(4),.X0(296),.Y0(298),.SCALE(2)) gt(pixel_x,pixel_y,gear_title);
 cluster_text #(.TEXT("D"),.LENGTH(1),.X0(282),.Y0(335),.SCALE(3)) dl(pixel_x,pixel_y,drive_letter);
 cluster_text #(.TEXT("BRAKE"),.LENGTH(5),.X0(291),.Y0(421),.SCALE(2)) bt(pixel_x,pixel_y,brake_text);
 wire [6:0] left_ticks,right_ticks,left_labels,right_labels;
 genvar t;
 generate for(t=0;t<7;t=t+1)begin:TICKS
  localparam integer Y0=386-t*50;
  localparam integer DY=(Y0>=236)?Y0-236:236-Y0;
  localparam integer EX=34+(DY>>1)+(DY>>3);
  localparam integer LY=(t==0)?368:(t==6)?94:Y0-7;
  localparam [15:0] SPEED_VALUE=t*30,RPM_VALUE=t;
  assign left_ticks[t]=pixel_y>=Y0-1 && pixel_y<Y0+2 && pixel_x>=EX+4 && pixel_x<EX+15;
  assign right_ticks[t]=pixel_y>=Y0-1 && pixel_y<Y0+2 && pixel_x<=639-EX-4 && pixel_x>639-EX-15;
  cluster_number #(.CENTER_X(EX+55),.Y0(LY),.SCALE(2),.MAX_DIGITS(3)) sl(pixel_x,pixel_y,SPEED_VALUE,left_labels[t]);
  cluster_number #(.CENTER_X(639-EX-55),.Y0(LY),.SCALE(2),.MAX_DIGITS(1)) rl(pixel_x,pixel_y,RPM_VALUE,right_labels[t]);
 end endgenerate
 wire brake_box=pixel_x>=256 && pixel_x<384 && pixel_y>=410 && pixel_y<446;
 wire brake_border=brake_box && (pixel_x<258 || pixel_x>=382 || pixel_y<412 || pixel_y>=444);
 always @(*)begin
  vgaRed=0;vgaGreen=0;vgaBlue=0;
  if(video_on)begin
   vgaBlue=1;
   if(pixel_y>=160 && pixel_y<400 && pixel_x>=258 && pixel_x<382)begin vgaGreen=1;vgaBlue=2;end
   if(left_glow || right_glow)begin vgaRed=1;vgaGreen=3;vgaBlue=5;end
   if(left_band || right_band)begin vgaRed=1;vgaGreen=2;vgaBlue=4;end
   if(right_band && progress>=250)begin vgaRed=5;vgaGreen=1;vgaBlue=2;end
   if(left_lit)begin vgaRed=1;vgaGreen=10;vgaBlue=14;end
   if(right_lit)begin
    vgaRed=15;vgaGreen=(progress>=250)?3:9;vgaBlue=(progress>=250)?2:3;
   end
   if(left_tip)begin vgaRed=12;vgaGreen=15;vgaBlue=15;end
   if(right_tip)begin vgaRed=15;vgaGreen=15;vgaBlue=11;end
   if(left_rail || right_rail || left_cap || right_cap)begin vgaRed=10;vgaGreen=14;vgaBlue=15;end
   if((|left_ticks)||(|right_ticks))begin vgaRed=12;vgaGreen=14;vgaBlue=15;end
   if((|left_labels)||(|right_labels)||speed_title||rpm_title||speed_units||rpm_units||top_speed_units||top_rpm_units||gear_title)begin
    vgaRed=7;vgaGreen=11;vgaBlue=13;
   end
   if(brake_box)begin vgaRed=brake_display?3:0;vgaGreen=1;vgaBlue=2;end
   if(brake_border)begin vgaRed=brake_display?12:2;vgaGreen=3;vgaBlue=4;end
   if(brake_text)begin vgaRed=brake_display?15:3;vgaGreen=brake_display?3:5;vgaBlue=brake_display?2:6;end
   if(speed_digits || rpm_digits || gear_digits || drive_letter)begin vgaRed=15;vgaGreen=15;vgaBlue=15;end
  end
 end
endmodule

module cluster_text #(parameter integer LENGTH=1,X0=0,Y0=0,SCALE=2,
 parameter [LENGTH*8-1:0] TEXT=" ")(
 input wire [9:0] x,y,output wire on
);
 wire [LENGTH-1:0] pixels;
 genvar n;
 generate for(n=0;n<LENGTH;n=n+1)begin:CHARS
  localparam integer CX=X0+n*6*SCALE;
  localparam [7:0] ASCII=TEXT>>((LENGTH-1-n)*8);
  wire cell_on=x>=CX && x<CX+5*SCALE && y>=Y0 && y<Y0+7*SCALE;
  wire [2:0] row=(y-Y0)/SCALE,col=(x-CX)/SCALE;
  wire font_on;
  cluster_font f(ASCII,row,col,font_on);
  assign pixels[n]=cell_on && font_on;
 end endgenerate
 assign on=|pixels;
endmodule

module cluster_number #(parameter integer CENTER_X=0,Y0=0,SCALE=2,MAX_DIGITS=3)(
 input wire [9:0] x,y,input wire [15:0] value,output wire on
);
 wire [2:0] digits=(MAX_DIGITS>=4 && value>=1000)?4:(MAX_DIGITS>=3 && value>=100)?3:(MAX_DIGITS>=2 && value>=10)?2:1;
 wire [9:0] start_x=CENTER_X-((digits*6*SCALE-SCALE)/2);
 wire [MAX_DIGITS-1:0] pixels;
 function [3:0] decimal_digit;
  input [15:0] v;input [2:0] place;
  begin case(place)
   0:decimal_digit=v%10;
   1:decimal_digit=(v/10)%10;
   2:decimal_digit=(v/100)%10;
   3:decimal_digit=(v/1000)%10;
   default:decimal_digit=0;
  endcase end
 endfunction
 genvar n;
 generate for(n=0;n<MAX_DIGITS;n=n+1)begin:DIGITS
  wire [9:0] cx=start_x+n*6*SCALE;
  wire cell_on=n<digits && x>=cx && x<cx+5*SCALE && y>=Y0 && y<Y0+7*SCALE;
  wire [2:0] row=(y-Y0)/SCALE,col=(x-cx)/SCALE;
  wire [3:0] digit=decimal_digit(value,digits-1-n);
  wire font_on;
  digit_font f(digit,row,col,font_on);
  assign pixels[n]=cell_on && font_on;
 end endgenerate
 assign on=|pixels;
endmodule
