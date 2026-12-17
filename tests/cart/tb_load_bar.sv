// Unit test for load_bar: a 160x144 picture with 10 clocks per pixel.
`timescale 1ns/1ps
module tb;
  reg clk = 0; always #7 clk = ~clk;
  reg de = 0, vs = 0; reg [7:0] frac = 0; wire bar;
  integer errors = 0, x, y, f, n, first, last, minx, maxx;
  load_bar dut (.clk(clk), .de(de), .vs(vs), .frac(frac), .bar(bar));
  task check(input reg ok, input [511:0] what);
    begin if (!ok) begin errors = errors + 1; $display("FAIL: %0s", what); end else $display("ok:   %0s", what); end
  endtask
  integer cx = 0, cy = 0;   // position of the pixel "bar" belongs to (one clock late)
  always @(posedge clk) if (bar) begin
    n = n + 1;
    if (cy < first) first = cy; if (cy > last) last = cy;
    if (cx > maxx) maxx = cx;
  end
  task frame; begin
    n = 0; first = 999; last = -1; maxx = -1;
    vs = 1; @(posedge clk); #1 vs = 0; repeat (50) @(posedge clk);
    for (y = 0; y < 144; y = y + 1) begin
      #1 de = 1;
      for (x = 0; x < 1600; x = x + 1) begin @(posedge clk); #1 cx = x; cy = y; end
      de = 0; repeat (200) @(posedge clk);
    end
  end endtask
  initial begin
    frac = 128; frame; frame;   // the first frame is for measuring
    check(first == 136 && last == 139, "bar on lines 136 to 139 of 144");
    check(maxx >= 798 && maxx <= 801 && n > 4 * 795, "half the width at frac 128");
    frac = 0; frame;
    check(n == 0, "no bar at 0");
    frac = 255; frame;
    check(maxx >= 1590, "full width at 255");
    if (errors == 0) $display("PASS"); else $display("FAILED (%0d)", errors);
    $finish;
  end
endmodule
