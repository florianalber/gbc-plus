// Models of what sits around the FPGA on the Pocket's board: the SDRAM, the two PSRAM chips,
// the PLL and small vendor cells. They are functional models: they check the order of the
// signals and a few waiting times, not nanoseconds.

// AS4C32M16 style SDRAM, 4 banks x 8192 rows x 512 columns x 16 bit, /CS tied low
module sdram_chip (
  input         clk,
  input  [12:0] a,
  input  [1:0]  ba,
  inout  [15:0] dq,
  input  [1:0]  dqm,
  input         ras_n,
  input         cas_n,
  input         we_n
);
  reg [15:0] mem [0:(1<<24)-1] /*verilator public_flat_rw*/;
  reg [12:0] row [0:3];
  reg [3:0]  row_open = 0;
  reg [2:0]  cl = 3'd2;
  reg        inited = 0;

  // read pipeline: the data is on the pins from CL-1 clocks after the command until CL+1
  reg [3:0]  rd_v = 0;
  reg [23:0] rd_a [0:3];
  reg        drive = 0;
  reg [15:0] dout;

  assign dq = drive ? dout : 16'hzzzz;

  wire [2:0]  cmd = {ras_n, cas_n, we_n};
  wire [23:0] wa  = {ba, row[ba], a[8:0]};

  always @(posedge clk) begin
    rd_v    <= {rd_v[2:0], 1'b0};
    rd_a[1] <= rd_a[0];
    rd_a[2] <= rd_a[1];
    rd_a[3] <= rd_a[2];
    drive   <= 0;

    if (cl == 3'd2) begin
      if (rd_v[0]) begin drive <= 1; dout <= mem[rd_a[0]]; end
      if (rd_v[1]) begin drive <= 1; dout <= mem[rd_a[1]]; end
    end else begin
      if (rd_v[1]) begin drive <= 1; dout <= mem[rd_a[1]]; end
      if (rd_v[2]) begin drive <= 1; dout <= mem[rd_a[2]]; end
    end

    case (cmd)
      3'b000: begin cl <= a[6:4]; inited <= 1; end                // load mode register
      3'b001: ;                                                   // auto refresh
      3'b010: begin                                               // precharge
        if (a[10]) row_open <= 0; else row_open[ba] <= 0;
      end
      3'b011: begin                                               // active
        row[ba] <= a; row_open[ba] <= 1;
      end
      3'b100: begin                                               // write (with auto precharge)
        if (!row_open[ba]) $display("[%0t] SDRAM: write to a closed row, bank %0d", $time, ba);
        if (!dqm[0]) mem[wa][7:0]  <= dq[7:0];
        if (!dqm[1]) mem[wa][15:8] <= dq[15:8];
        if (a[10]) row_open[ba] <= 0;
      end
      3'b101: begin                                               // read (with auto precharge)
        if (!row_open[ba]) $display("[%0t] SDRAM: read from a closed row, bank %0d", $time, ba);
        if (!inited)       $display("[%0t] SDRAM: read before the mode register was set", $time);
        rd_v[0] <= 1; rd_a[0] <= wa;
        if (a[10]) row_open[ba] <= 0;
      end
      default: ;
    endcase
  end
endmodule

// Asynchronous PSRAM with multiplexed address and data (two dies, /CE0 and /CE1), sampled with
// a fast clock (clk, 67 MHz). Data of a read counts as valid 70 ns after the address latch
// opened, as in the data sheet; before that the pins carry a wrong value on purpose.
module psram_chip (
  input         clk,
  input  [21:16] a,
  inout  [15:0] dq,
  input         adv_n,
  input         ce0_n,
  input         ce1_n,
  input         oe_n,
  input         we_n,
  input         ub_n,
  input         lb_n
);
  // 5 x 14.9 ns = 74.5 ns; a build with +define+PSRAM_ACCESS_CLOCKS=n makes the chip slower
`ifndef PSRAM_ACCESS_CLOCKS
`define PSRAM_ACCESS_CLOCKS 5
`endif
  parameter ACCESS_CLOCKS = `PSRAM_ACCESS_CLOCKS;

  reg [15:0] mem [0:(1<<23)-1] /*verilator public_flat_rw*/;
  reg [21:0] la;
  reg        die;
  reg [7:0]  since = 8'hff;
  reg        adv_q = 1, we_q = 1, ub_q = 1, lb_q = 1;
  reg [15:0] dq_q;

  wire sel   = ~ce0_n | ~ce1_n;
  wire valid = (since >= ACCESS_CLOCKS);

  assign dq = (sel & ~oe_n & we_n) ? (valid ? mem[{die, la}] : 16'hBAD0) : 16'hzzzz;

  always @(posedge clk) begin
    adv_q <= adv_n;
    we_q  <= we_n;
    ub_q  <= ub_n;
    lb_q  <= lb_n;
    dq_q  <= dq;

    if (!adv_n && sel) begin
      // the latch is transparent while /ADV is low
      la    <= {a, dq};
      die   <= ~ce1_n;
      since <= adv_q ? 8'd1 : (since == 8'hff ? 8'hff : since + 8'd1);
    end else if (since != 8'hff) since <= since + 8'd1;

    // a write ends with the rising edge of /WE; the data is what was on the pins before it
    if (!we_q && we_n) begin
      if (!lb_q) mem[{die, la}][7:0]  <= dq_q[7:0];
      if (!ub_q) mem[{die, la}][15:8] <= dq_q[15:8];
    end
  end
endmodule

// The PLL of the core: its clocks come from the test bench (67.1 / 33.55 / 6.71 MHz).
module mf_pllbase (
  input  refclk,
  input  rst,
  output outclk_0,
  output outclk_1,
  output outclk_2,
  output outclk_3,
  output reg locked
);
  assign outclk_0 = sim_top.clk_ram;
  assign outclk_1 = sim_top.clk_sys;
  assign outclk_2 = sim_top.clk_vid;
  assign outclk_3 = sim_top.clk_vid;

  reg [7:0] cnt = 0;
  initial locked = 0;
  always @(posedge refclk) begin
    if (cnt != 8'hff) cnt <= cnt + 8'd1;
    else locked <= 1;
  end
endmodule

module altddio_out #(
  parameter extend_oe_disable = "OFF",
  parameter intended_device_family = "Cyclone V",
  parameter invert_output = "OFF",
  parameter lpm_hint = "UNUSED",
  parameter lpm_type = "altddio_out",
  parameter oe_reg = "UNREGISTERED",
  parameter power_up_high = "OFF",
  parameter width = 1
) (
  input  [width-1:0] datain_h,
  input  [width-1:0] datain_l,
  input              outclock,
  output [width-1:0] dataout,
  input              aclr,
  input              aset,
  input              oe,
  input              outclocken,
  input              sclr,
  input              sset
);
  assign dataout = outclock ? datain_h : datain_l;
endmodule

// The sound goes to a WAV file straight from the core's 16 bit samples (see sim_top), the
// I2S serialiser and its PLL are left out.
module audio_mixer #(
  parameter DW     = 16,
  parameter STEREO = 1
) (
  input           clk_74b,
  input           clk_audio,
  input           reset,
  input  [3:0]    vol_att,
  input  [1:0]    mix,
  input           is_signed,
  input  [DW-1:0] core_l,
  input  [DW-1:0] core_r,
  output          audio_mclk,
  output          audio_lrck,
  output          audio_dac
);
  assign audio_mclk = 0;
  assign audio_lrck = 0;
  assign audio_dac  = 0;
endmodule
