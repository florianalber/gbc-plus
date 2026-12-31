// Unit test for cart_bus.ram_blank: a cartridge whose RAM has the same value in every byte
// (erased, or nothing there) must not be backed up; one different byte, even the last one,
// makes it a save. MBC2 has four data lines, the upper half of its bytes floats.
`timescale 1ns/1ps
module tb;
  reg clk = 0; always #14.9 clk = ~clk;
  integer errors = 0;
  reg start = 0; wire active, done, blank; wire [17:0] bytes;
  wire [15:0] a; wire rd_n, wr_n, cs_n, oe; wire [7:0] dout;
  reg [7:0] ctype, code, fill, odd; reg [16:0] odd_at; reg noise;
  reg [3:0] rb = 0;
  always @(posedge wr_n) if (a[15:13] == 3'b010) rb = dout[3:0];
  wire [16:0] ra = {rb, a[12:0]};
  wire [7:0] ram = (ra == odd_at ? odd : fill) ^ (noise ? {ra[3:0] * 4'd7, 4'd0} : 8'd0);
  wire [7:0] din = rd_n ? 8'hzz : a == 16'h0147 ? ctype : a == 16'h0148 ? 8'd0 : a == 16'h0149 ? code :
                   !cs_n ? ram : 8'h55;
  cart_bus #(.CYCLE(10), .PHI_LO(0), .PHI_HI(4), .RD_LO(0), .RD_HI(8), .SAMPLE(8), .WR_LO(1), .WR_HI(4)) dut (
    .clk(clk), .dump_start(start), .dump_active(active), .dump_done(done), .copy_ram(1'b1),
    .ram_bytes(bytes), .ram_blank(blank), .replay_start(1'b0), .replay_en(8'd0), .replay_bank(8'd0), .replay_mode(8'd0),
    .bus_a(a), .bus_rd_n(rd_n), .bus_wr_n(wr_n), .bus_cs_n(cs_n), .bus_dout(dout), .bus_dout_en(oe), .bus_din(din));

  task go(input [7:0] t, c, f, o, input [16:0] at, input n, input [17:0] size, input want, input [511:0] what);
    begin
      ctype = t; code = c; fill = f; odd = o; odd_at = at; noise = n;
      @(negedge clk) start = 1; @(negedge clk) start = 0;
      wait (active); wait (!active); @(posedge clk);
      if (blank !== want || bytes !== size) begin errors = errors + 1; $display("FAIL: %0s", what); end
      else $display("ok:   %0s", what);
    end
  endtask
  initial begin
    repeat (5) @(posedge clk);
    go(8'h1B, 2, 8'hFF, 8'hFF, 0,         0, 8192,  1, "8 KiB of FF is blank");
    go(8'h1B, 2, 8'hFF, 8'hFE, 17'h01FFF, 0, 8192,  0, "the last byte differs: a save");
    go(8'h1B, 2, 8'h00, 8'h00, 0,         0, 8192,  1, "8 KiB of 00 is blank, also after a save was seen");
    go(8'h1B, 2, 8'h00, 8'h01, 17'h00000, 0, 8192,  0, "the first byte differs: a save");
    go(8'h1B, 3, 8'h00, 8'h80, 17'h07FFF, 0, 32768, 0, "only the last bank has something: a save");
    go(8'h1B, 3, 8'hFF, 8'hFF, 0,         0, 32768, 1, "32 KiB of FF is blank");
    go(8'h06, 0, 8'h0F, 8'h0F, 0,         1, 512,   1, "MBC2, upper half floating: blank");
    go(8'h06, 0, 8'h0F, 8'h07, 17'h001FF, 1, 512,   0, "MBC2, one low half differs: a save");
    go(8'h00, 0, 8'hFF, 8'hFF, 0,         0, 0,     0, "no RAM: not blank, no size");
    if (errors == 0) $display("PASS"); else $display("FAILED (%0d)", errors);
    $finish;
  end
  initial begin #400000000 $display("FAILED (timeout)"); $finish; end
endmodule
