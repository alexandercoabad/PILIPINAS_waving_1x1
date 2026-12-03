/*
 * Philippine flag waving + PILIPINAS 7-segment text, 640x480 VGA, one tile.
 * SPDX-License-Identifier: Apache-2.0
 * Developed by Alexander Co Abad
 *
 * A 128 x 64 pixel flag bounces around the screen like a DVD screensaver while it waves. The flag is drawn by
 * geometry (white triangle, sun with eight rays, three stars) instead of a bitmap ROM, and the wave moves whole
 * columns of 2 pixels by single pixels, so there are no steps larger than one pixel. Below it, "PILIPINAS" is
 * spelled out on 7-segment digits, one letter at a time, then shown whole.
 *
 * Pipeline (every stage is short, so that it closes timing at 50 MHz on GF180 although the pixel clock is 25 MHz):
 *   t0  pix_x, pix_y            -> flag position relative to the bouncing flag, text cell coordinates
 *   t1  registers               -> wave displacement and flag row; text segment shapes
 *   t2  registers               -> flag geometry and colour
 *   t3  output registers        (the syncs are delayed by three clocks to stay aligned)
 */

`default_nettype none

module tt_um_Pilipinas_waving_1x1 (
    input  wire [7:0] ui_in,
    output wire [7:0] uo_out,
    input  wire [7:0] uio_in,
    output wire [7:0] uio_out,
    output wire [7:0] uio_oe,
    input  wire       ena,
    input  wire       clk,
    input  wire       rst_n
);

    // ------------------------------------------------------------------ VGA timing
    wire        hsync_raw, vsync_raw, video_active;
    wire [9:0]  pix_x, pix_y;

    vga_sync_generator vga_sync_gen (
        .clk(clk),
        .reset(~rst_n),
        .hsync(hsync_raw),
        .vsync(vsync_raw),
        .display_on(video_active),
        .hpos(pix_x),
        .vpos(pix_y)
    );

    reg [2:0] hs_d, vs_d;
    always @(posedge clk) begin
        hs_d <= {hs_d[1:0], hsync_raw};
        vs_d <= {vs_d[1:0], vsync_raw};
    end

    // ------------------------------------------------------------------ bouncing flag and wave
    wire frame_start = (pix_x == 10'd0) & (pix_y == 10'd0);

    reg [9:0] left;                  // x of the flag's left edge
    reg [8:0] top;                   // y of the flag's nominal top edge
    reg       dir_x, dir_y;
    reg [5:0] wave_t;                // wave phase, advances one column (2 pixels) per frame
    reg [6:0] seg_t;                 // letter counter of the text, one step per frame

    always @(posedge clk) begin
        if (!rst_n) begin
            left   <= 10'd200;
            top    <= 9'd100;
            dir_x  <= 1'b1;
            dir_y  <= 1'b0;
            wave_t <= 6'd0;
            seg_t  <= 7'd0;
        end else if (frame_start) begin
            wave_t <= wave_t - 6'd1;
            seg_t  <= seg_t + 7'd1;
            left   <= dir_x ? left + 10'd1 : left - 10'd1;
            top    <= dir_y ? top + 9'd1 : top - 9'd1;
            if (left == 10'd1   && !dir_x) dir_x <= 1'b1;
            if (left == 10'd511 &&  dir_x) dir_x <= 1'b0;
            if (top  == 9'd12   && !dir_y) dir_y <= 1'b1;
            if (top  == 9'd308  &&  dir_y) dir_y <= 1'b0;
        end
    end

    // ---- t0 -> t1: position inside the flag's frame
    wire [10:0] xd = {1'b0, pix_x} - {1'b0, left};
    wire [10:0] yd = {1'b0, pix_y} - {2'b0, top};

    reg [6:0]  x1;
    reg [10:0] y1;
    reg        inx1;
    always @(posedge clk) begin
        x1   <= xd[6:0];
        y1   <= yd;
        inx1 <= (xd[10:7] == 4'd0) & video_active;
    end

    // ---- t1 -> t2: wave (columns of 2 pixels, displacement in single pixels)
    // One full sine period over the 128-pixel flag, amplitude 7 pixels, the same on every column (no clipping, no steps in the
    // amplitude), so neighbouring columns never differ by more than a pixel. The phase advances one column per frame.
    wire [5:0] ph = x1[6:1] - wave_t;

    reg [2:0] mag;                                   // round(7 * sin(pi * ph[4:0] / 32)), sign in ph[5]
    always @(*) begin
        case (ph[4:0])
            5'd0: mag = 3'd0;
            5'd1: mag = 3'd1;
            5'd2: mag = 3'd1;
            5'd3: mag = 3'd2;
            5'd4: mag = 3'd3;
            5'd5: mag = 3'd3;
            5'd6: mag = 3'd4;
            5'd7: mag = 3'd4;
            5'd8: mag = 3'd5;
            5'd9: mag = 3'd5;
            5'd10: mag = 3'd6;
            5'd11: mag = 3'd6;
            5'd12: mag = 3'd6;
            5'd13: mag = 3'd7;
            5'd14: mag = 3'd7;
            5'd15: mag = 3'd7;
            5'd16: mag = 3'd7;
            5'd17: mag = 3'd7;
            5'd18: mag = 3'd7;
            5'd19: mag = 3'd7;
            5'd20: mag = 3'd6;
            5'd21: mag = 3'd6;
            5'd22: mag = 3'd6;
            5'd23: mag = 3'd5;
            5'd24: mag = 3'd5;
            5'd25: mag = 3'd4;
            5'd26: mag = 3'd4;
            5'd27: mag = 3'd3;
            5'd28: mag = 3'd3;
            5'd29: mag = 3'd2;
            5'd30: mag = 3'd1;
            5'd31: mag = 3'd1;
        endcase
    end

    wire [10:0] row = ph[5] ? y1 + {8'd0, mag} : y1 - {8'd0, mag};

    reg [6:0] x2;
    reg [5:0] fy2;
    reg       in2;
    always @(posedge clk) begin
        x2  <= x1;
        fy2 <= row[5:0];
        in2 <= inx1 & ~row[10] & (row[9:6] == 4'd0);
    end

    // ---- t2: flag geometry, 1-pixel cells, fx = 0..127, fy = 0..63
    wire [6:0] fx = x2;
    wire [5:0] fy = fy2;

    // white triangle: fx < 2 * min(fy, 63 - fy)
    wire [4:0] a      = fy[5] ? ~fy[4:0] : fy[4:0];
    wire       in_tri = (fx[6:1] < {1'b0, a});

    // sun and rays share one 32 x 32 window at fx 4..35, fy 16..47 (the centroid of the white triangle);
    // dx, dy = distance from the centre of the window, 0 (the two middle cells) .. 15 (the edge)
    wire       win = ((fx[6:2] >= 5'd1) & (fx[6:2] <= 5'd8)) & (fy[5] ^ fy[4]);
    wire [2:0] wxh = fx[4:2] - 3'd1;
    wire [3:0] dx  = wxh[2] ? {wxh[1:0], fx[1:0]} : ~{wxh[1:0], fx[1:0]};
    wire [3:0] dy  = fy[4] ? ~fy[3:0] : fy[3:0];
    wire       sun   = win & ~dx[3] & ~dy[3] & ~(dx[2] & dx[0]) & ~(dy[2] & dy[0]) & (({1'b0, dx[2:0]} + {1'b0, dy[2:0]}) <= 4'd5);
    wire       ray_s = win & (((dx[3:0] == 4'd0) & ((dy[3] & ~dy[2] & ~dy[1]) | (~dy[3] & dy[2] & (dy[1] | dy[0])))) |
                              ((dy[3:0] == 4'd0) & ((dx[3] & ~dx[2] & ~dx[1]) | (~dx[3] & dx[2] & (dx[1] | dx[0])))));
    wire       ray_d = win & (dx[3:1] == dy[3:1]) & ~dx[3] & (dx[2] | dx[1]);

    // three five-point stars, 8 x 8: hoist corners (fx 0..7, fy 4..11 and 52..59) and the apex (fx 40..47, fy 28..35)
    wire st12 = (fx[6:3] == 4'd0) & ~a[4] & (a[3] ^ a[2]);
    wire st3  = (fx[6:3] == 4'd5) & (a[4:2] == 3'b111);
    wire [2:0] sr = {~fy[2], fy[1:0]};
    reg  [3:0] srow;                                 // left half of the mirror-symmetric star, bit 3 = outer column
    always @(*) begin
        case (sr)
            3'd0, 3'd1: srow = 4'b0001;
            3'd2:       srow = 4'b1111;
            3'd3:       srow = 4'b0111;
            3'd4, 3'd5: srow = 4'b0011;
            3'd6:       srow = 4'b0110;
            default:    srow = 4'b0100;
        endcase
    end
    wire [1:0] scm  = fx[2] ? ~fx[1:0] : fx[1:0];
    wire       star = (st12 | st3) & srow[~scm];

    wire gold   = sun | star | ray_s | ray_d;
    wire flag_r = in2 & (gold | in_tri | fy[5]);     // gold = R+G, white = all, red field
    wire flag_g = in2 & (gold | in_tri);
    wire flag_b = in2 & (~gold & (in_tri | ~fy[5])); // white or blue field

    // ------------------------------------------------------------------ PILIPINAS on 7-segment digits
    // 9 cells of 64 x 96 pixels from x = 32, y = 384. Segment a..g = bit 0..6. P I L I P I N A S
    wire [4:0] x5     = pix_x[9:5] - 5'd1;
    wire [3:0] digit  = x5[4:1];
    wire       win_t  = (pix_x[9:5] != 5'd0) & (pix_x[9:5] <= 5'd18) & (pix_y[9:7] == 3'b011) & ~(pix_y[6] & pix_y[5]);

    reg [6:0] led;
    always @(*) begin
        case (digit)
            4'd0, 4'd4: led = 7'b1110011;  // P
            4'd1, 4'd3, 4'd5: led = 7'b0000110;  // I
            4'd2: led = 7'b0111000;        // L
            4'd6: led = 7'b0110111;        // N
            4'd7: led = 7'b1110111;        // A
            default: led = 7'b1101101;     // S
        endcase
    end
    wire show_all = (seg_t[6:3] >= 4'd9);
    wire lit      = show_all | (seg_t[6:3] == digit);

    reg [5:0] rx1;
    reg [6:0] ry1;
    reg [6:0] led1;
    reg       win1;
    always @(posedge clk) begin
        rx1  <= {x5[0], pix_x[4:0]};
        ry1  <= pix_y[6:0];
        led1 <= lit ? led : 7'd0;
        win1 <= win_t & video_active;
    end

    // hexagonal segments: horizontal ones centred at x = 32, y = 9 / 49 / 89; vertical ones at x = 15 / 49, y = 29 / 69
    function [6:0] ad(input [6:0] p, input [6:0] q);
        ad = (p > q) ? p - q : q - p;
    endfunction

    wire [6:0] rx7 = {1'b0, rx1};
    wire [6:0] dxm = ad(rx7, 7'd32);
    wire [6:0] dya = ad(ry1, 7'd9);
    wire [6:0] dyg = ad(ry1, 7'd49);
    wire [6:0] dyd = ad(ry1, 7'd89);
    wire [6:0] dxl = ad(rx7, 7'd15);
    wire [6:0] dxr = ad(rx7, 7'd49);
    wire [6:0] dyu = ad(ry1, 7'd29);
    wire [6:0] dyl = ad(ry1, 7'd69);

    wire seg_a = (dya <= 7'd5) & ((dxm + dya) <= 7'd17);
    wire seg_g = (dyg <= 7'd5) & ((dxm + dyg) <= 7'd17);
    wire seg_d = (dyd <= 7'd5) & ((dxm + dyd) <= 7'd17);
    wire seg_f = (dxl <= 7'd5) & ((dxl + dyu) <= 7'd17);
    wire seg_b = (dxr <= 7'd5) & ((dxr + dyu) <= 7'd17);
    wire seg_e = (dxl <= 7'd5) & ((dxl + dyl) <= 7'd17);
    wire seg_c = (dxr <= 7'd5) & ((dxr + dyl) <= 7'd17);

    wire text_px = win1 & ((seg_a & led1[0]) | (seg_b & led1[1]) | (seg_c & led1[2]) | (seg_d & led1[3]) |
                           (seg_e & led1[4]) | (seg_f & led1[5]) | (seg_g & led1[6]));

    reg tp2;
    always @(posedge clk) tp2 <= text_px;

    // ------------------------------------------------------------------ output (t3)
    reg r_o, g_o, b_o;
    always @(posedge clk) begin
        r_o <= tp2 ? 1'b0 : flag_r;
        g_o <= tp2 ? 1'b1 : flag_g;
        b_o <= tp2 ? 1'b0 : flag_b;
    end

    assign uo_out  = {hs_d[2], b_o, g_o, r_o, vs_d[2], b_o, g_o, r_o};
    assign uio_out = 8'b00000000;
    assign uio_oe  = 8'b00000000;

    wire _unused_ok = &{ena, ui_in, uio_in, 1'b0};

endmodule
