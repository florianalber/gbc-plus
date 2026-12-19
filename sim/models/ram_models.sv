// Simulation models of the block RAM wrappers (src/gb/dpram.vhd, spram.vhd, rtc_ram, the APF
// data table) and of the savestate register (bus_savestates.vhd, eReg_SavestateV).
// Behaviour follows the altsyncram settings of the originals: registered inputs, unregistered
// outputs, a read during a write returns the new data. An unconnected vector input reads as 0.

module dpram #(
  parameter addr_width = 8,
  parameter data_width = 8
) (
  input                       clock_a,
  input tri1                  clken_a,
  input      [addr_width-1:0] address_a,
  input      [data_width-1:0] data_a,
  input tri0                  wren_a,
  output reg [data_width-1:0] q_a,

  input                       clock_b,
  input tri1                  clken_b,
  input      [addr_width-1:0] address_b,
  input      [data_width-1:0] data_b,
  input tri0                  wren_b,
  output reg [data_width-1:0] q_b
);
  reg [data_width-1:0] mem [0:(1<<addr_width)-1] /*verilator public_flat_rd*/;
  integer i;
  initial for (i = 0; i < (1<<addr_width); i = i + 1) mem[i] = '0;

  always @(posedge clock_a) if (clken_a) begin
    if (wren_a) begin mem[address_a] <= data_a; q_a <= data_a; end
    else q_a <= mem[address_a];
  end
  always @(posedge clock_b) if (clken_b) begin
    if (wren_b) begin mem[address_b] <= data_b; q_b <= data_b; end
    else q_b <= mem[address_b];
  end
endmodule

// two ports of different width on one memory; the narrow side addresses the low part first
module dpram_dif #(
  parameter addr_width_a = 8,
  parameter data_width_a = 8,
  parameter addr_width_b = 8,
  parameter data_width_b = 8,
  parameter mem_init_file = " "
) (
  input                         clock,
  input      [addr_width_a-1:0] address_a,
  input      [data_width_a-1:0] data_a,
  input tri1                    enable_a,
  input tri0                    wren_a,
  output     [data_width_a-1:0] q_a,
  input tri1                    cs_a,
  input      [addr_width_b-1:0] address_b,
  input      [data_width_b-1:0] data_b,
  input tri1                    enable_b,
  input tri0                    wren_b,
  output     [data_width_b-1:0] q_b,
  input tri1                    cs_b
);
  // the memory is kept in units of the narrower port
  localparam UW = (data_width_a < data_width_b) ? data_width_a : data_width_b;
  localparam UA = (data_width_a < data_width_b) ? addr_width_a : addr_width_b;
  localparam NA = data_width_a / UW;
  localparam NB = data_width_b / UW;
  localparam SA = addr_width_a < UA ? UA - addr_width_a : 0;
  localparam SB = addr_width_b < UA ? UA - addr_width_b : 0;

  reg [UW-1:0] mem [0:(1<<UA)-1];
  reg [data_width_a-1:0] q0;
  reg [data_width_b-1:0] q1;

  integer i, fd;
  string dir, name;
  initial begin
    for (i = 0; i < (1<<UA); i = i + 1) mem[i] = '0;
    // "name.mif" is read as <mifdir>/name.hex (see sim/mif2hex.py); a missing file leaves zeros
    name = mem_init_file;
    if (name.len() > 4 && $value$plusargs("mifdir=%s", dir)) begin
      for (i = name.len() - 1; i >= 0; i = i - 1)
        if (name[i] == "/") begin name = name.substr(i + 1, name.len() - 1); break; end
      name = {dir, "/", name.substr(0, name.len() - 5), ".hex"};
      fd = $fopen(name, "r");
      if (fd != 0) begin $fclose(fd); $readmemh(name, mem); end
    end
  end

  wire [UA-1:0] base_a = UA'(address_a) << SA;
  wire [UA-1:0] base_b = UA'(address_b) << SB;

  always @(posedge clock) begin
    if (enable_a) begin
      for (int k = 0; k < NA; k++) begin
        if (wren_a & cs_a) begin
          mem[base_a + UA'(k)] <= data_a[k*UW +: UW];
          q0[k*UW +: UW] <= data_a[k*UW +: UW];
        end else q0[k*UW +: UW] <= mem[base_a + UA'(k)];
      end
    end
    if (enable_b) begin
      for (int k = 0; k < NB; k++) begin
        if (wren_b & cs_b) begin
          mem[base_b + UA'(k)] <= data_b[k*UW +: UW];
          q1[k*UW +: UW] <= data_b[k*UW +: UW];
        end else q1[k*UW +: UW] <= mem[base_b + UA'(k)];
      end
    end
  end

  assign q_a = cs_a ? q0 : '1;
  assign q_b = cs_b ? q1 : '1;
endmodule

module spram #(
  parameter addr_width = 8,
  parameter data_width = 8
) (
  input                       clock,
  input tri1                  clken,
  input      [addr_width-1:0] address,
  input      [data_width-1:0] data,
  input tri0                  wren,
  output reg [data_width-1:0] q
);
  reg [data_width-1:0] mem [0:(1<<addr_width)-1];
  integer i;
  initial for (i = 0; i < (1<<addr_width); i = i + 1) mem[i] = '0;
  always @(posedge clock) if (clken) begin
    if (wren) begin mem[address] <= data; q <= data; end
    else q <= mem[address];
  end
endmodule

// 16 words, registered read address and registered output
module rtc_ram (
  input             clock,
  input      [15:0] data,
  input      [3:0]  rdaddress,
  input      [3:0]  wraddress,
  input             wren,
  output reg [15:0] q
);
  reg [15:0] mem [0:15];
  reg [15:0] q0;
  integer i;
  initial for (i = 0; i < 16; i = i + 1) mem[i] = '0;
  always @(posedge clock) begin
    if (wren) mem[wraddress] <= data;
    q0 <= mem[rdaddress];
    q  <= q0;
  end
endmodule

// APF data table: 256 words, both outputs registered
module mf_datatable (
  input      [7:0]  address_a,
  input      [7:0]  address_b,
  input             clock_a,
  input             clock_b,
  input      [31:0] data_a,
  input      [31:0] data_b,
  input             wren_a,
  input             wren_b,
  output reg [31:0] q_a,
  output reg [31:0] q_b
);
  reg [31:0] mem [0:255];
  reg [31:0] qa0, qb0;
  integer i;
  initial for (i = 0; i < 256; i = i + 1) mem[i] = '0;
  always @(posedge clock_a) begin
    if (wren_a) begin mem[address_a] <= data_a; qa0 <= data_a; end
    else qa0 <= mem[address_a];
    q_a <= qa0;
  end
  always @(posedge clock_b) begin
    if (wren_b) begin mem[address_b] <= data_b; qb0 <= data_b; end
    else qb0 <= mem[address_b];
    q_b <= qb0;
  end
endmodule

module eReg_SavestateV #(
  parameter        index = 0,
  parameter        Adr   = 0,
  parameter        upper = 63,
  parameter        lower = 0,
  parameter [63:0] def   = 64'd0
) (
  input                    clk,
  input      [63:0]        BUS_Din,
  input      [9:0]         BUS_Adr,
  input                    BUS_wren,
  input                    BUS_rst,
  output     [63:0]        BUS_Dout,
  input      [upper:lower] Din,
  output     [upper:lower] Dout
);
  reg [upper:lower] Dout_buffer = def[upper:lower];
  wire sel = (BUS_Adr == 10'(Adr + index));

  always @(posedge clk) begin
    if (BUS_rst) Dout_buffer <= def[upper:lower];
    else if (sel && BUS_wren) Dout_buffer <= BUS_Din[upper:lower];
  end

  assign Dout = Dout_buffer;

  reg [63:0] bus_out;
  always @* begin
    bus_out = 64'd0;
    if (sel) bus_out[upper:lower] = Din;
  end
  assign BUS_Dout = bus_out;
endmodule
