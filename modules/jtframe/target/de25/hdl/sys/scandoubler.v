//
// scandoubler.v
// 
// Copyright (c) 2015 Till Harbaum <till@harbaum.org> 
// Copyright (c) 2017-2021 Alexey Melnikov
// 
// This source file is free software: you can redistribute it and/or modify 
// it under the terms of the GNU General Public License as published 
// by the Free Software Foundation, either version 3 of the License, or 
// (at your option) any later version. 
// 
// This source file is distributed in the hope that it will be useful,
// but WITHOUT ANY WARRANTY; without even the implied warranty of 
// MERCHANTABILITY or FITNESS FOR A PARTICULAR PURPOSE.  See the 
// GNU General Public License for more details.
// 
// You should have received a copy of the GNU General Public License 
// along with this program.  If not, see <http://www.gnu.org/licenses/>.

module scandoubler #(
    parameter LENGTH = 768,
    parameter HALF_DEPTH = 0,
    parameter HSIZE_STEP = 64,
    parameter DWIDTH = HALF_DEPTH ? 4 : 8
)(
    input              clk_vid,
    input              ce_pix,
    input              double_scan, resize,
    input [3:0]        scale,
    input              hs_in, vs_in, hb_in, vb_in,
    input [DWIDTH-1:0] r_in, g_in, b_in,

    output reg         ce_pix_out = 0,
    output reg         use_buffer = 0,
    output reg         hs_out = 0,
    output reg         vs_out = 0,
    output reg         hb_out = 1,
    output reg         vb_out = 1,
    output [DWIDTH-1:0] r_out, g_out, b_out
);

localparam AW = LENGTH > 1 ? $clog2(LENGTH) : 1;
localparam HW = 12;
localparam TW = HW + 8;

reg old_ce = 0, old_hs = 0;
wire input_pixel = ce_pix && !old_ce;
// Start each stored line at the falling edge of the positive sync pulse.
wire new_line = input_pixel && old_hs && !hs_in;

reg [7:0] elapsed = 0, period = 0;
reg seen_pixel = 0, output_step = 0, native_step = 0;
wire [7:0] next_elapsed = &elapsed ? elapsed : elapsed + 1'b1;

// Two output pixels per input pixel, even when the pixel divider is odd.
always @(posedge clk_vid) begin
    old_ce <= ce_pix;
    native_step <= input_pixel;
    output_step <= input_pixel || (period > 1 && next_elapsed == (period >> 1));
    elapsed <= next_elapsed;
    if (input_pixel) begin
        old_hs <= hs_in;
        seen_pixel <= 1;
        elapsed <= 0;
        if (seen_pixel) period <= next_elapsed;
    end
end

reg write_bank = 0, input_line = 0, line_ready = 0;
reg input_vs = 0, input_vb = 1, line_vs = 0, line_vb = 1;
reg [HW-1:0] input_x = 0, input_sync = 0, input_start = 0;
reg [HW-1:0] line_length = 0, line_sync = 0, line_start = 0, line_end = 0;
reg [AW:0] write_count = 0;
wire [AW:0] write_pos = new_line ? 0 : write_count;
wire capture = input_pixel && (input_line || new_line) && !hb_in && write_pos < LENGTH;

reg [TW-1:0] line_ticks = 0, first_tick = 0, end_tick = 0, sync_tick = 0;
reg was_capturing = 0;
always @(posedge clk_vid) begin
    line_ticks <= new_line ? 1 : line_ticks + 1'b1;
    if (new_line) begin
        first_tick <= 0;
        end_tick <= 0;
        sync_tick <= 0;
    end else if (input_pixel) begin
        if (capture && !was_capturing) first_tick <= line_ticks;
        if (!capture && was_capturing) end_tick <= line_ticks;
        if (hs_in && !old_hs) sync_tick <= line_ticks;
    end
    if (input_pixel) was_capturing <= capture;
end

// Match the CRT scale menu: +1..+8 and -8..-1, in units of 1/HSIZE_STEP.
// Split the change across both porches, leaving room for sync and blanking.
wire [3:0] scale_abs = scale[3] ? -scale : scale + 1'b1;
wire [TW-1:0] picture_ticks = end_tick - first_tick;
wire [TW+3:0] scale_product = picture_ticks * scale_abs;
wire [TW-1:0] half_change = scale_product >> ($clog2(HSIZE_STEP)+1);
wire [TW-1:0] back_guard = {{(TW-10){1'b0}},period,2'b00};
wire [TW-1:0] front_guard = {{(TW-8){1'b0}},period};
wire [TW-1:0] front_room = sync_tick - end_tick;
wire [TW-1:0] back_slack = first_tick > back_guard ? first_tick - back_guard : 0;
wire [TW-1:0] front_slack = front_room > front_guard ? front_room - front_guard : 0;
wire [TW-1:0] porch_slack = back_slack < front_slack ? back_slack : front_slack;
wire [TW-1:0] change = !scale[3] && half_change > porch_slack ? porch_slack : half_change;
wire [TW-1:0] start_delta = scale[3] ? change : -change;
wire [TW-1:0] resized_start = first_tick + start_delta;
wire [TW-1:0] resized_end = end_tick - start_delta;
wire [TW-1:0] next_start = resized_start >> double_scan;
wire [TW-1:0] next_end = resized_end >> double_scan;
wire [TW-1:0] next_duration = next_end - next_start;

reg line_double = 0, line_resize = 0;
reg [TW-1:0] replay_length = 0, replay_sync = 0;
reg [TW-1:0] replay_start = 0, replay_end = 0, replay_duration = 0;
reg [AW:0] replay_pixels = 0;
always @(posedge clk_vid) if (new_line) begin
    use_buffer <= double_scan || resize;
    line_double <= double_scan;
    line_resize <= resize && write_count != 0 && first_tick < end_tick &&
                   end_tick <= sync_tick && sync_tick < line_ticks &&
                   next_duration >= {{(TW-AW-1){1'b0}},write_count};
    replay_length <= line_ticks >> double_scan;
    replay_sync <= sync_tick >> double_scan;
    replay_start <= next_start;
    replay_end <= next_end;
    replay_duration <= next_duration;
    replay_pixels <= write_count;
end

// Write one bank and replay the completed bank. The RAM holds active pixels;
// counters recreate the horizontal blanking and sync for each copy.
always @(posedge clk_vid) begin
    if (new_line) begin
        line_ready <= input_line;
        line_length <= input_x;
        line_sync <= input_sync;
        line_start <= input_start;
        line_end <= input_start + write_count;
        line_vs <= input_vs;
        line_vb <= input_vb;
        input_line <= 1;
        input_x <= 1;
        input_sync <= 0;
        input_start <= 0;
        input_vs <= vs_in;
        input_vb <= vb_in;
        write_bank <= ~write_bank;
        write_count <= 0;
    end else if (input_pixel && input_line) begin
        input_x <= input_x + 1'b1;
        if (hs_in && !old_hs) input_sync <= input_x;
    end
    if (capture) begin
        write_count <= write_pos + 1'b1;
        if (write_pos == 0) begin
            input_start <= new_line ? 0 : input_x;
            input_vb <= vb_in;
        end
    end
end

reg [HW-1:0] read_x = 0;
reg [AW-1:0] read_addr = 0;
reg second_copy = 0, copies_done = 0;
reg [TW-1:0] replay_tick = 0, phase = 0;
// Spread the stored pixels over the adjusted active interval. The line and
// sync counters still run in fabric clocks, independent of the pixel cadence.
wire [TW:0] next_phase = {1'b0,phase} + {{(TW-AW){1'b0}},replay_pixels};
// The extra bit is the borrow from subtracting the duration.
wire [TW+1:0] wrapped_phase = {1'b0,next_phase} - {2'b0,replay_duration};
wire timed_picture = replay_tick >= replay_start && replay_tick < replay_end;
wire timed_step = replay_tick == replay_start || !wrapped_phase[TW+1];
wire normal_step = line_double ? output_step : native_step;
wire blank_step = normal_step || replay_tick == 0 || replay_tick == replay_sync || replay_tick == replay_end;
wire in_picture = line_resize ? timed_picture : read_x >= line_start && read_x < line_end;
wire read_pixel = line_ready && !copies_done &&
                  (line_resize ? (timed_picture ? timed_step : blank_step) : normal_step);
wire [TW-1:0] next_replay_tick = replay_tick + 1'b1;
wire [HW-1:0] next_read_x = read_x + 1'b1;
wire end_copy = line_ready && !copies_done && (line_resize ? next_replay_tick == replay_length :
                                               read_pixel && next_read_x == line_length);
wire [3*DWIDTH-1:0] buffered_rgb;

jtframe_rpwp_ram #(.AW(AW+1), .DW(3*DWIDTH)) line_ram (
    .clk     ( clk_vid                                ),
    .wr_addr ( {write_bank ^ new_line, write_pos[AW-1:0]} ),
    .din     ( {r_in,g_in,b_in}                        ),
    .we      ( capture && !vb_in                       ),
    .rd_addr ( {~write_bank,read_addr}                  ),
    .dout    ( buffered_rgb                           )
);

assign {r_out,g_out,b_out} = hb_out || vb_out ? 0 : buffered_rgb;

always @(posedge clk_vid) begin
    ce_pix_out <= read_pixel;
    if (read_pixel) begin
        hs_out <= line_resize ? replay_tick >= replay_sync : read_x >= line_sync;
        vs_out <= line_vs;
        hb_out <= !in_picture;
        vb_out <= line_vb;
    end

    if (new_line) begin
        read_x <= 0;
        read_addr <= 0;
        replay_tick <= 0;
        phase <= 0;
        second_copy <= 0;
        copies_done <= 0;
    end else if (end_copy) begin
        read_x <= 0;
        read_addr <= 0;
        replay_tick <= 0;
        phase <= 0;
        second_copy <= 1;
        copies_done <= !line_double || second_copy;
    end else begin
        replay_tick <= next_replay_tick;
        if (line_resize && timed_picture && replay_tick != replay_start)
            phase <= timed_step ? wrapped_phase[TW-1:0] : next_phase[TW-1:0];
        if (read_pixel) begin
            read_x <= next_read_x;
            if (in_picture) read_addr <= read_addr + 1'b1;
        end
    end
end

endmodule
