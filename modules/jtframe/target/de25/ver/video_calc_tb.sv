// SPDX-License-Identifier: GPL-3.0-or-later
`timescale 1ns/1ps
module video_calc_tb;
    reg clk_vid=0, clk_sys=0, clk_100=0;
    always #20 clk_vid=~clk_vid;
    always #10 clk_sys=~clk_sys;
    always #5 clk_100=~clk_100;
    reg ce_pix=0, de=0, hs=0, vs=0, new_vmode=0;
    reg [4:0] par_num=0;
    wire [15:0] dout;
    video_calc dut(.clk_vid(clk_vid), .clk_sys(clk_sys), .clk_100(clk_100),
        .ce_pix(ce_pix), .de(de), .hs(hs), .vs(vs), .vs_hdmi(vs),
        .f1(1'b0), .new_vmode(new_vmode), .video_rotated(1'b0),
        .par_num(par_num), .dout(dout));

    task frame(input integer width, height, divider);
        integer x,y,p;
        begin
            for(y=0; y<height+24; y=y+1)
                for(x=0; x<width+32; x=x+1)
                    for(p=0; p<divider; p=p+1) begin
                        @(negedge clk_vid);
                        ce_pix=(p==0);
                        hs=(x>=width+24);
                        vs=(y<2);
                        de=(x>=16 && x<width+16 && y>=8 && y<height+8);
                    end
        end
    endtask

    task check(input integer width, height);
        begin
            ce_pix=0;
            par_num=2;
            repeat(4) @(negedge clk_sys);
            if(dout!==width) $fatal(1,"Width: expected %0d, got %0d",width,dout);
            par_num=4;
            repeat(4) @(negedge clk_sys);
            if(dout!==height) $fatal(1,"Height: expected %0d, got %0d",height,dout);
            $display("PASS: measured %0dx%0d",width,height);
        end
    endtask

    initial begin
        repeat(3) frame(256,224,4);
        check(256,224);
        new_vmode=1;
        repeat(3) frame(320,240,2);
        check(320,240);
        $finish;
    end
endmodule
