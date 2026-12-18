// Unit test for cart_bus: dumps three model cartridges (ROM only, MBC1 2 MiB,
// MBC5 8 MiB) and compares every word with the model's ROM; then checks the
// register replay. The MBC1 and MBC5 models carry RAM (32 KiB, 128 KiB), which
// is copied as well.
`timescale 1ns/1ps
module cart_model #(parameter TYPE = 0, parameter SIZE = 0, parameter RAMCODE = 0) (
  input [15:0] a, input rd_n, wr_n, cs_n, input [7:0] din, output [7:0] dout);
  localparam BANKS = 2 << SIZE;
  reg [8:0] bank = 1; reg [1:0] hi = 0; reg mode = 0; reg [7:0] en = 0, rb = 0, md = 0;
  wire mbc1 = TYPE >= 1 && TYPE <= 3, mbc5 = TYPE >= 8'h19 && TYPE <= 8'h1E;
  function [7:0] rom(input [22:0] adr);
    rom = (adr == 23'h147) ? TYPE : (adr == 23'h148) ? SIZE : (adr == 23'h149) ? RAMCODE : (adr[7:0] ^ adr[15:8] ^ {adr[22:16], 1'b1} ^ (adr[13:6] * 8'd7));
  endfunction
  wire [8:0] lo5 = (bank[4:0] == 0) ? 9'd1 : {4'd0, bank[4:0]};
  wire [8:0] b_hi = mbc1 ? ({2'd0, hi, 5'd0} | lo5) : (TYPE == 0) ? 9'd1 : (!mbc5 && bank == 0) ? 9'd1 : bank;
  wire [8:0] b_lo = (mbc1 && mode) ? {2'd0, hi, 5'd0} : 9'd0;
  wire [8:0] b = (a[14] ? b_hi : b_lo) & (BANKS - 1);
  function [7:0] ram(input [16:0] adr);
    ram = adr[7:0] + adr[16:8] * 8'd5 + 8'h3C;
  endfunction
  wire [3:0] rbank = mbc1 ? (mode ? {2'd0, hi} : 4'd0) : rb[3:0];
  wire ram_sel = !rd_n && !cs_n && a[15:13] == 3'b101 && RAMCODE != 0 && en[3:0] == 4'hA;
  assign #150 dout = (!rd_n && !a[15]) ? rom({b, a[13:0]}) : ram_sel ? ram({rbank, a[12:0]}) : 8'hzz;
  always @(posedge wr_n) if (!a[15]) begin
    case (a[14:13])
      0: en = din;
      1: if (mbc5 && a[12]) bank[8] = din[0]; else if (mbc1) bank[4:0] = din[4:0]; else bank[7:0] = din;
      2: begin hi = din[1:0]; rb = din; end
      3: begin mode = din[0]; md = din; end
    endcase
  end
endmodule

module tb;
  reg clk = 0; always #14.9 clk = ~clk;
  integer errors = 0, words, k;
  genvar g;
  wire [2:0] done, active;
  reg [2:0] start = 0;
  reg replay = 0;
  localparam [23:0] TYPES = {8'h1B, 8'h03, 8'h00};
  localparam [23:0] SIZES = {8'd8, 8'd6, 8'd0};
  localparam [23:0] RAMS  = {8'd4, 8'd3, 8'd0};
  // the two big cartridges run a short bus cycle to keep the simulation short; the 32 KiB one has the real timing
  integer nwords [0:2];
  generate for (g = 0; g < 3; g = g + 1) begin : c
    wire [15:0] a; wire rd_n, wr_n, cs_n, oe, wr, busy; wire rwr; wire [15:0] rwa, rwd; wire [17:0] rbytes; wire [87:0] title; wire [15:0] cks; wire [7:0] dout, din; wire [24:0] wa; wire [15:0] wd;
    wire [8:0] bank; wire [9:0] banks; wire [7:0] frac;
    cart_bus #(.CYCLE(g ? 10 : 31), .PHI_LO(g ? 0 : 2), .PHI_HI(g ? 4 : 18), .RD_LO(g ? 0 : 6), .RD_HI(g ? 8 : 22), .SAMPLE(g ? 8 : 23), .WR_LO(g ? 1 : 6), .WR_HI(g ? 4 : 14)) dut (.clk(clk), .dump_start(start[g]), .dump_active(active[g]), .dump_done(done[g]), .dump_bank(bank),
      .dump_banks(banks), .dump_frac(frac), .copy_ram(1'b1), .ram_wr(rwr), .ram_waddr(rwa), .ram_wdata(rwd), .ram_bytes(rbytes), .title(title), .checksum(cks), .replay_start(replay), .replay_en(8'h0A), .replay_bank(8'h03), .replay_mode(8'h01), .busy(busy),
      .bus_a(a), .bus_rd_n(rd_n), .bus_wr_n(wr_n), .bus_cs_n(cs_n), .bus_dout(dout), .bus_dout_en(oe), .bus_din(din),
      .ioctl_wr(wr), .ioctl_addr(wa), .ioctl_dout(wd));
    wire [7:0] dq = oe ? dout : 8'hzz;
    cart_model #(.TYPE(TYPES[g*8 +: 8]), .SIZE(SIZES[g*8 +: 8]), .RAMCODE(RAMS[g*8 +: 8])) cart (a, rd_n, wr_n, cs_n, dq, din);
    integer n = 0, last = -48; reg [24:0] expect_a = 0;
    always @(posedge clk) if (wr) begin
      if (wa !== expect_a) begin errors = errors + 1; if (errors < 10) $display("cart %0d: address %h, expected %h", g, wa, expect_a); end
      if (wd !== {cart.rom(wa[22:0] + 1), cart.rom(wa[22:0])}) begin errors = errors + 1; if (errors < 10) $display("cart %0d: word at %h is %h", g, wa, wd); end
      expect_a = expect_a + 2; n = n + 1;
    end
    integer rn = 0; reg [15:0] expect_ra = 0; reg [87:0] xt; integer t;
    always @(posedge clk) if (rwr) begin
      if (rwa !== expect_ra) begin errors = errors + 1; if (errors < 10) $display("cart %0d: RAM word address %h, expected %h", g, rwa, expect_ra); end
      if (rwd !== {cart.ram({rwa, 1'b1}), cart.ram({rwa, 1'b0})}) begin errors = errors + 1; if (errors < 10) $display("cart %0d: RAM word at %h is %h", g, rwa, rwd); end
      expect_ra = expect_ra + 1; rn = rn + 1;
    end
    initial for (t = 0; t < 11; t = t + 1) xt[8*(10-t) +: 8] = cart.rom(23'h134 + t);
    // a write must leave the data on the bus around the rising edge of /WR
    always @(posedge wr_n) if (!oe) begin errors = errors + 1; $display("cart %0d: data released before /WR", g); end
    always @(negedge rd_n) if (oe) begin errors = errors + 1; $display("cart %0d: bus fight", g); end
  end endgenerate

  task check(input reg ok, input [511:0] what);
    begin if (!ok) begin errors = errors + 1; $display("FAIL: %0s", what); end else $display("ok:   %0s", what); end
  endtask

  initial begin
    repeat (10) @(posedge clk);
    start = 3'b111; @(posedge clk); #1 start = 0;
    wait (done == 3'b111);
    repeat (100) @(posedge clk);
    check(c[0].n == 16384,   "ROM only: 32 KiB dumped");
    check(c[1].n == 1048576, "MBC1: 2 MiB dumped, banks 0x20/0x40/0x60 through mode 1");
    check(c[2].n == 4194304, "MBC5: 8 MiB dumped, 9 bit bank number");
    check(errors == 0, "every word matches the cartridge");
    check(c[0].frac == 8'hFF && c[1].frac == 8'hFF && c[2].frac == 8'hFF, "progress ends at full");
    check(c[0].rn == 0 && c[0].rbytes == 0, "ROM only: no RAM copied");
    check(c[1].rn == 16384 && c[1].rbytes == 32768,  "MBC1: 32 KiB of RAM copied, banks through mode 1");
    check(c[2].rn == 65536 && c[2].rbytes == 131072, "MBC5: 128 KiB of RAM copied");
    check(errors == 0, "every RAM word matches the cartridge");
    check(c[1].title === c[1].xt && c[2].cks === {c[2].cart.rom(23'h14E), c[2].cart.rom(23'h14F)}, "title and header checksum taken from the header");
    check(c[1].cart.en == 0 && c[2].cart.en == 0, "RAM disabled again after the copy");
    check(c[1].cart.mode == 0 && c[1].cart.hi == 0 && c[2].cart.bank == 1, "mapper left like after a reset");
    replay = 1; @(posedge clk); #1 replay = 0;
    repeat (5) @(posedge clk);
    check(c[2].busy == 1, "replay takes the bus");
    wait (c[2].busy == 0);
    check(c[2].cart.en == 8'h0A && c[2].cart.rb == 8'h03 && c[2].cart.md == 8'h01, "replay writes RAM enable, RAM bank and mode");
    if (errors == 0) $display("PASS"); else $display("FAILED (%0d)", errors);
    $finish;
  end
endmodule
