// The time text of screen_overlay ("Show Time"), for a picture of W x H:
//
//  - it sits at (4,4) of the picture in the 3x5 font, white, on a box two pixels wider than
//    the text on each side in which the picture is darkened, without the box's four corner
//    pixels, and nothing else is drawn;
//  - without a text nothing is drawn at all;
//  - the Fast Forward and the rewind icon stay as they are, the text stays white beside the
//    orange rewind icon;
//  - the loading screen shows no time text;
//  - an overlay built without CLOCK never draws it.
//
// The glyphs are read from the font ROM, so this checks where and which, not the drawing of
// a digit. The corner goes to the log as text. Run with tests/overlay/run.sh, which tries the
// game alone (160x144), with the margin (200x180) and with a Super Game Boy border (256x224).
`timescale 1ns/1ps

module tb_overlay_time;
  parameter W = 160, H = 144;

  reg clk = 0; always #5 clk = ~clk;
  reg de = 0, vs = 0, load_on = 0;
  reg  [2:0]  state = 0, tlen = 0;
  reg  [23:0] ttxt = 0;
  wire        px, dim, px0, dim0;
  wire [23:0] rgb, rgb0;

  screen_overlay #(.TITLE_N(11), .GBA(0), .CLOCK(1)) dut (.clk(clk), .ce(1'b1), .de(de), .vs(vs),
    .load_on(load_on), .save_phase(1'b0), .load_err(2'd0), .progress(8'd128), .title("PM_CRYSTAL\0"),
    .mbytes(6'd0), .state(state), .rew_level(3'd7), .sign_go(1'b0), .time_len(tlen), .time_txt(ttxt),
    .time_blink(1'b0), .ovl_px(px), .ovl_rgb(rgb), .ovl_dim(dim), .ovl_dim2(), .ovl_load());
  // the same without the time text: what the cores drew before
  screen_overlay #(.TITLE_N(11), .GBA(0)) plain (.clk(clk), .ce(1'b1), .de(de), .vs(vs),
    .load_on(load_on), .save_phase(1'b0), .load_err(2'd0), .progress(8'd128), .title("PM_CRYSTAL\0"),
    .mbytes(6'd0), .state(state), .rew_level(3'd7), .sign_go(1'b0), .time_len(tlen), .time_txt(ttxt),
    .time_blink(1'b0), .ovl_px(px0), .ovl_rgb(rgb0), .ovl_dim(dim0), .ovl_dim2(), .ovl_load());

  // ---- the font, for the expected picture ----
  reg  [5:0] fch = 0;
  reg  [2:0] frow = 0;
  wire [2:0] fbits;
  overlay_font_small font(.clk(clk), .ch(fch), .row(frow), .bits(fbits));
  reg [2:0] glyph [0:10][0:4];       // 0-9 and ":"

  // ---- one frame: what both overlays say for every pixel ----
  // bit 25 = drawn, bit 24 = darkened, 23:0 the colour if drawn
  reg [25:0] cap [0:W*H-1], cap0 [0:W*H-1];
  integer x, y, i, errors = 0;
  task frame;
    integer xx;
    begin
      #1 vs = 1; @(posedge clk); #1 vs = 0; repeat (20) @(posedge clk);
      for (y = 0; y < H; y = y + 1) begin
        for (xx = 0; xx < W + 3; xx = xx + 1) begin
          #1 de = xx < W;
          @(posedge clk);
          // the overlay answers 3 clocks later: pixel xx-3 of the stream is shown now
          if (xx >= 3) begin
            cap[y*W + xx - 3]  = {px,  dim,  px  ? rgb  : 24'd0};
            cap0[y*W + xx - 3] = {px0, dim0, px0 ? rgb0 : 24'd0};
          end
        end
        #1 de = 0; repeat (40) @(posedge clk);
      end
    end
  endtask
  // one frame for the overlay to take the inputs and the size, one to draw
  task shoot; begin frame; frame; end endtask

  // what a pixel must be with the text, given the overlay without it
  function [25:0] expected(input integer ex, input integer ey, input [25:0] base, input integer len, input [23:0] txt);
    integer ci, col, code;
    begin
      expected = base;
      if (len != 0 && ex >= 2 && ex < 5 + 4*len && ey >= 2 && ey < 11 &&
          !((ex == 2 || ex == 4 + 4*len) && (ey == 2 || ey == 10))) begin
        expected[24] = 1'b1;
        if (ex >= 4 && ey >= 4 && ey < 9) begin
          ci  = (ex - 4) / 4;
          col = (ex - 4) % 4;
          if (ci < len && col < 3) begin
            code = txt[4*(5 - ci) +: 4];
            if (glyph[code][ey - 4][2 - col]) expected = {2'b11, 24'hFFFFFF};
          end
        end
      end
    end
  endfunction

  task compare(input [8*32-1:0] what, input integer len);
    integer bad, lit, drawn0;
    reg [25:0] want;
    begin
      bad = 0; lit = 0; drawn0 = 0;
      for (y = 0; y < H; y = y + 1)
        for (x = 0; x < W; x = x + 1) begin
          want = expected(x, y, cap0[y*W + x], len, ttxt);
          if (cap[y*W + x] !== want) begin
            bad = bad + 1;
            if (bad < 6) $display("  (%0d,%0d) is %07x, expected %07x", x, y, cap[y*W + x], want);
          end
          if (cap[y*W + x][25] && !cap0[y*W + x][25]) lit = lit + 1;
          if (cap0[y*W + x][25]) drawn0 = drawn0 + 1;
        end
      if (bad != 0 || (len != 0 && lit < 20) || (len == 0 && lit != 0)) begin
        errors = errors + 1;
        $display("FAIL: %0s: %0d pixels differ, %0d text pixels", what, bad, lit);
      end else
        $display("ok:   %0s: %0d text pixels, %0d pixels of the icon", what, lit, drawn0);
      if (len != 0)
        for (y = 1; y < 12; y = y + 1) begin
          $write("      ");
          for (x = 1; x < 31; x = x + 1)
            $write("%s", cap[y*W + x][25] ? "#" : cap[y*W + x][24] ? "." : " ");
          $write("|\n");
        end
    end
  endtask

  integer n, same;
  initial begin
    for (i = 0; i < 11; i = i + 1)
      for (y = 0; y < 5; y = y + 1) begin
        fch = 6'h10 + i[5:0]; frow = y[2:0];
        @(posedge clk); @(posedge clk); #1 glyph[i][y] = fbits;
      end
    $display("picture of %0d x %0d", W, H);

    shoot;
    n = 0;
    for (i = 0; i < W*H; i = i + 1) if (cap[i][25:24] != 0) n = n + 1;
    if (n != 0) begin errors = errors + 1; $display("FAIL: %0d pixels touched without text or icon", n); end
    else $display("ok:   nothing drawn without a text");

    tlen = 3'd5; ttxt = {4'd1, 4'd2, 4'd10, 4'd3, 4'd4, 4'd0};  shoot; compare("12:34", 5);
    tlen = 3'd6; ttxt = {4'd9, 4'd8, 4'd7, 4'd10, 4'd6, 4'd5};  shoot; compare("987:65", 6);
    tlen = 3'd4; ttxt = {4'd0, 4'd10, 4'd0, 4'd7, 4'd0, 4'd0};  shoot; compare("0:07", 4);

    // the overlay without CLOCK drew nothing in all of these
    n = 0;
    for (i = 0; i < W*H; i = i + 1) if (cap0[i][25:24] != 0) n = n + 1;
    if (n != 0) begin errors = errors + 1; $display("FAIL: an overlay without CLOCK drew %0d pixels", n); end
    else $display("ok:   an overlay built without CLOCK draws no text");

    // with the icons
    tlen = 3'd5; ttxt = {4'd2, 4'd3, 4'd10, 4'd5, 4'd9, 4'd0};
    state = 3'd1; shoot; compare("23:59 and the 2x icon", 5);
    state = 3'd3; shoot; compare("23:59 and the 0.5x icon", 5);
    state = 3'd4; shoot; compare("23:59 and the rewind icon", 5);
    same = 0;
    for (i = 0; i < W*H; i = i + 1) if (cap0[i][25] && cap0[i][23:0] !== 24'hFFFFFF) same = same + 1;
    if (same < 10) begin errors = errors + 1; $display("FAIL: the rewind icon is not orange here"); end
    tlen = 3'd0; shoot; compare("the rewind icon alone", 0);
    state = 3'd0;

    // the text goes and comes with the setting
    tlen = 3'd5; shoot; compare("23:59 again", 5);
    tlen = 3'd0; shoot; compare("switched off", 0);

    // loading screen: the same picture with and without a time text
    load_on = 1; tlen = 3'd5; shoot;
    same = 0; n = 0;
    for (i = 0; i < W*H; i = i + 1) begin
      if (cap[i] !== cap0[i]) same = same + 1;
      if (cap[i][25]) n = n + 1;
    end
    if (same != 0 || n != W*H) begin
      errors = errors + 1;
      $display("FAIL: loading screen: %0d pixels changed by the time text, %0d of %0d drawn", same, n, W*H);
    end else $display("ok:   the loading screen shows no time text");
    // the loading screen stays for the gleam that ends it
    load_on = 0; repeat (28) frame; shoot; compare("23:59 after the loading screen", 5);

    if (errors == 0) $display("PASS"); else $display("FAILED (%0d)", errors);
    $finish;
  end
endmodule
