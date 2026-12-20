// Link variant: scales the picture of the Game Boy that is not on screen down to 80x72 for the
// small picture in the corner (lcd.v, parameter PIP). Every second line is used; on it two
// neighbouring pixels are averaged per colour channel.
// The pixel counting follows lcd.v: a pixel per ce with lcd_clkena, the frame starts when the
// LCD leaves vblank or is switched on.
module link_pip (
  input  wire        clk,         // clk_sys
  input  wire        ce,

  input  wire        lcd_on,
  input  wire        lcd_clkena,
  input  wire [1:0]  lcd_mode,
  input  wire [14:0] lcd_data,

  output reg         wr,
  output reg  [12:0] waddr,
  output reg  [14:0] wdata
);

  reg        lcd_off, old_lcd_off;
  reg [7:0]  x, y;
  reg [12:0] next_addr;
  reg [14:0] left;

  function [4:0] avg(input [4:0] a, input [4:0] b);
    reg [5:0] sum;
    begin
      sum = a + b;
      avg = sum[5:1];
    end
  endfunction

  always @(posedge clk) begin
    wr          <= 0;
    lcd_off     <= !lcd_on || (lcd_mode == 2'd1);
    old_lcd_off <= lcd_off;

    if (ce & lcd_clkena) begin
      if (x == 8'd159) begin
        x <= 0;
        y <= y + 1'd1;
      end else begin
        x <= x + 1'd1;
      end

      if (!x[0]) begin
        left <= lcd_data;
      end else if (!y[0] && y < 8'd144 && next_addr < 13'd5760) begin
        wr        <= 1;
        waddr     <= next_addr;
        wdata     <= {avg(left[14:10], lcd_data[14:10]), avg(left[9:5], lcd_data[9:5]), avg(left[4:0], lcd_data[4:0])};
        next_addr <= next_addr + 1'd1;
      end
    end

    if (old_lcd_off ^ lcd_off) begin
      x         <= 0;
      y         <= 0;
      next_addr <= 0;
    end
  end

endmodule
