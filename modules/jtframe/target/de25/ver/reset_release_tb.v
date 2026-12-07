// SPDX-License-Identifier: GPL-3.0-or-later
`timescale 1ns/1ps
module reset_release_test;
reg clk_sys=0;
always #5 clk_sys=~clk_sys;
reg raw=0;
reg dwnld_busy=1;
`include "pll-lock-reset.vh"

assign pll_locked_raw=raw;
wire rst,rst_n,game_rst,game_rst_n;
jtframe_reset dut(.clk_sys(clk_sys),.clk_rom(clk_sys),.pxl_cen(1'b1),
 .sdram_init(1'b0),.ioctl_rom(1'b0),.dwnld_busy(dwnld_busy),
 .dip_flip(1'b0),.soft_rst(1'b0),
 .rst_req(1'b0),.pll_locked(pll_locked),.rst(rst),.rst_n(rst_n),
 .game_rst(game_rst),.game_rst_n(game_rst_n));
integer phase,edges;
initial begin
 #1;
 if(pll_locked!==0) $fatal(1,"Startup must hold reset");
 // The current framework holds game reset until a ROM download completes.
 repeat(3) @(negedge clk_sys);
 dwnld_busy=0;
 repeat(2) @(negedge clk_sys);
 for(phase=1;phase<=9;phase=phase+1) begin
  @(negedge clk_sys); #1; raw=0; #1;
  if(pll_locked!==0 || rst!==1) $fatal(1,"Lock loss must assert reset asynchronously");
  #(phase); #0.25; raw=1;
  for(edges=1;edges<=2;edges=edges+1) begin
   @(posedge clk_sys); #0.01;
   if(pll_locked!==0 || rst!==1) $fatal(1,"Reset released before synchronization");
  end
  repeat(20) @(posedge clk_sys);
  #0.01;
  if(pll_locked!==1 || rst!==0 || rst_n!==1 || game_rst!==0)
   $fatal(1,"Reset did not release after stable clock and lock");
 end
 $display("PASS: reset assertion and release across nine lock phases");
 $finish;
end
endmodule
