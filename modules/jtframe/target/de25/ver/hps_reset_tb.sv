`timescale 1ns/1ps
module hps_reset_tb;
    reg clk = 0, req_n = 1;
    always #5 clk = !clk;
    wire ack_n, pending;
    de25_hps_warm_reset_handshake dut(.clk(clk),.reset_req_n(req_n),
                                      .reset_ack_n(ack_n),.reset_pending(pending));
    task tick;
        @(posedge clk); #1;
    endtask
    initial begin
        for (integer i=0;i<8;i++) begin
            tick();
            if (ack_n !== 1 || pending !== (i<2)) $fatal(1,"spurious cold-start handshake");
        end
        repeat(4) begin
            @(negedge clk); #2 req_n=0; #1;
            if (!pending || !ack_n) $fatal(1,"asynchronous reset assertion");
            tick(); if (!ack_n) $fatal(1,"early ACK on edge 1");
            tick(); if (!ack_n) $fatal(1,"early ACK on edge 2");
            tick(); if (ack_n) $fatal(1,"missing ACK");
            @(negedge clk); req_n=1;
            repeat(3) begin
                tick(); if (ack_n || !pending) $fatal(1,"early release");
            end
            tick(); if (!ack_n || pending) $fatal(1,"missing release");
        end
        $display("PASS HPS idle cold start and three-edge warm-reset acknowledgement");
        $finish;
    end
endmodule
