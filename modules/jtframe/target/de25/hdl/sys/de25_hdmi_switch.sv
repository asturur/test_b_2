// Switch the ADV7513 bus and forwarded clock together. Both source clocks run
// continuously. Wait for each gate to acknowledge before changing either
// request, including when Main reverses a request during the handover.
module de25_hdmi_switch (
    input wire control_clk, direct,
    input wire native_clk, scaled_clk,
    input wire [26:0] native_video, scaled_video,
    output wire tx_clk,
    output wire [26:0] tx_video
);
    reg [1:0] request = 2'b01;
    (* altera_attribute = "-name SYNCHRONIZER_IDENTIFICATION \"FORCED IF ASYNCHRONOUS\"" *) reg [1:0] native_gate = 0, scaled_gate = 0;
    (* altera_attribute = "-name SYNCHRONIZER_IDENTIFICATION \"FORCED IF ASYNCHRONOUS\"" *) reg [1:0] ack_meta = 0, ack = 0;
    always @(negedge native_clk) native_gate <= {native_gate[0], request[1]};
    always @(negedge scaled_clk) scaled_gate <= {scaled_gate[0], request[0]};
    always @(posedge control_clk) begin
        ack_meta <= {native_gate[1], scaled_gate[1]};
        ack <= ack_meta;
        if (ack == request) begin
            if (request == 0) request <= direct ? 2'b10 : 2'b01;
            else if (request[1] != direct) request <= 0;
        end
    end
    // Hold the forwarded clock high during handover. Its rising edge
    // samples the data half a source period after the source registers.
    assign tx_clk = ~((native_clk & native_gate[1]) | (scaled_clk & scaled_gate[1]));
    // Change the bus select on the data launch edge. The preceding
    // falling edge may still sample the last pixel of a disabled route.
    reg native_data_enable = 0, scaled_data_enable = 0;
    always @(posedge native_clk) native_data_enable <= native_gate[1];
    always @(posedge scaled_clk) scaled_data_enable <= scaled_gate[1];
    assign tx_video = native_data_enable ? native_video : scaled_data_enable ? scaled_video : 27'd0;
endmodule
