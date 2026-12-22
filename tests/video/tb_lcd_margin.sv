`timescale 1ns/1ps
// Margin in lcd.v. A PPU model draws one picture (every dot a different value); every output
// frame is compared dot by dot with the picture, the margin around it and the size of the frame.
module tb_lcd_margin;
  reg clk_sys = 0, clk_vid = 0;
  always #14.901 clk_sys = ~clk_sys;   // 33.55 MHz
  always #7.4506 clk_vid = ~clk_vid;   // 67.11 MHz
  reg [2:0] cediv = 0;
  wire ce = (cediv == 0);              // 4.19 MHz dots
  always @(posedge clk_sys) cediv <= cediv + 1'd1;

  reg  [2:0] margin = 0;
  reg        gbc = 1, sgb = 0, tint = 0;
  reg        lcd_clkena = 0, lcd_vs = 0;
  reg  [1:0] mode = 2;
  reg [14:0] data = 0;
  wire [7:0] r, g, b;
  wire       hbl, vbl, ce_pix;

  lcd dut(.clk_sys(clk_sys), .ce(ce), .lcd_clkena(lcd_clkena), .lcd_vs(lcd_vs), .shadow(1'b0),
    .data(data), .mode(mode), .isGBC(gbc), .pal1(24'hE0F8D0), .pal2(24'h88C070), .pal3(24'h346856), .pal4(24'h081820),
    .sgb_border_pix(16'h8000 | 16'h001F), .sgb_pal_en(1'b0), .sgb_en(sgb), .sgb_freeze(1'b0), .margin_mode(margin),
    .tint(tint), .inv(1'b0), .originalcolors(1'b1), .analog_wide(1'b0), .on(1'b1), .unsynced(1'b0),
    .clk_vid(clk_vid), .ce_pix(ce_pix), .hs(), .vs(), .hbl(hbl), .vbl(vbl), .h_cnt(), .v_cnt(),
    .r(r), .g(g), .b(b), .h_end());

  function automatic [14:0] pic(input integer a);
    reg [31:0] h;
    begin h = a * 32'd2654435761; h = h ^ (h >> 13); pic = h[14:0]; end
  endfunction
  // what the screen shows for a dot value
  function automatic [23:0] shown(input [14:0] d);
    if (gbc)       shown = {d[4:0], d[4:2], d[9:5], d[9:7], d[14:10], d[14:12]};
    else if (tint) shown = d[1:0] == 0 ? 24'hE0F8D0 : d[1:0] == 1 ? 24'h88C070 : d[1:0] == 2 ? 24'h346856 : 24'h081820;
    else           shown = d[1:0] == 0 ? 24'hFFFFFF : d[1:0] == 1 ? 24'hADADAD : d[1:0] == 2 ? 24'h525252 : 24'h000000;
  endfunction
  function automatic [23:0] margin_rgb(input [1:0] c);
    margin_rgb = gbc ? (c == 1 ? 24'hFFFFFF : c == 2 ? 24'hADADAD : 24'h000000) : shown({13'd0, c == 1 ? 2'd0 : c == 2 ? 2'd1 : 2'd3});
  endfunction

  // ---- PPU model: 456 dots x 154 lines ----
  integer dot = 0, line = 0;
  always @(posedge clk_sys) if (ce) begin
    lcd_clkena <= 0;
    lcd_vs <= 0;
    if (line < 144) begin
      mode <= (dot < 80) ? 2'd2 : (dot < 252) ? 2'd3 : 2'd0;
      if (dot >= 85 && dot < 245) begin
        lcd_clkena <= 1;
        data <= pic(line * 160 + dot - 85);
      end
    end else begin
      mode <= 2'd1;
      if (line == 144 && dot == 0) lcd_vs <= 1;
    end
    if (dot == 455) begin
      dot <= 0;
      line <= line == 153 ? 0 : line + 1;
    end else dot <= dot + 1;
  end

  // ---- one output frame into memory ----
  reg [23:0] px [0:256*256-1];
  integer x = 0, y = 0, w = 0, frames = 0, fw = 0, fh = 0, uneven = 0;
  reg vbl_1 = 1;
  always @(posedge clk_vid) if (ce_pix) begin
    vbl_1 <= vbl;
    if (!hbl && !vbl) begin
      if (y < 256 && x < 256) px[y*256 + x] = {r, g, b};
      x = x + 1;
    end else if (x != 0) begin
      if (y != 0 && x != w) uneven = uneven + 1;
      w = x; x = 0; y = y + 1;
    end
    if (vbl && !vbl_1) begin fw = w; fh = y; y = 0; frames = frames + 1; end
  end

  integer errors = 0;
  task run(input [2:0] m, input is_gbc, input is_tint, input is_sgb, input [255:0] name);
    integer i, j, gx, gy, x0, y0, bad, ew, eh, f;
    reg [23:0] want;
    begin
      @(frames); margin = m; gbc = is_gbc; tint = is_tint; sgb = is_sgb;
      @(frames); @(frames); uneven = 0; @(frames); #1;
      ew = is_sgb ? 256 : m[1:0] != 0 ? 200 : 160;
      eh = is_sgb ? 224 : m[1:0] != 0 ? 180 : 144;
      x0 = (ew - 160) / 2; y0 = (eh - 144) / 2;
      bad = 0;
      if (!is_sgb) for (j = 0; j < eh; j = j + 1) for (i = 0; i < ew; i = i + 1) begin
        gx = i - x0; gy = j - y0;
        if (gx >= 0 && gx < 160 && gy >= 0 && gy < 144) want = shown(pic(gy * 160 + gx));
        else if (m[2] && gx >= -1 && gx <= 160 && gy >= -1 && gy <= 144) want = margin_rgb(2'd1);
        else want = margin_rgb(m[1:0]);
        if (px[j*256 + i] !== want) begin
          bad = bad + 1;
          if (bad < 5) $display("  (%0d,%0d): %h, expected %h", i, j, px[j*256 + i], want);
        end
      end
      if (fw != ew || fh != eh || uneven != 0 || bad != 0) begin
        errors = errors + 1;
        $display("FAIL: %0s: %0dx%0d, %0d uneven lines, %0d wrong dots", name, fw, fh, uneven, bad);
      end else $display("ok:   %0s: %0dx%0d", name, fw, fh);
    end
  endtask

  // FPGA registers power up at zero; the simulator starts them at X.
  initial begin
    dut.pix_div_cnt = 0; dut.h_cnt = 0; dut.v_cnt = 0; dut.hb = 1; dut.vb = 1; dut.gb_hb = 1; dut.gb_vb = 1;
    dut.m_hb = 1; dut.m_vb = 1;
    dut.wait_vbl = 0; dut.vbuffer_inptr = 0; dut.vbuffer_outptr = 0; dut.lcd_freeze = 0; dut.blank_output = 0;
    dut.lcd_off_cnt = 0; dut.hs = 0; dut.vs = 0; dut.blank_de = 0;
  end

  initial begin
    run(3'b000, 1, 0, 0, "GBC, off");
    run(3'b001, 1, 0, 0, "GBC, white");
    run(3'b010, 1, 0, 0, "GBC, grey");
    run(3'b011, 1, 0, 0, "GBC, black");
    run(3'b110, 1, 0, 0, "GBC, white + grey");
    run(3'b111, 1, 0, 0, "GBC, white + black");
    run(3'b110, 0, 0, 0, "GB, white + grey");
    run(3'b111, 0, 1, 0, "GB with a palette, white + black");
    run(3'b011, 0, 0, 1, "Super Game Boy border wins");
    run(3'b000, 0, 0, 0, "GB, off again");
    if (errors != 0) $fatal(1, "FAIL");
    $display("PASS");
    $finish;
  end
endmodule
