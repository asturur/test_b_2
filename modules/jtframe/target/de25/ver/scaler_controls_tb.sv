// Check Main's window, framebuffer and polyphase commands against the fixed raster.
`timescale 1ns/1ps
module scaler_controls_tb;
    reg clk = 0, uio = 0, strobe = 0;
    reg [15:0] din;
    reg [12:0] arx=5, ary=4;
    wire [11:0] hmin,hmax,vmin,vmax,w,h,fw,fh,coef_addr;
    wire fb, filter, coef_wr, mask_wr;
    wire [15:0] mask_data;
    wire [13:0] stride;
    wire [31:0] base;
    wire [5:0] format;
    wire [2:0] scaler_filter;
    wire [9:0] coef_data;
    always #5 clk = !clk;
    de25_video_window dut(.clk(clk),.io_uio(uio),.io_strobe(strobe),.io_din(din),
        .arx(arx),.ary(ary),.hmin(hmin),.hmax(hmax),.vmin(vmin),.vmax(vmax),
        .width(w),.height(h),.linux_fb(fb),.linux_filter(filter),.fb_format(format),
        .fb_base(base),.fb_width(fw),.fb_height(fh),.fb_stride(stride),
        .mask_wr(mask_wr),.mask_data(mask_data),.scaler_filter(scaler_filter),.coef_addr(coef_addr),.coef_data(coef_data),.coef_wr(coef_wr));
    reg [4:0] col = 0, row = 0;
    always @(posedge clk) begin
        col <= col + 1'b1;
        if (col == 31) row <= row + 1'b1;
    end
    wire [23:0] masked;
    shadowmask mask(.clk(clk),.clk_sys(clk),.cmd_wr(mask_wr),.cmd_in(mask_data),.enable(!fb),
        .din(24'ha05028),.hs_in(col==0),.vs_in(row==0),.de_in(col>3),.brd_in(col<6),.dout(masked));
    task word(input [15:0] value);
        @(negedge clk); uio=1; strobe=1; din=value;
        @(negedge clk); strobe=0;
    endtask
    task finish_command;
        @(negedge clk); uio=0;
    endtask
    task window(input [11:0] x1,x2,y1,y2);
        repeat(200) @(negedge clk);
        if ({hmin,hmax,vmin,vmax} !== {x1,x2,y1,y2}) $fatal(1,"window %d..%d, %d..%d",hmin,hmax,vmin,vmax);
    endtask
    initial begin
        window(20,619,0,479);
        ary=9; arx=16;
        window(0,639,60,419);
        word('h2f); word('hc004); word('h0000); word('h3100); word(320); word(240);
        word(2); word(637); word(4); word(475); word(1280); finish_command();
        window(2,637,4,475);
        if (!fb || !filter || format!=4 || base!='h31000000 || fw!=320 || fh!=240 || stride!=1280)
            $fatal(1,"framebuffer descriptor");
        word('h2a); word('habc); word('h321);
        if (!coef_wr || coef_addr!='habc || coef_data!='h321) $fatal(1,"polyphase coefficients");
        finish_command(); word('h2b); word(3); finish_command();
        if(scaler_filter!=3) $fatal(1,"scaler filter");
        word('h3e); word('h6abc);
        if (!mask_wr || mask_data!='h6abc) $fatal(1,"shadowmask command");
        finish_command();
        word('h2f); word(0); finish_command(); window(0,639,60,419);
        word('h3e); word('h0008); word('h2000); word('h4000); word('h6400); finish_command();
        repeat(2048) @(negedge clk);
        if (masked !== 24'ha00000) $fatal(1,"scaled shadowmask %h",masked);
        word('h2f); word('h8004); finish_command();
        repeat(16) @(negedge clk);
        if (masked !== 24'ha05028) $fatal(1,"host framebuffer shadowmask bypass");
        $display("PASS 5:4 and 16:9 windows, host framebuffer, scaler filter, coefficients");
        $finish;
    end
endmodule
