// link_pip: one 160x144 frame in, 80x72 pixels out, each the average of two neighbours on
// an even line. A second frame has to start at address 0 again.
`timescale 1ns/1ps
module tb;
  reg clk = 0; always #14.9 clk = ~clk;
  reg ce = 0; reg [2:0] div = 0;
  always @(negedge clk) begin div <= div + 1'd1; ce <= (div == 0); end

  reg lcd_on = 0, lcd_clkena = 0; reg [1:0] lcd_mode = 2'd1; reg [14:0] lcd_data = 0;
  wire wr; wire [12:0] waddr; wire [14:0] wdata;
  link_pip dut (.clk(clk), .ce(ce), .lcd_on(lcd_on), .lcd_clkena(lcd_clkena), .lcd_mode(lcd_mode),
                .lcd_data(lcd_data), .wr(wr), .waddr(waddr), .wdata(wdata));

  function [14:0] pix(input integer x, input integer y, input integer f);
    pix = {5'd0 + y[4:0] + f[4:0], x[5:1] , x[4:0]};
  endfunction
  function [4:0] avg(input [4:0] a, input [4:0] b); reg [5:0] s; begin s = a + b; avg = s[5:1]; end endfunction

  integer fails = 0, writes, f, x, y, frame;
  reg [14:0] l, r, want;
  always @(posedge clk) if (wr) begin
    x = (waddr % 80) * 2; y = (waddr / 80) * 2;
    l = pix(x, y, frame); r = pix(x + 1, y, frame);
    want = {avg(l[14:10], r[14:10]), avg(l[9:5], r[9:5]), avg(l[4:0], r[4:0])};
    if (waddr !== writes || wdata !== want) begin
      fails = fails + 1;
      if (fails < 5) $display("bad   write %0d: addr %0d data %h, want %h", writes, waddr, wdata, want);
    end
    writes = writes + 1;
  end

  task send_frame(input integer fr);
    integer xx, yy;
    begin
      frame = fr; writes = 0;
      lcd_on = 1; lcd_mode = 2'd2;            // out of vblank
      repeat (8) @(posedge clk);
      for (yy = 0; yy < 144; yy = yy + 1) begin
        lcd_mode = 2'd3;
        for (xx = 0; xx < 160; xx = xx + 1) begin
          @(posedge ce); @(posedge clk); #1; lcd_data = pix(xx, yy, fr); lcd_clkena = 1;
          @(posedge ce); @(posedge clk); #1; lcd_clkena = 0;
        end
        lcd_mode = 2'd0; repeat (20) @(posedge clk);   // hblank
      end
      lcd_mode = 2'd1; repeat (40) @(posedge clk);     // vblank
      if (writes == 5760) $display("ok    frame %0d: 5760 pixels", fr);
      else begin fails = fails + 1; $display("bad   frame %0d: %0d pixels", fr, writes); end
    end
  endtask

  initial begin
    repeat (10) @(posedge clk);
    send_frame(0);
    send_frame(7);
    if (fails == 0) $display("PASS  link pip"); else $display("FAIL  link pip, %0d errors", fails);
    $finish;
  end
endmodule
