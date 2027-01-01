// mbc7_tilt.sv: readings of the EverDrive's sensor (level 3C0h, about 228 per g) become the
// accelerometer values of an MBC7 cartridge (level 81D0h, about 112 per g at 100 %).
`timescale 1ns/1ps
module tb;
  reg clk = 0; always #5 clk = ~clk;
  reg valid = 0; reg [11:0] x = 12'h3C0, y = 12'h3C0; reg [8:0] pct = 9'd100;
  wire [15:0] ax, ay;
  mbc7_tilt dut (.clk(clk), .valid(valid), .tilt_x(x), .tilt_y(y), .inv_x(1'b0), .inv_y(1'b0), .swap(1'b0),
                 .percent(pct), .accel_x(ax), .accel_y(ay));
  integer errors = 0;
  task expect_xy(input [8*36-1:0] what, input [11:0] vx, input [11:0] vy, input [8:0] p, input integer dx, input integer dy);
    integer gx, gy;
    begin
      x = vx; y = vy; pct = p; repeat (4) @(posedge clk);
      gx = ax - 16'h81D0; gy = ay - 16'h81D0;
      if (gx != dx || gy != dy) begin errors = errors + 1; $display("FAIL: %0s: X %0d Y %0d, expected %0d %0d", what, gx, gy, dx, dy); end
      else $display("ok:   %0s: X %0d Y %0d from level", what, gx, gy);
    end
  endtask
  initial begin
    repeat (4) @(posedge clk);
    expect_xy("no sample yet", 12'd1188, 12'd732, 9'd100, 0, 0);
    valid = 1;
    expect_xy("level", 12'd960, 12'd960, 9'd100, 0, 0);
    expect_xy("one g each way at 100 %", 12'd1188, 12'd732, 9'd100, 114, -114);
    expect_xy("one g at 25 %", 12'd1188, 12'd732, 9'd25, 29, -29);
    expect_xy("one g at 200 %", 12'd1188, 12'd732, 9'd200, 228, -228);
    expect_xy("ends of the range at 200 %", 12'd0, 12'd4095, 9'd200, -961, 3138);
    valid = 0;
    expect_xy("sensor gone", 12'd1188, 12'd732, 9'd100, 0, 0);
    if (errors == 0) $display("PASS"); else $display("FAIL: %0d", errors);
    $finish;
  end
endmodule
