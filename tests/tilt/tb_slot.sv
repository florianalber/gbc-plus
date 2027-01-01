// The tilt bridge with a Game Boy cartridge in the slot and no EverDrive GBA PRO.
// The bridge cannot tell what is in the slot, so for about 90 seconds it speaks the GBA bus to
// whatever is there. This bench wires the slot as core_top.sv does (AD[15:0] = A0-A15 of a Game Boy
// cartridge, A[23:16] = D0-D7, /CS2 = /RES) and checks what such a cartridge gets to see:
//   - every write carries 00 and goes to 0000h-00FFh, which a mapper takes as "RAM off",
//   - /RES is never pulled low, PHI stays low,
//   - the bridge gives the slot back, also after resets in the middle of an access.
// The bus runs faster here than in the core (T = 2, a millisecond of 74 clocks) to keep the run short;
// the order of the accesses is the same.
`timescale 1ns/1ps
module tb;
  localparam integer HZ = 74_250;
  reg clk = 0; always #5 clk = ~clk;
  reg enable = 0;
  wire gave_up, ready, tilt_valid;
  wire [15:0] ad_out; wire ad_oe; wire [7:0] ahi_out; wire ahi_oe;
  wire cs_n, rd_n, wr_n, cs2_n, phi;

  // address lines while the bridge has released them: 0 keep the last value, 1 high, 2 low, 3 noise
  integer mode = 0;
  reg [15:0] a_keep = 16'h0000, noise = 16'h0000;
  always @(posedge clk) begin if (ad_oe) a_keep <= ad_out; noise <= $random; end
  wire [15:0] gb_a = ad_oe ? ad_out : (mode == 0) ? a_keep : (mode == 1) ? 16'hFFFF : (mode == 2) ? 16'h0000 : noise;

  // cartridge: ROM (/CE = A15, /OE = /RD), a mapper with a RAM enable register, RAM behind it
  wire rom_drive = ~gb_a[15] & ~rd_n;
  reg  ramg = 1'b0;
  wire ram_sel = ~cs_n & (gb_a[15:13] == 3'b101) & ramg;
  wire [7:0] gb_d = ahi_oe ? ahi_out : (rom_drive | (ram_sel & ~rd_n)) ? 8'hC3 : 8'hFF;

  edgba_bridge #(.CLK_HZ(HZ), .T(2)) dut (
    .clk(clk), .enable(enable), .auto_setup(1'b1), .cfg_tilt(1'b1), .cfg_gyro(1'b0), .diag(1'b0),
    .host_req(1'b0), .host_rnw(1'b1), .host_addr(8'h00), .host_wdata(16'h0000), .host_ack(), .host_rdata(),
    .ready(ready), .gave_up(gave_up), .gpio_fwd(), .tilt_x(), .tilt_y(), .tilt_valid(tilt_valid), .tilt_update(),
    .ad_out(ad_out), .ad_oe(ad_oe), .ad_in(gb_a), .ahi_out(ahi_out), .ahi_oe(ahi_oe), .ahi_in(gb_d),
    .cs_n(cs_n), .rd_n(rd_n), .wr_n(wr_n), .cs2_n(cs2_n), .phi(phi));

  // as in core_top: the slot follows the bridge only while it owns it
  wire own   = enable & ~gave_up;
  wire s_wr  = own ? wr_n  : 1'b1;
  wire s_res = own ? cs2_n : 1'b1;

  integer n_wr, n_rd, bad_data, bad_addr, ram_wr, res_low, phi_high, clocks, errors = 0;
  reg s_wr_q = 1'b1, rd_q = 1'b1;
  always @(posedge clk) begin
    clocks <= clocks + 1;
    s_wr_q <= s_wr; rd_q <= rd_n;
    if (own & ~rd_n & rd_q) n_rd <= n_rd + 1;
    if (~s_res) res_low <= res_low + 1;
    if (own & phi) phi_high <= phi_high + 1;
    if (s_wr & ~s_wr_q) begin               // a cartridge takes the write at the end of /WR
      n_wr <= n_wr + 1;
      if (gb_d != 8'h00) bad_data <= bad_data + 1;
      if (gb_a[15:8] != 8'h00) bad_addr <= bad_addr + 1;
      if (ram_sel) ram_wr <= ram_wr + 1;
      if (gb_a[15:13] == 3'b000) ramg <= (gb_d[3:0] == 4'hA);
    end
  end

  task clear; begin @(negedge clk); n_wr = 0; n_rd = 0; bad_data = 0; bad_addr = 0; ram_wr = 0; res_low = 0; phi_high = 0; clocks = 0; end endtask
  task check(input [8*40-1:0] what, input integer max_s);
    begin
      if (bad_data != 0 || bad_addr != 0 || ram_wr != 0 || res_low != 0 || phi_high != 0 || ready || tilt_valid
          || !gave_up || n_wr == 0 || clocks > max_s * HZ) begin
        errors = errors + 1;
        $display("FAIL: %0s: %0d writes (%0d not 00, %0d outside 00xx, %0d into RAM), /RES low %0d, PHI high %0d, ready %0d, gave up %0d after %0d s",
                 what, n_wr, bad_data, bad_addr, ram_wr, res_low, phi_high, ready, gave_up, clocks / HZ);
      end else
        $display("ok:   %0s: %0d writes, all 00 to 00xx, %0d reads, /RES high, slot given back after %0d s", what, n_wr, n_rd, clocks / HZ);
    end
  endtask

  task run(input [8*40-1:0] what, input integer m, input ram_on);
    begin
      enable = 0; repeat (400) @(posedge clk);
      mode = m; ramg = ram_on; clear;
      enable = 1; wait (gave_up); repeat (2000) @(posedge clk);
      check(what, 100);
    end
  endtask

  integer k, seed = 7;
  initial begin
    run("address lines keep their value", 0, 1'b0);
    run("address lines pulled high", 1, 1'b0);
    run("noise on the address lines", 3, 1'b0);
    run("RAM of the mapper left enabled", 0, 1'b1);
    // resets in the middle of an access, then a full run
    enable = 0; repeat (400) @(posedge clk); mode = 0; ramg = 0; clear;
    for (k = 0; k < 300; k = k + 1) begin
      enable = 1; repeat (1 + ($urandom(seed) % 3000)) @(posedge clk);
      enable = 0; repeat (1 + ($urandom(seed) % ((k % 3 == 0) ? 3 : 300))) @(posedge clk);
    end
    enable = 1; wait (gave_up); repeat (2000) @(posedge clk);
    check("300 resets in the middle", 120);
    if (errors == 0) $display("PASS"); else $display("FAIL: %0d", errors);
    $finish;
  end
endmodule
