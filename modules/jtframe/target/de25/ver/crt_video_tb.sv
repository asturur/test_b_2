`timescale 1ns/1ps

module crt_video_tb;
    localparam WIDTH = 64, TOTAL = 120, FIRST = 24, DIV = 8;
    reg clk = 0;
    always #5 clk = ~clk;
    reg ce = 0, hs = 0, vs = 0, hb = 1, vb = 1;
    reg [23:0] rgb = 0;
    wire [27:0] reference;
    wire [3:0] done;
    wire [21:0] gamma;
    assign gamma[20:0] = 0;

    arcade_video #(.WIDTH(WIDTH), .DW(24)) source (
        .clk_video(clk), .ce_pix(ce), .RGB_in(rgb), .HBlank(hb), .VBlank(vb),
        .HSync(hs), .VSync(vs), .NATIVE_VIDEO(reference), .gamma_bus(gamma),
        .fx(2'd0), .forced_scandoubler(1'b0), .hsize(5'd0)
    );

    int native_pixels = 0, native_lines = 0;
    always @(posedge clk) if (reference[27]) begin
        if (reference[24]) begin
            if (reference[15:8] !== 8'(native_pixels + FIRST) ||
                reference[7:0] !== ~reference[15:8]) $fatal(1, "Wrong ASCal source pixel");
            native_pixels++;
        end else if (native_pixels != 0) begin
            if (native_pixels != WIDTH) $fatal(1, "Wrong ASCal source width");
            native_pixels = 0;
            native_lines++;
        end
    end

    for (genvar n = 0; n < 4; n++) begin : cases
        localparam DOUBLE = n >= 2;
        localparam [3:0] SCALE = n[0] ? 4'd8 : 4'd7; // -8 or +8 menu steps
        wire [21:0] gamma;
        assign gamma[20:0] = 0;
        wire [27:0] native_video;
        wire crt_ce, crt_de, crt_hs;
        wire [7:0] crt_r, crt_g, crt_b;
        arcade_video #(.WIDTH(WIDTH), .DW(24)) dut (
            .clk_video(clk), .ce_pix(ce), .RGB_in(rgb), .HBlank(hb), .VBlank(vb),
            .HSync(hs), .VSync(vs), .NATIVE_VIDEO(native_video), .gamma_bus(gamma),
            .fx(2'd0), .forced_scandoubler(DOUBLE), .hsize({1'b1,SCALE}),
            .CE_PIXEL(crt_ce), .VGA_DE(crt_de), .VGA_HS(crt_hs),
            .VGA_R(crt_r), .VGA_G(crt_g), .VGA_B(crt_b)
        );

        localparam LINE_CLOCKS = TOTAL*DIV/(DOUBLE ? 2 : 1);
        localparam ACTIVE_CLOCKS = WIDTH*DIV*(n[0] ? 7 : 9)/(DOUBLE ? 16 : 8);
        int ticks = 0, hsync_at = 0, start_at = 0, pixels = 0, lines = 0, copies = 0;
        reg old_hs = 0, old_de = 0;
        reg [7:0] row, previous_row;
        assign done[n] = lines >= 8;

        always @(posedge clk) begin
            ticks++;
            if (native_video !== reference) $fatal(1, "CRT controls changed ASCal input (%0d)",n);
            if (ticks > 6*TOTAL*DIV) begin
                if (crt_hs && !old_hs) begin
                    if (hsync_at && ticks-hsync_at != LINE_CLOCKS)
                        $fatal(1, "Horizontal resizing changed line period (%0d, got %0d)",n,ticks-hsync_at);
                    hsync_at = ticks;
                end
                if (crt_ce && crt_de) begin
                    if (!old_de) begin
                        start_at = ticks;
                        pixels = 0;
                        row = crt_r;
                    end
                    if (start_at && (crt_r !== row || crt_g !== 8'(pixels + FIRST) || crt_b !== ~crt_g))
                        $fatal(1, "Wrong resized pixel (%0d, pixel %0d, RGB %h)",n,pixels,{crt_r,crt_g,crt_b});
                    pixels++;
                end
                if (old_de && !crt_de && start_at) begin
                    if (pixels != WIDTH || ticks-start_at != ACTIVE_CLOCKS)
                        $fatal(1, "Wrong resized line (%0d, %0d pixels, %0d clocks)",n,pixels,ticks-start_at);
                    if (lines != 0 && ((!DOUBLE && row != previous_row+1) ||
                        (DOUBLE && row != previous_row && row != previous_row+1)))
                        $fatal(1, "Invalid line order (%0d)",n);
                    if (DOUBLE && lines != 0 && row == previous_row) begin
                        if (copies != 1) $fatal(1, "More than two copies (%0d)",n);
                        copies++;
                    end else begin
                        if (DOUBLE && lines > 1 && copies != 2) $fatal(1, "Missing line copy (%0d)",n);
                        copies = 1;
                    end
                    pixels = 0;
                    start_at = 0;
                    previous_row = row;
                    lines++;
                end
            end
            old_hs <= crt_hs;
            old_de <= crt_de;
        end
    end

    initial begin
        for (int line = 0; line < 20; line++) begin
            for (int x = 0; x < TOTAL; x++) begin
                @(negedge clk);
                ce = 1;
                hs = x >= 106;
                vs = line == 0;
                hb = x < FIRST || x >= FIRST+WIDTH;
                vb = line < 3;
                rgb = {8'(line),8'(x),8'(~x)};
                @(negedge clk);
                ce = 0;
                repeat(DIV-2) @(negedge clk);
            end
            if (&done && native_lines >= 8) begin
                $display("PASS independent ASCal input and resized 1x and 2x CRT output");
                $finish;
            end
        end
        $fatal(1, "Did not see enough complete output lines");
    end
endmodule
