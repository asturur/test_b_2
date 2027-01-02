// Exercise the same GP handshake, UIO configuration register, Direct Video
// blanking and physical clock/data handover as the DE25 top.
`timescale 1ns/1ps
module hdmi_modes_tb;
    reg native_clk = 0, scaled_clk = 0, reset = 1;
    always #7 native_clk = !native_clk;
    always #19 scaled_clk = !scaled_clk;
    reg [31:0] gp_out = 0;
    wire [15:0] din, cfg;
    wire uio, fpga, strobe, ack;
    de25_mister_gp_bridge bridge(.clk_sys(native_clk), .reset(reset),
        .hps_gp_out(gp_out), .io_wait(1'b0), .vs_wait(1'b0),
        .io_din(din), .io_uio(uio), .io_fpga(fpga), .io_strobe(strobe), .io_ack(ack));
    tri [45:0] bus;
    assign bus[35:33] = {fpga,uio,strobe};
    assign bus[31:16] = din;
    hps_io #(.CONF_STR("menu"), .STRLEN(4)) io (
        .clk_sys(native_clk), .HPS_BUS(bus), .platform_config(cfg));
    task send_word(input [15:0] word_in);
        @(negedge native_clk);
        gp_out[15:0] = word_in;
        gp_out[17] = 1;
        wait(ack === 1);
        @(negedge native_clk);
        gp_out[17] = 0;
        wait(ack === 0);
    endtask
    task set_config(input [15:0] value);
        gp_out[20] = 1;
        send_word(1);
        send_word(value);
        gp_out[20] = 0;
        repeat (5) @(negedge native_clk);
        if (cfg !== value) $fatal(1,"Main configuration missing");
    endtask

    reg [5:0] x = 0, y = 0;
    always @(posedge native_clk) begin
        if (x == 31) begin
            x <= 0;
            y <= y == 15 ? 0 : y + 1'b1;
        end else x <= x + 1'b1;
    end
    wire [23:0] rgb = {6'd0,y,6'd0,x};
    wire [26:0] native, scaled, pins;
    wire tx_clk;
    de25_direct_video dv (.clk_vid(native_clk), .ce_pix(1'b1), .csync_en(cfg[3]),
        .dv_data_osd(rgb), .dv_hs_osd(x < 3), .dv_vs_osd(y == 0),
        .dv_data(native[26:3]), .dv_hs(native[2]), .dv_vs(native[1]), .dv_de(native[0]));
    reg [26:0] scaled_word = 27'h4012345;
    always @(posedge scaled_clk) scaled_word <= scaled_word + 1'b1;
    assign scaled = scaled_word;
    reg [26:0] native_launched, scaled_launched;
    always @(posedge native_clk) native_launched <= native;
    always @(posedge scaled_clk) scaled_launched <= scaled;
    de25_hdmi_switch sw (.control_clk(native_clk), .direct(cfg[10] && !cfg[12]),
        .native_clk(native_clk), .scaled_clk(scaled_clk), .native_video(native),
        .scaled_video(scaled), .tx_clk(tx_clk), .tx_video(pins));

    time previous_edge = 0;
    always @(tx_clk) begin
        if (previous_edge && $time - previous_edge < 7) $fatal(1,"short HDMI clock pulse");
        previous_edge = $time;
    end
    task check_mode(input bit direct);
        time edge_time;
        integer active, different_sync;
        reg [5:0] pixel_x, pixel_y;
        repeat (40) @(posedge native_clk);
        active = 0;
        different_sync = 0;
        @(posedge tx_clk);
        repeat (1024) begin
            edge_time = $time;
            @(posedge tx_clk);
            if ($time-edge_time != (direct ? 14 : 38)) $fatal(1,"wrong HDMI clock");
            if (pins !== (direct ? native_launched : scaled_launched)) $fatal(1,"wrong HDMI bus");
            if (pins[0]) active++;
            if (direct) begin
                pixel_x = pins[8:3];
                pixel_y = pins[20:15];
                if (pins[1] !== (pixel_y == 0)) $fatal(1,"wrong native vertical sync");
                if (pins[2] !== (pixel_x < 3)) different_sync++;
                if (pixel_x == 16 && pixel_y == 6 && pins[0] !== 1) $fatal(1,"missing native DE");
                if (pixel_x == 1 && pins[0] !== 0) $fatal(1,"missing native horizontal blanking");
            end
        end
        if (direct && ((different_sync != 0) !== cfg[3])) $fatal(1,"wrong composite sync");
        if (!active || active == 1024) $fatal(1,"missing active pixels or blanking");
    endtask
    initial begin
        repeat (4) @(negedge native_clk);
        reset = 0;
        set_config(0);
        check_mode(0);
        set_config(16'h0400);
        check_mode(1);
        set_config(16'h1400);
        check_mode(0);
        set_config(16'h0408);
        check_mode(1);
        set_config(0);
        check_mode(0);
        $display("PASS scaled HDMI, native Direct Video, composite sync selection, framebuffer override, return to scaled");
        $finish;
    end
    initial #500000 $fatal(1,"timeout");
endmodule
