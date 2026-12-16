`timescale 1ns/1ps

module scandoubler_tb;
    reg clk = 0;
    always #5 clk = ~clk;

    wire full_done, half_done, fractional_done, fast_done;
    check_lines #(.DIV(4)) full_depth(clk, full_done);
    check_lines #(.DIV(5), .HALF_DEPTH(1)) half_depth(clk, half_done);
    check_lines #(.DIV(4), .FRACTIONAL(1)) fractional(clk, fractional_done);
    check_lines #(.DIV(2)) fast(clk, fast_done);

    reg hs = 0, vs = 0;
    wire [23:0] scan_rgb [0:3];
    wire [3:0] scan_hs, scan_vs, scan_de, scan_ce;
    for (genvar i = 0; i < 4; i++) begin : intensity
        localparam [1:0] MODE = i;
        scanlines dut (
            .clk(clk), .scanlines(MODE), .din(24'hc08040),
            .hs_in(hs), .vs_in(vs), .de_in(1'b1), .ce_in(1'b1),
            .dout(scan_rgb[i]), .hs_out(scan_hs[i]), .vs_out(scan_vs[i]),
            .de_out(scan_de[i]), .ce_out(scan_ce[i])
        );
    end

    task check_intensity(input bit dimmed);
        repeat(5) @(negedge clk);
        if (scan_rgb[0] !== 24'hc08040 ||
            scan_rgb[1] !== (dimmed ? 24'h906030 : 24'hc08040) ||
            scan_rgb[2] !== (dimmed ? 24'h302010 : 24'hc08040) ||
            scan_rgb[3] !== (dimmed ? 24'h000000 : 24'hc08040))
            $fatal(1, "Wrong scanline intensity (dimmed=%b)", dimmed);
        if (scan_de !== 4'hf || scan_ce !== 4'hf ||
            scan_hs !== {4{hs}} || scan_vs !== {4{vs}})
            $fatal(1, "Scanlines changed video timing");
    endtask

    initial begin
        check_intensity(0);
        hs = 1;
        check_intensity(0);
        hs = 0;
        check_intensity(1);
        hs = 1;
        check_intensity(1);
        hs = 0;
        check_intensity(0);
        hs = 1;
        check_intensity(0);
        hs = 0;
        check_intensity(1);
        vs = 1;
        check_intensity(1);
        vs = 0;
        check_intensity(0);
        wait(full_done && half_done && fractional_done && fast_done);
        $display("PASS scandoubler line replay, sync, blanking, and all four scanline strengths");
        $finish;
    end

    initial begin
        #20000;
        $fatal(1, "Scandoubler timed out");
    end
endmodule

module check_lines #(
    parameter DIV = 4,
    parameter FRACTIONAL = 0,
    parameter HALF_DEPTH = 0
)(input clk, output reg done = 0);
    localparam WIDTH = 8, TOTAL = 14, SYNC = 11, FIRST = 2;
    localparam BITS = HALF_DEPTH ? 4 : 8;
    localparam FINAL_LINE = 7;

    reg ce = 0, hs = 0, vs = 0, hb = 1, vb = 1;
    reg [3*BITS-1:0] rgb = 0;
    wire ce_out, hs_out, vs_out, hb_out, vb_out;
    wire [3*BITS-1:0] rgb_out;
    scandoubler #(.LENGTH(WIDTH), .HALF_DEPTH(HALF_DEPTH)) dut (
        .clk_vid(clk), .ce_pix(ce), .hs_in(hs), .vs_in(vs), .hb_in(hb), .vb_in(vb),
        .double_scan(1'b1), .resize(1'b0), .scale(4'd0),
        .r_in(rgb[3*BITS-1:2*BITS]), .g_in(rgb[2*BITS-1:BITS]), .b_in(rgb[BITS-1:0]),
        .ce_pix_out(ce_out), .hs_out(hs_out), .vs_out(vs_out),
        .hb_out(hb_out), .vb_out(vb_out),
        .r_out(rgb_out[3*BITS-1:2*BITS]), .g_out(rgb_out[2*BITS-1:BITS]),
        .b_out(rgb_out[BITS-1:0])
    );

    function automatic bit hblank(input int line, x);
        return x < FIRST || x >= FIRST + (line == 2 ? WIDTH-2 : WIDTH);
    endfunction

    function automatic bit vblank(input int line);
        return line == 3 || line == 4;
    endfunction

    function automatic [3*BITS-1:0] color(input int line, x);
        reg [BITS-1:0] r, g, b;
        r = 3*line + x;
        g = line + 3*x;
        b = line + x + 1;
        return {r,g,b};
    endfunction

    initial begin
        for (int line = 0; line <= FINAL_LINE; line++) begin
            for (int x = 0; x < TOTAL; x++) begin
                @(negedge clk);
                ce = 1;
                hs = x >= SYNC;
                vs = line == 3;
                hb = hblank(line, x);
                vb = vblank(line);
                rgb = color(line, x);
                @(negedge clk);
                ce = 0;
                repeat(DIV - 2 + (FRACTIONAL && ((line*TOTAL + x) & 1))) @(negedge clk);
            end
        end
    end

    // The first complete capture starts on line 1, after the first HS edge.
    int expected_line = 1, expected_x = 0, copy = 0;
    always @(posedge clk) begin
        #1;
        if (ce_out) begin
            if (done ||
                hs_out !== (expected_x >= SYNC) || vs_out !== (expected_line == 3) ||
                hb_out !== hblank(expected_line, expected_x) || vb_out !== vblank(expected_line) ||
                rgb_out !== ((hblank(expected_line, expected_x) || vblank(expected_line)) ?
                             {3*BITS{1'b0}} : color(expected_line, expected_x)))
                $fatal(1, "Wrong output at line %0d, copy %0d, x=%0d (divider %0d)",
                    expected_line, copy, expected_x, DIV);

            expected_x++;
            if (expected_x == TOTAL) begin
                expected_x = 0;
                copy++;
                if (copy == 2) begin
                    copy = 0;
                    expected_line++;
                    if (expected_line == FINAL_LINE) done = 1;
                end
            end
        end
    end
endmodule
