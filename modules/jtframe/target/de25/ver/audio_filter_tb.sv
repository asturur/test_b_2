`timescale 1ns/1ps
module audio_filter_tb;
 reg clk=0, acl=0, reset=1, uio=0, strobe=0; reg [15:0] din=0;
 always #5 clk=!clk; always #9 acl=!acl;
 reg [15:0] left=16'h1800; wire [15:0] right = -left;
 wire [15:0] ol,oright;
 de25_audio_control dut(.clk(clk),.audio_clk(acl),.reset(reset),.io_uio(uio),.io_strobe(strobe),
   .io_din(din),.core_l(left),.core_r(right),.core_signed(1'b1),.rate_96k(1'b1),.mix(2'b0),.pcm_l(ol),.pcm_r(oright));
 task word(input [15:0] v);
   @(negedge clk); din=v;uio=1;strobe=1;
   @(negedge clk);strobe=0;
 endtask
 integer samples=0, valid=0;
 always @(negedge acl) if(dut.processing.sample_ce) begin
   samples++;
   if ((samples%16)==0) left<=-left;
   if(samples>16450) begin
     if($isunknown({ol,oright})) $fatal(1,"unknown filtered audio");
     if($signed(ol)>30 && $signed(oright)<-30) valid++;
   end
 end
 initial begin
   repeat(10) @(negedge clk);reset=0;
   word('h39);word(0);word('ha000);word('h006b);word(0);word(0);word('h40);
   repeat(9) word(0);
   @(negedge clk);uio=0;
   repeat(12) @(negedge acl);
   if(dut.active[135:96]!=40'h4000000000) $fatal(1,"coefficients not committed");
   wait(samples==16650);
   if(valid<20) $fatal(1,"missing stereo signal after filter warmup (%d)",valid);
   $display("PASS filter transaction, stereo signal and DC blocker after warmup");$finish;
 end
endmodule
