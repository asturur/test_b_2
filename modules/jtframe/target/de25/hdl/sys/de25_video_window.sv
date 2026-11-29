// Main's aspect presets and output limits for the fixed 640x480 DE25 scaler.
module de25_video_window (
    input wire clk, io_uio, io_strobe,
    input wire [15:0] io_din,
    input wire [12:0] arx, ary,
    input wire hdmi_vs, native_vs, core_fb_en,
    input wire [4:0] core_format,
    input wire [31:0] core_base,
    input wire [11:0] core_width, core_height,
    input wire [13:0] core_stride,
    output reg vs_wait = 0,
    output reg [15:0] response = 0,
    output reg [11:0] hmin = 0, hmax = 639, vmin = 0, vmax = 479,
    output wire [11:0] width, height,
    output reg [4:0] attenuation = 0,
    output reg linux_fb = 0, linux_filter = 0,
    output reg [5:0] fb_format = 0,
    output reg [31:0] fb_base = 0,
    output reg [11:0] fb_width = 0, fb_height = 0,
    output reg [13:0] fb_stride = 0,
    output reg [2:0] scaler_filter = 0,
    output reg [11:0] coef_addr = 0,
    output reg [9:0] coef_data = 0,
    output reg coef_wr = 0, mask_wr = 0,
    output reg [15:0] mask_data = 0
);
    reg have_command = 0, free_scale = 0;
    reg [7:0] command;
    reg [3:0] word_index;
    reg [11:0] fb_hmin = 0, fb_hmax = 639, fb_vmin = 0, fb_vmax = 479;
    reg [12:0] arc1x = 0, arc1y = 0, arc2x = 0, arc2y = 0;
    reg [11:0] hset = 0, vset = 0;
    wire [12:0] x = ary ? arx : arx == 1 ? arc1x : arx == 2 ? arc2x : 13'd0;
    wire [12:0] y = ary ? ary : arx == 1 ? arc1y : arx == 2 ? arc2y : 13'd0;
    (* ASYNC_REG = "TRUE" *) reg [2:0] hdmi_vs_pipe = 0, native_vs_pipe = 0;
    reg [7:0] frame_count = 0, fb_checksum = 0;
    wire [5:0] format = linux_fb ? fb_format : {1'b0,core_format};
    wire [7:0] fb_flags = {linux_fb,(linux_fb || core_fb_en),format};
    wire [11:0] fw = linux_fb ? fb_width : core_width;
    wire [11:0] fh = linux_fb ? fb_height : core_height;
    wire [31:0] base = linux_fb ? fb_base : core_base;
    wire [13:0] stride = linux_fb ? fb_stride : core_stride;
    always @(posedge clk) begin
        hdmi_vs_pipe <= {hdmi_vs_pipe[1:0],hdmi_vs};
        native_vs_pipe <= {native_vs_pipe[1:0],native_vs};
        if (native_vs_pipe[2:1] == 2'b01) frame_count <= frame_count + 1'b1;
        fb_checksum <= fb_flags ^ fw[7:0] ^ fw[11:8] ^ fh[7:0] ^ fh[11:8]
                       ^ x[7:0] ^ x[11:8] ^ y[7:0] ^ y[11:8] ^ (x[12] | y[12]);
        if (!io_uio || io_strobe) response <= 0;
        coef_wr <= 0;
        mask_wr <= 0;
        if (!io_uio) have_command <= 0;
        else if (io_strobe) begin
            if (!have_command) begin
                command <= io_din[7:0];
                word_index <= 0;
                have_command <= 1;
                case (io_din)
                    16'h30: vs_wait <= 1;
                    16'h40: response <= fb_checksum;
                    16'h42: response <= {1'b1,frame_count};
                endcase
            end else begin
                word_index <= word_index + 1'b1;
                case (command)
                    8'h26: attenuation <= io_din[4:0];
                    8'h27: vset <= io_din[11:0];
                    8'h2a: if (word_index[0]) begin
                        coef_wr <= 1;
                        coef_data <= io_din[9:0];
                    end else coef_addr <= io_din[11:0];
                    8'h2b: scaler_filter <= io_din[2:0];
                    8'h2f: case (word_index)
                        0: {linux_fb,linux_filter,fb_format} <= {io_din[15:14],io_din[5:0]};
                        1: fb_base[15:0] <= io_din;
                        2: fb_base[31:16] <= io_din;
                        3: fb_width <= io_din[11:0];
                        4: fb_height <= io_din[11:0];
                        5: fb_hmin <= io_din[11:0];
                        6: fb_hmax <= io_din[11:0];
                        7: fb_vmin <= io_din[11:0];
                        8: fb_vmax <= io_din[11:0];
                        9: fb_stride <= io_din[13:0];
                    endcase
                    8'h37: {free_scale,hset} <= {io_din[15],io_din[11:0]};
                    8'h3e: begin mask_wr <= 1; mask_data <= io_din; end
                    8'h40: case (word_index)
                        0: response <= {(x[12] | y[12]),x[11:0]};
                        1: response <= {(x[12] | y[12]),y[11:0]};
                        2: response <= fb_flags;
                        3: response <= fw;
                        4: response <= fh;
                        5: response <= base[15:0];
                        6: response <= base[31:16];
                        7: response <= stride;
                    endcase
                    8'h3a: case (word_index)
                        0: arc1x <= io_din[12:0];
                        1: arc1y <= io_din[12:0];
                        2: arc2x <= io_din[12:0];
                        3: arc2y <= io_din[12:0];
                    endcase
                endcase
            end
        end
        if (hdmi_vs_pipe[2:1] == 2'b01) vs_wait <= 0;
    end
    assign width  = hset && hset < 640 ? hset : 12'd640;
    assign height = vset && vset < 480 ? vset : 12'd480;


    reg start = 0;
    reg [11:0] factor, numerator, denominator, w, h;
    wire busy;
    wire [23:0] result;
    sys_umuldiv #(12,12,12) ratio (.clk(clk), .start(start), .busy(busy),
        .mul1(factor), .mul2(numerator), .div(denominator), .result(result), .remainder());
    reg [2:0] state = 0;
    always @(posedge clk) begin
        start <= 0;
        case (state)
            0: begin
                w <= width;
                h <= height;
                if (linux_fb) begin
                    hmin <= fb_hmin; hmax <= fb_hmax;
                    vmin <= fb_vmin; vmax <= fb_vmax;
                end else if (!x || !y || free_scale) state <= 3;
                else if (x[12] || y[12]) begin
                    if (x[11:0] < width) w <= x[11:0];
                    if (y[11:0] < height) h <= y[11:0];
                    state <= 3;
                end else begin
                    factor <= height;
                    numerator <= x[11:0];
                    denominator <= y[11:0];
                    start <= 1;
                    state <= 1;
                end
            end
            1: if (!busy && !start) begin
                if (result <= width) begin
                    w <= result[11:0];
                    state <= 3;
                end else begin
                    factor <= width;
                    numerator <= denominator;
                    denominator <= numerator;
                    start <= 1;
                    state <= 2;
                end
            end
            2: if (!busy && !start) begin
                if (result < height) h <= result[11:0];
                state <= 3;
            end
            3: begin
                hmin <= (12'd640 - w) >> 1;
                hmax <= ((12'd640 - w) >> 1) + w - 1'b1;
                vmin <= (12'd480 - h) >> 1;
                vmax <= ((12'd480 - h) >> 1) + h - 1'b1;
                state <= 0;
            end
        endcase
    end
endmodule
