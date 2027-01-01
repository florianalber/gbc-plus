// Stand-in for the VHDL dpram (altsyncram: addresses, data and write enables go through a
// register, the outputs do not), so that iverilog can elaborate ram_part.sv. Starts with zeros,
// as the block RAM does.
module dpram #(parameter addr_width = 8, parameter data_width = 8) (
  input                       clock_a,
  input      [addr_width-1:0] address_a,
  input      [data_width-1:0] data_a,
  input                       wren_a,
  output     [data_width-1:0] q_a,
  input                       clock_b,
  input      [addr_width-1:0] address_b,
  input      [data_width-1:0] data_b,
  input                       wren_b,
  output     [data_width-1:0] q_b
);
  reg [data_width-1:0] mem [0:(1 << addr_width)-1];
  reg [addr_width-1:0] ra = 0, rb = 0;
  integer i;
  initial for (i = 0; i < (1 << addr_width); i = i + 1) mem[i] = 0;
  always @(posedge clock_a) begin
    if (wren_a) mem[address_a] <= data_a;
    ra <= address_a;
  end
  always @(posedge clock_b) begin
    if (wren_b) mem[address_b] <= data_b;
    rb <= address_b;
  end
  assign q_a = mem[ra];
  assign q_b = mem[rb];
endmodule
