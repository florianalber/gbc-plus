`timescale 1ns/1ps
// Frame blending in lcd.v (GBC core). A PPU model draws three different
// pictures in turn (every dot a different color). With blending on, every
// output frame must be the per-channel rounded mean of two pictures that
// follow each other; with blending off, one unchanged picture. No frame may
// show stale buffer content.
module tb_lcd_blend;
  parameter integer OFF_FRAMES = 5, ON_FRAMES = 10, END_FRAMES = 4;

  reg clk_sys = 0, clk_vid = 0;
  always #14.901 clk_sys = ~clk_sys;   // 33.55 MHz
  always #7.4506 clk_vid = ~clk_vid;   // 67.11 MHz
  reg [2:0] cediv = 0;
  wire ce = (cediv == 0);              // 4.19 MHz dots
  always @(posedge clk_sys) cediv <= cediv + 1'd1;

  reg blend_en = 0;
  reg lcd_clkena = 0, lcd_vs = 0;
  reg [1:0] mode = 2;
  reg [14:0] data = 0;
  wire [7:0] r, g, b;
  wire hbl, vbl, ce_pix;

  lcd #(.FRAME_BLEND(1)) dut(.clk_sys(clk_sys), .ce(ce), .lcd_clkena(lcd_clkena), .lcd_vs(lcd_vs), .shadow(1'b0),
    .data(data), .mode(mode), .isGBC(1'b1), .pal1(24'd0), .pal2(24'd0), .pal3(24'd0), .pal4(24'd0),
    .sgb_border_pix(16'd0), .sgb_pal_en(1'b0), .sgb_en(1'b0), .sgb_freeze(1'b0),
    .tint(1'b0), .inv(1'b0), .originalcolors(1'b1), .analog_wide(1'b0), .on(1'b1), .blend_en(blend_en),
    .clk_vid(clk_vid), .ce_pix(ce_pix), .hs(), .vs(), .hbl(hbl), .vbl(vbl), .h_cnt(), .v_cnt(),
    .r(r), .g(g), .b(b), .h_end());

  function automatic [14:0] pic(input integer p, input integer a);
    reg [31:0] h;
    begin
      h = (a * 32'd2654435761) ^ (p * 32'h9E3779B1) ^ (a >> 3);
      h = h ^ (h >> 13);
      pic = h[14:0];
    end
  endfunction
  function automatic [4:0] mean5(input [4:0] a, input [4:0] b);
    reg [5:0] s; begin s = a + b + 1; mean5 = s[5:1]; end
  endfunction
  function automatic [14:0] mix(input [14:0] a, input [14:0] b);
    mix = {mean5(a[14:10], b[14:10]), mean5(a[9:5], b[9:5]), mean5(a[4:0], b[4:0])};
  endfunction

  // ---- PPU model: 456 dots x 154 lines ----
  integer dot = 0, line = 0, frame = 0;
  always @(posedge clk_sys) if (ce) begin
    lcd_clkena <= 0;
    lcd_vs <= 0;
    if (line < 144) begin
      mode <= (dot < 80) ? 2'd2 : (dot < 252) ? 2'd3 : 2'd0;
      if (dot >= 85 && dot < 245) begin
        lcd_clkena <= 1;
        data <= pic(frame % 3, line * 160 + dot - 85);
      end
    end else begin
      mode <= 2'd1;
      if (line == 144 && dot == 0) lcd_vs <= 1;
    end
    if (dot == 455) begin
      dot <= 0;
      if (line == 153) begin line <= 0; frame <= frame + 1; end else line <= line + 1;
    end else dot <= dot + 1;
  end

  // ---- Checker ----
  integer x = 0, y = 0, a, k, kind = -1, last_kind = -1, frame_out = 0, bad = 0, mixed = 0, plain = 0, order = 0;
  reg [14:0] got;
  reg in_frame = 0;
  always @(posedge clk_vid) if (ce_pix) begin
    if (!hbl && !vbl) begin
      in_frame = 1;
      a = y * 160 + x;
      got = {b[7:3], g[7:3], r[7:3]};
      if (kind < 0) begin
        for (k = 5; k >= 0; k = k - 1)
          if (got == (k < 3 ? pic(k, a) : mix(pic(k - 3, a), pic((k - 2) % 3, a)))) kind = k;
        if (kind < 0 && frame_out >= 2) begin bad = bad + 1; if (bad < 10) $display("frame %0d dot %0d (%0d,%0d): %h fits nothing", frame_out, a, x, y, got); end
      end else if (got != (kind < 3 ? pic(kind, a) : mix(pic(kind - 3, a), pic((kind - 2) % 3, a))) && frame_out >= 2) begin
        bad = bad + 1; if (bad < 10) $display("frame %0d dot %0d (%0d,%0d): %h does not fit kind %0d", frame_out, a, x, y, got, kind);
      end
      x = x + 1;
    end else if (x == 160) begin
      x = 0; y = y + 1;
    end
    if (vbl && in_frame && y >= 144) begin
      in_frame = 0;
      if (frame_out >= 2) begin
        if (kind >= 3) mixed = mixed + 1; else plain = plain + 1;
        if (last_kind >= 3 && kind >= 3 && kind != 3 + (last_kind - 3 + 1) % 3) order = order + 1;
        if (last_kind >= 0 && last_kind < 3 && kind >= 0 && kind < 3 && kind != (last_kind + 1) % 3) order = order + 1;
      end
      $display("out frame %0d: kind %0d", frame_out, kind);
      last_kind = kind; kind = -1; frame_out = frame_out + 1; x = 0; y = 0;
    end
  end

  // FPGA registers power up at zero; the simulator starts them at X.
  initial begin
    dut.pix_div_cnt = 0; dut.h_cnt = 0; dut.v_cnt = 0; dut.hb = 1; dut.vb = 1; dut.gb_hb = 1; dut.gb_vb = 1;
    dut.wait_vbl = 0; dut.vbuffer_inptr = 0; dut.vbuffer_outptr = 0; dut.lcd_freeze = 0; dut.blank_output = 0;
    dut.lcd_off_cnt = 0; dut.hs = 0; dut.vs = 0; dut.last_addr = 0; dut.blank_de = 0;
  end

  initial begin
    #( OFF_FRAMES * 16742706.0 );
    blend_en = 1;
    #( ON_FRAMES * 16742706.0 );
    blend_en = 0;
    #( END_FRAMES * 16742706.0 );
    $display("plain %0d, mixed %0d, bad dots %0d, order errors %0d", plain, mixed, bad, order);
    if (bad != 0 || order != 0 || mixed < ON_FRAMES - 3 || mixed > ON_FRAMES) $fatal(1, "FAIL");
    $display("PASS");
    $finish;
  end
endmodule
