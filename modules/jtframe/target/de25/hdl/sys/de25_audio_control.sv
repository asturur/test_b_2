// Main programs the audio filter with UIO command 0x39. Commit a complete
// transaction before transferring coefficients into the audio domain.
module de25_audio_control (
    input wire clk, audio_clk, reset, io_uio, io_strobe,
    input wire [15:0] io_din, core_l, core_r,
    input wire core_signed, rate_96k,
    input wire [1:0] mix,
    output wire [15:0] pcm_l, pcm_r
);
    localparam [169:0] DEFAULTS = {2'd0,32'd7056000,40'd4258969,8'd3,8'd3,8'd1,
                                    -24'd6216759,24'd6143386,-24'd2023767};
    reg [169:0] committed = DEFAULTS;
    reg [1:0] boost;
    reg [4:0] shift;
    reg [31:0] rate;
    reg [39:0] cx;
    reg [7:0] cx0,cx1,cx2;
    reg [23:0] cy0,cy1,cy2;
    reg have_cmd = 0, filter_cmd = 0;
    reg [3:0] index;
    always @(posedge clk) begin
        if (!io_uio) begin
            if (filter_cmd) committed <= {boost,rate,cx >> shift,cx0,cx1,cx2,cy0,cy1,cy2};
            have_cmd <= 0;
            filter_cmd <= 0;
        end else if (io_strobe) begin
            if (!have_cmd) begin
                have_cmd <= 1;
                filter_cmd <= io_din == 16'h39;
                index <= 0;
                shift <= 0;
                {boost,rate,cx,cx0,cx1,cx2,cy0,cy1,cy2} <= DEFAULTS;
            end else if (filter_cmd) begin
                index <= index + 1'b1;
                case (index)
                    0: {boost,shift} <= io_din[6:0];
                    1: rate[15:0] <= io_din;
                    2: rate[31:16] <= io_din;
                    3: cx[15:0] <= io_din;
                    4: cx[31:16] <= io_din;
                    5: cx[39:32] <= io_din[7:0];
                    6: cx0 <= io_din[7:0];
                    7: cx1 <= io_din[7:0];
                    8: cx2 <= io_din[7:0];
                    9: cy0[15:0] <= io_din;
                    10: cy0[23:16] <= io_din[7:0];
                    11: cy1[15:0] <= io_din;
                    12: cy1[23:16] <= io_din[7:0];
                    13: cy2[15:0] <= io_din;
                    14: cy2[23:16] <= io_din[7:0];
                endcase
            end
        end
    end
    (* altera_attribute = "-name SYNCHRONIZER_IDENTIFICATION \"FORCED IF ASYNCHRONOUS\"" *) reg [169:0] meta = DEFAULTS, sync = DEFAULTS;
    reg [169:0] active = DEFAULTS;
    reg filter_reset = 1;
    (* altera_attribute = "-name SYNCHRONIZER_IDENTIFICATION \"FORCED IF ASYNCHRONOUS\"" *) reg [1:0] fast_sync = 0;
    always @(posedge audio_clk) begin
        meta <= committed;
        sync <= meta;
        fast_sync <= {fast_sync[0],rate_96k};
        filter_reset <= reset || (sync == meta && active != sync);
        if (sync == meta) active <= sync;
    end
    de25_audio_processing processing (
        .clk(audio_clk), .reset(filter_reset), .sample_rate(fast_sync[1]), .is_signed(core_signed),
        .boost(active[169:168]), .flt_rate(active[167:136]), .cx(active[135:96]),
        .cx0(active[95:88]), .cx1(active[87:80]), .cx2(active[79:72]),
        .cy0(active[71:48]), .cy1(active[47:24]), .cy2(active[23:0]),
        .att(5'd0), .mix(mix), .core_l(core_l), .core_r(core_r),
        .alsa_l(16'd0), .alsa_r(16'd0), .al(pcm_l), .ar(pcm_r)
    );
endmodule
