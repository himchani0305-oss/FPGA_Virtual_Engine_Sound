`timescale 1ns/1ps
module tb_uart_audio;
 reg clk=0,rst=1,valid=0;
 reg [7:0] sample=0;
 wire tx;
 always #5 clk=~clk;
 uart_audio_tx dut(clk,rst,sample,valid,tx);
 task send_check(input [7:0] value);
   integer b;
   begin
     @(negedge clk); sample=value;valid=1;
     @(negedge clk); valid=0;
     repeat(108) @(negedge clk);
     if(tx!==0)$fatal(1,"Bad start");
     for(b=0;b<8;b=b+1)begin
       repeat(217)@(negedge clk);
       if(tx!==value[b])$fatal(1,"UART bit %0d expected %h",b,value);
     end
     repeat(217)@(negedge clk);
     if(tx!==1)$fatal(1,"Bad stop");
     repeat(1063)@(negedge clk);
   end
 endtask
 integer i;
 initial begin
   repeat(5)@(negedge clk);rst=0;
   if(tx!==1)$fatal(1,"Reset idle");
   for(i=0;i<256;i=i+1)send_check(i);
   @(negedge clk);sample=0;valid=1;
   repeat(100)@(negedge clk);rst=1;valid=0;
   @(negedge clk); if(tx!==1)$fatal(1,"Reset mid-frame");
   rst=0;send_check(8'ha5);
   $display("UART_AUDIO_SERIAL_TESTS_PASSED");$finish;
 end
 initial begin #20000000;$fatal(1,"Timeout");end
endmodule
