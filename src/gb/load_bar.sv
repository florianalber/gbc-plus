// Progress bar for the ROM copy from a physical cartridge.
//
// SPDX-License-Identifier: GPL-3.0-or-later
//
// Works on the outgoing video only: it measures the picture (clocks per line
// with "de" high, lines per frame) and marks a bar four lines high near the
// bottom, as long as frac/256 of the width.

`default_nettype none

module load_bar (
    input  wire       clk,     // video clock
    input  wire       de,
    input  wire       vs,      // high once per frame, outside of de
    input  wire [7:0] frac,    // progress, 0..255
    output reg        bar = 0  // this pixel belongs to the bar
);

  reg        de_1 = 0;
  reg [11:0] x = 0, width = 0;
  reg [8:0]  y = 0, height = 0;
  reg [19:0] prod = 0;
  wire [11:0] limit = prod[19:8];

  always @(posedge clk) begin
    de_1 <= de;
    prod <= width * frac;

    if (de) x <= x + 12'd1;
    if (de_1 && !de) begin
      width <= x;
      x     <= 0;
      y     <= y + 9'd1;
    end
    if (vs) begin
      if (y != 0) height <= y;
      y <= 0;
    end

    bar <= de && height > 9'd16 && y + 9'd8 >= height && y + 9'd4 < height && x < limit;
  end

endmodule

`default_nettype wire
