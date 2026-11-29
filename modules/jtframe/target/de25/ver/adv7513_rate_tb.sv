// Decode the transmitter programming sequence on the two-wire bus.
`timescale 1ns/1ps
module adv7513_rate_tb;
    reg clk = 0, reset_n = 0, fast = 0, ack = 0;
    always #5 clk = !clk;
    tri1 scl, sda;
    assign sda = ack ? 1'b0 : 1'bz;
    wire done, error;
    adv7513_init #(.CLOCK_HZ(800000),.I2C_HZ(100000)) dut (
        .clk(clk), .reset_n(reset_n), .interrupt_n(1'b1), .rate_96k(fast),
        .scl(scl), .sda(sda), .done(done), .ack_error(error)
    );

    reg [23:0] frame;
    reg [7:0] settings[256];
    integer bits = 0, bytes = 0, writes = 0;
    reg active = 0;
    always @(negedge sda) if (scl) begin
        active = 1;
        bits = 0;
        bytes = 0;
    end
    always @(posedge sda) if (scl) active = 0;
    always @(posedge scl) if (active) begin
        if (bits == 8) begin
            bits = 0;
            bytes = bytes + 1;
            if (bytes == 3 && frame[23:16] == 8'h72) begin
                settings[frame[15:8]] = frame[7:0];
                writes = writes + 1;
            end
        end else begin
            frame = {frame[22:0],sda};
            bits = bits + 1;
        end
    end
    always @(negedge scl) ack = active && bits == 8;

    task check_program(input [7:0] n_mid, fs, input integer expected);
        wait(done);
        if (error || writes != expected || settings[1] !== 0 ||
                settings[2] !== n_mid || settings[3] !== 0 || settings[8'h15] !== fs)
            $fatal(1,"ADV7513 bus writes=%0d, N=%h%h%h, FS=%h",writes,
                   settings[1],settings[2],settings[3],settings[8'h15]);
    endtask
    initial begin
        repeat (3) @(negedge clk);
        reset_n = 1;
        check_program('h18,'h20,34);
        fast = 1;
        wait(!done);
        check_program('h30,'ha0,68);
        fast = 0;
        wait(!done);
        check_program('h18,'h20,102);
        $display("PASS ADV7513 I2C audio registers at 48, 96 and 48 kHz");
        $finish;
    end
    initial #2000000 $fatal(1,"timeout");
endmodule
