// Test of link_rom: the ROM of the second Game Boy in PSRAM.
// Loads a pattern the way a ROM file comes in, then reads it back the way the mapper does
// and measures how many clk_sys pass between a new address and the right byte.
`timescale 1ns/1ps

module psram_chip(input [21:16] a, inout [15:0] dq, input adv_n, ce0_n, ce1_n, oe_n, we_n);
  reg [15:0] mem [0:(1<<23)-1];
  reg [21:0] la; reg die;
  always @(posedge adv_n) begin la = {a, dq}; die = ~ce1_n; end
  wire [15:0] #1 dq_held = dq;   // the controller releases dq on the edge that ends the write
  always @(posedge we_n) mem[{die, la}] = dq_held;
  // 70 ns from the address latch to valid data, as in the data sheet
  reg valid = 0;
  always @(negedge adv_n) begin valid = 0; valid <= #70 1; end
  assign #5 dq = (~oe_n & (~ce0_n | ~ce1_n)) ? (valid ? mem[{die, la}] : 16'hxxxx) : 16'hzzzz;
endmodule

module tb;
  reg clk = 0;
  always #14.9 clk = ~clk;   // 33.55 MHz

  reg         download = 0, ioctl_wr = 0;
  reg  [24:0] ioctl_addr = 0;
  reg  [15:0] ioctl_dout = 0;
  reg  [22:0] addr = 0;
  wire [7:0]  dout;
  wire        pending;

  wire [21:16] cram_a;
  wire [15:0]  cram_dq;
  wire cram_clk, cram_adv_n, cram_cre, cram_ce0_n, cram_ce1_n, cram_oe_n, cram_we_n, cram_ub_n, cram_lb_n;

  link_rom dut (.clk(clk), .download(download), .ioctl_wr(ioctl_wr), .ioctl_addr(ioctl_addr),
                .ioctl_dout(ioctl_dout), .addr(addr), .dout(dout), .pending(pending),
                .cram_a(cram_a), .cram_dq(cram_dq), .cram_wait(1'b0), .cram_clk(cram_clk),
                .cram_adv_n(cram_adv_n), .cram_cre(cram_cre), .cram_ce0_n(cram_ce0_n),
                .cram_ce1_n(cram_ce1_n), .cram_oe_n(cram_oe_n), .cram_we_n(cram_we_n),
                .cram_ub_n(cram_ub_n), .cram_lb_n(cram_lb_n));

  psram_chip chip (.a(cram_a), .dq(cram_dq), .adv_n(cram_adv_n), .ce0_n(cram_ce0_n),
                   .ce1_n(cram_ce1_n), .oe_n(cram_oe_n), .we_n(cram_we_n));

  // the byte the "ROM file" holds at an address
  function [7:0] pat(input [22:0] a);
    pat = a[7:0] ^ a[15:8] ^ {a[22:16], 1'b1} ^ 8'h5a;
  endfunction

  localparam WORDS = 3000;
  integer i, n, worst = 0, fails = 0, checks = 0;

  task load_word(input [22:0] a);
    begin
      @(posedge clk); #1;
      ioctl_addr = {2'b00, a}; ioctl_dout = {pat(a | 23'd1), pat(a)}; ioctl_wr = 1;
      @(posedge clk); #1; ioctl_wr = 0;
      repeat (19) @(posedge clk);   // the loader leaves 20 clocks between words
    end
  endtask

  // New address right after a clock edge (as the Game Boy does it). The address then stays for
  // 12 clocks, the time the CPU waits in double speed mode; n is the last clock at which the
  // byte was not yet the right one. (An earlier match can be chance: the old word is still out.)
  task read_byte(input [22:0] a);
    integer k;
    begin
      @(posedge clk); #1; addr = a; #1;
      n = 0;
      for (k = 1; k <= 12; k = k + 1) begin
        if (dout !== pat(a)) n = k;
        // fast forward steps when pending is low: the byte has to be right then
        if (!pending && dout !== pat(a)) begin fails = fails + 1; $display("bad   addr %h: not pending, but %h", a, dout); end
        @(posedge clk); #1;
      end
      checks = checks + 1;
      if (dout !== pat(a)) begin fails = fails + 1; $display("bad   addr %h: %h, expected %h", a, dout, pat(a)); end
      if (n > worst) worst = n;
    end
  endtask

  reg [22:0] a;
  initial begin
    repeat (5) @(posedge clk);
    download = 1;
    for (i = 0; i < WORDS; i = i + 1) load_word(i * 2);
    // a far bank too
    for (i = 0; i < 64; i = i + 1) load_word(23'h7F0000 + i * 2);
    repeat (30) @(posedge clk);
    download = 0;
    repeat (4) @(posedge clk);

    // sequential bytes, as a program runs
    for (i = 0; i < 2000; i = i + 1) read_byte(i);
    $display("ok    sequential read, worst %0d clocks", worst);
    // jumps, bank changes
    for (i = 0; i < 500; i = i + 1) begin
      a = (i * 2654435) % (WORDS * 2);
      read_byte(i[0] ? a : 23'h7F0000 + (a % 128));
    end
    $display("ok    random read, worst %0d clocks", worst);

    // the address moves again after 4 clocks (one 8 MHz step), before the first read is back:
    // the last address has to win, within 12 clocks
    worst = 0;
    for (i = 0; i < 300; i = i + 1) begin
      @(posedge clk); #1; addr = (i * 77 + 2) % (WORDS * 2);
      repeat (3) @(posedge clk);
      read_byte((i * 131 + 1001) % (WORDS * 2));
    end
    $display("ok    address moved mid read, worst %0d clocks", worst);

    $display("      one read costs up to %0d clk_sys, the CPU waits 12 in double speed", worst);
    if (fails == 0 && worst <= 10 && checks == 2800) $display("PASS  %0d reads", checks);
    else $display("FAIL  %0d errors, worst %0d, %0d reads", fails, worst, checks);
    $finish;
  end
endmodule
