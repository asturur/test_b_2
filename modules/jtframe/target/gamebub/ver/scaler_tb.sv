// SPDX-License-Identifier: GPL-3.0-or-later
// Check the generated Rev 4 scaler in physical scan order.
module scaler_tb #(
    parameter integer WIDTH=384, HEIGHT=224, ARX=4, ARY=3, LATENCY=3, DEPTH=4,
    parameter bit BANKED=1, ROTATION=BANKED
);
    bit clock, reset, io_hdmi, io_integer, io_vblank;
    bit [1:0] io_rotation;
    bit [9:0] io_x, io_y;
    wire io_visible, io_read, io_lineBufferCompatible, io_bilinear;
    wire io_portrait, io_reverse, io_prefill;
    wire [8:0] io_fractionX, io_fractionY;
    wire [$clog2(WIDTH)-1:0] io_sourceX;
    wire [$clog2(HEIGHT)-1:0] io_sourceY;
    wire [$clog2(WIDTH*HEIGHT)-1:0] io_address;

    // firtool prunes unused ports, including the linear address on banked builds.
    GameBubScaler dut(.*);

    task automatic tick;
        #1 clock=1;
        #1 clock=0;
    endtask

    // Exact pixel-center mapping, expressed in units of 1/(2*dst).
    function automatic integer coordinate(input integer d,src,dst,input bit reverse);
        integer n,last;
        begin
            n=(2*d+1)*src-dst;
            last=(src-1)*2*dst;
            if (n<0) n=0;
            if (n>last) n=last;
            coordinate=reverse ? last-n : n;
        end
    endfunction

    function automatic integer absdiff(input integer a,b);
        absdiff=a>b ? a-b : b-a;
    endfunction

    bit page;
`ifdef TEST_BRAM
    localparam BITS=3*DEPTH;
    bit write_page,write_enable,host;
    bit [$clog2(WIDTH)-1:0] wx;
    bit [$clog2(HEIGHT)-1:0] wy;
    bit [23:0] host_address;
    wire [15:0] host_data;
    wire host_done;
    wire [BITS-1:0] pixel;
    wire [2:0][BITS-1:0] neighbors;
    wire [23:0] mixed;

    // A checkerboard, a ramp and isolated bright lines. Invert all three
    // on the other page to expose stale reads. Corners have unique labels.
    function automatic [BITS-1:0] color(input bit p,input integer x,y);
        reg [DEPTH-1:0] r,g,b;
        begin
            r={DEPTH{x[0]^y[0]}};
            g=DEPTH'(x+3*y);
            b={DEPTH{x==17 || y==23}};
            if ((x==0 || x==WIDTH-1) && (y==0 || y==HEIGHT-1)) begin
                r={DEPTH{x==0}};
                g={DEPTH{y==0}};
                b={DEPTH{y!=0 && x!=0}};
            end
            color=p ? ~{r,g,b} : {r,g,b};
        end
    endfunction

    Framebuffer fb(
        .clock(clock), .reset(reset), .io_av(clock),
        .io_write(write_enable), .io_writePage(write_page),
        .io_writeX(wx), .io_writeY(wy), .io_writePixel(color(write_page,wx,wy)),
        .io_completed(page), .io_displayPage(page), .io_displayRead(io_read),
        .io_displayX(io_sourceX), .io_displayY(io_sourceY), .*,
        .io_pixel(pixel), .io_neighbors(neighbors), .io_readyFrame(),
        .io_host_address(host_address), .io_host_enable(host), .io_host_write(1'b0),
        .io_host_dataRead(host_data), .io_host_done(host_done)
    );
    GameBubBilinear mixer(
        .clock(clock), .io_pixels({neighbors,pixel}),
        .*,
        .io_color_r(mixed[23:16]), .io_color_g(mixed[15:8]), .io_color_b(mixed[7:0])
    );

    task automatic preload;
        begin
            write_enable=1;
            for (integer p=0;p<2;p++) begin
                write_page=p;
                for (integer y=0;y<HEIGHT;y++) for (integer x=0;x<WIDTH;x++) begin
                    wx=x;
                    wy=y;
                    tick();
                end
            end
            write_enable=0;
        end
    endtask

    // Sweep the linear screenshot interface while writing the opposite page.
    task automatic screenshot(input bit p);
        begin
            page=p;
            write_page=!p;
            write_enable=1;
            for (integer y=0;y<HEIGHT;y++) for (integer x=0;x<WIDTH;x++) begin
                wx=x;
                wy=y;
                // On odd X, collide with the opposite page's neighbor for
                // one cycle. The host can wait, the video writer cannot.
                wx=x&~1;
                host_address=2*(y*WIDTH+x);
                host=1;
                tick();
                if (host_done!==0) $fatal(1,"Early SPI response");
                tick();
                if (x&1) begin
                    if (host_done!==0) $fatal(1,"SPI ignored write conflict");
                    wx=x;
                    tick();
                end
                if (host_done!==1 || host_data!==16'(color(p,x,y)))
                    $fatal(1,"SPI page %b (%0d,%0d): got %h expected %h",p,x,y,host_data,color(p,x,y));
                host=0;
                tick();
            end
            write_enable=0;
        end
    endtask

    function automatic integer expand(input [BITS-1:0] c,input integer channel);
        integer value;
        begin
            value=c[channel*DEPTH+:DEPTH];
            expand=DEPTH==4 ? value*17 : value*36+(value>>1);
        end
    endfunction

    integer peak_error=0;
    task automatic check_color(input integer dx,dy,w,h,turn);
        integer nx,ny,x0,x1,y0,y1,fx,fy,top,bottom,ideal,err,denx,deny;
        reg [BITS-1:0] a,b,c,d;
        begin
            denx=2*(turn==0 ? w : h);
            deny=2*w;
            nx=turn==0 ? coordinate(dx,WIDTH,w,0) : coordinate(dy,WIDTH,h,turn==3);
            ny=turn==0 ? (dy*HEIGHT/h)*deny : coordinate(dx,HEIGHT,w,turn==2);
            x0=nx/denx;
            y0=ny/deny;
            x1=x0==WIDTH-1 ? x0 : x0+1;
            y1=y0==HEIGHT-1 ? y0 : y0+1;
            fx=nx%denx;
            fy=ny%deny;
            a=color(page,x0,y0);
            b=color(page,x1,y0);
            c=color(page,x0,y1);
            d=color(page,x1,y1);
            for (integer ch=0;ch<3;ch++) begin
                top=expand(a,ch)*(denx-fx)+expand(b,ch)*fx;
                bottom=expand(c,ch)*(denx-fx)+expand(d,ch)*fx;
                ideal=(top*(deny-fy)+bottom*fy+denx*deny/2)/(denx*deny);
                err=absdiff(mixed[ch*8+:8],ideal);
                if (err>peak_error) peak_error=err;
                if ($isunknown(mixed) || err>1 || (err!=0 && (fx==0 && fy==0 || a==b && b==c && c==d)))
                    $fatal(1,"Turn %0d (%0d,%0d) channel %0d got %d expected %d",turn,dx,dy,ch,mixed[ch*8+:8],ideal);
            end
        end
    endtask
`endif

    task automatic scan(input bit hdmi, integer_mode, input integer request);
        integer w,h,left,top,dx,dy,n,scale,x,y,fx,fy,sx,sy,delay;
        bit active,fetch,portrait,filtered,prefill;
        begin
            io_hdmi=hdmi;
            io_integer=integer_mode;
            io_rotation=request;
            page=!page;
            io_vblank=1;
            tick();
            io_vblank=0;
            // A new request must not affect any pixel of this frame.
            io_integer=!integer_mode;
            io_rotation=request^3;
            portrait=ROTATION && !hdmi && request>=2;
            filtered=portrait || (BANKED && !integer_mode);
            delay=LATENCY+(filtered ? 2 : 0);
            scale=WIDTH<=360 && HEIGHT<=240 ? 2 : 1;
            if (portrait) begin
                w=480*ARY/ARX<720 ? 480*ARY/ARX : 720;
                h=480;
            end else if (filtered && 2*HEIGHT<=480 && (2*HEIGHT*ARX+ARY/2)/ARY<=720) begin
                h=2*HEIGHT;
                w=(h*ARX+ARY/2)/ARY;
            end else begin
                w=integer_mode ? WIDTH*scale : (480*ARX/ARY<720 ? 480*ARX/ARY : 720);
                h=integer_mode ? HEIGHT*scale : (720*ARY/ARX<480 ? 720*ARY/ARX : 480);
            end
`ifdef TEST_HDMI_LINE_BUFFER
            if (hdmi && io_lineBufferCompatible !== (h >= 2*HEIGHT))
                $fatal(1,"Incorrect HDMI line-buffer compatibility for Integer=%b",integer_mode);
`endif
            left=(hdmi ? 0 : 12)+(720-w)/2;
            top=(480-h)/2;
            n=0;
            for (integer line=-6;line<(hdmi ? 480 : 800);line++) begin
                for (integer dot=-130;dot<(hdmi ? 720 : 480)+2;dot++) begin
                    x=hdmi ? dot : line;
                    y=hdmi ? line : dot;
                    io_x=x;
                    io_y=y;
                    #1;
                    dx=x-left;
                    dy=y-top;
                    active=dx>=0 && dx<w && dy>=0 && dy<h;
                    fx=dx+(hdmi ? delay : 0);
                    fy=dy+(hdmi ? 0 : delay);
                    fetch=fx>=0 && fx<w && fy>=0 && fy<h;
                    prefill=portrait && WIDTH==512 && fx>=0 && fx<w && fy>=-32 && fy<0;
                    if (io_visible!==active || io_read!==(fetch || prefill) ||
                        (BANKED && io_bilinear!==filtered) || (ROTATION && io_portrait!==portrait) ||
                        (ROTATION && WIDTH==512 && io_prefill!==prefill))
                        $fatal(1,"Window HDMI=%b integer=%b request=%d (%0d,%0d)",hdmi,integer_mode,request,x,y);
                    if (portrait && fetch) begin
                        sx=coordinate(fy,WIDTH,h,request==3);
                        sy=coordinate(fx,HEIGHT,w,request==2);
                        if (absdiff((io_sourceX*512+io_fractionX)*2*h,sx*512)>2*h ||
                            absdiff((io_sourceY*512+io_fractionY)*2*w,sy*512)>2*w)
                            $fatal(1,"Bilinear coordinates at (%0d,%0d)",x,y);
                    end else if (prefill) begin
                        sx=16*(fy+32);
                        if (io_sourceX!==(request==3 ? 511-sx : sx))
                            $fatal(1,"Wrong porch prefetch at %d",fy);
                    end else if (!portrait && filtered && fetch) begin
                        sx=coordinate(fx,WIDTH,w,0);
                        if (absdiff((io_sourceX*512+io_fractionX)*2*w,sx*512)>2*w ||
                            io_sourceY!==fy*HEIGHT/h)
                            $fatal(1,"Horizontal interpolation at (%0d,%0d)",x,y);
                    end else if (!portrait) begin
                        sx=fx*WIDTH/w;
                        sy=fy*HEIGHT/h;
                        if (!BANKED && io_address!==(fetch ? sy*WIDTH+sx : 0))
                            $fatal(1,"Linear address at (%0d,%0d)",x,y);
                        if (BANKED && fetch && (io_sourceX!==sx || io_sourceY!==sy))
                            $fatal(1,"Nearest coordinates at (%0d,%0d)",x,y);
                    end
                    if (active) begin
`ifdef TEST_BRAM
                        if (filtered) check_color(dx,dy,w,h,portrait ? request : 0);
                        else if (pixel!==color(page,dx*WIDTH/w,dy*HEIGHT/h))
                            $fatal(1,"Wrong nearest pixel at (%0d,%0d)",x,y);
`endif
                        n=n+1;
                    end
                    tick();
                end
            end
            if (n!=w*h) $fatal(1,"Incorrect visible area");
            $display("PASS HDMI=%b integer=%b request=%0d %0dx%0d at (%0d,%0d)",hdmi,integer_mode,request,w,h,left,top);
        end
    endtask

    initial begin
        reset=1;
        tick();
        reset=0;
`ifdef TEST_BRAM
        preload();
        screenshot(0);
        screenshot(1);
`endif
        scan(0,0,1);
        scan(0,1,1);
        if (ROTATION) begin
            scan(0,0,2);
            scan(0,0,3);
            scan(0,1,2);
            scan(0,1,3);
        end
        scan(1,0,2);
        scan(1,1,3);
        scan(0,0,0);
`ifdef TEST_BRAM
        $display("Peak RGB error %0d",peak_error);
`endif
        $display("PASS %0dx%0d AR %0d/%0d latency %0d LCD and HDMI",WIDTH,HEIGHT,ARX,ARY,LATENCY);
        $finish;
    end
endmodule
