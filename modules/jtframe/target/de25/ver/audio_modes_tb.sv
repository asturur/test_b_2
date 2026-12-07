// Exercise the ADV7513-facing I2S pins at both sample rates. A word starts
// on the rising BCLK edge following the LRCLK transition (standard I2S).
`timescale 1ns/1ps
module audio_modes_tb;
    reg clk = 0, reset = 1, fast = 0;
    reg [4:0] attenuation = 0;
    always #5 clk = !clk;
    wire bclk, lrclk, data;
    de25_mister_audio_v2 tx (
        .clk_audio(clk), .reset(reset), .core_left(16'hc134), .core_right(16'h26b9),
        .core_signed(1'b1), .attenuation(attenuation), .rate_96k(fast),
        .bit_clock(bclk), .word_clock(lrclk), .serial_data(data)
    );

    task check_stereo(input [15:0] left, right, input integer period);
        reg [31:0] samples;
        time t;
        repeat (3) @(negedge lrclk);
        @(posedge bclk);  // preceding right-channel LSB
        repeat (32) begin
            t = $time;
            @(posedge bclk);
            if ($time - t != period) $fatal(1,"BCLK period %t", $time - t);
            samples = {samples[30:0], data};
        end
        if (samples !== {left,right}) $fatal(1,"unexpected PCM %h",samples);
    endtask

    initial begin
        repeat (8) @(negedge clk);
        reset = 0;
        check_stereo(16'hc134,16'h26b9,160);
        fast = 1;
        attenuation = 1;
        check_stereo(16'he09a,16'h135c,80);
        attenuation = 16;
        check_stereo(0,0,80);
        fast = 0;
        attenuation = 0;
        check_stereo(16'hc134,16'h26b9,160);
        $display("PASS stereo I2S framing, 48/96 kHz, signed attenuation and mute");
        $finish;
    end
    initial #1000000 $fatal(1,"timeout");
endmodule
