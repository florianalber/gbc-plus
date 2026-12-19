// Stand-in for the VHDL dpram_dif (color LUT) so iverilog can elaborate
// lcd.v. The blending test runs with original colors and never uses it.
module dpram_dif #(parameter A = 10, parameter W = 8, parameter B = 10, parameter W2 = 8, parameter F = "") (
  input clock, input [A-1:0] address_a, output reg [W-1:0] q_a);
  always @(posedge clock) q_a <= 0;
endmodule
