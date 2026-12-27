// Two link ports crossed like two handhelds with a cable: independent clocks, wire delay,
// one side with the internal clock (master), one with the external clock (slave).
// After sim/link/tb.sv by RndMnkIII (budude2/openfpga-GBC pull request 101).
//
// Checked: both bytes arrive at 8 kHz and at the 262 kHz of the Game Boy Color, in normal and
// double speed, also with the slave in fast forward or slow motion; the time a byte takes; a
// byte with the clock bit off stays slow; a memory made during a fast transfer, and one from
// before the fast clock existed.
`timescale 1ns/1ps

// Stand-in for the savestate register (VHDL): "loaded" is what a memory brings
module eReg_SavestateV #(parameter index=0, Adr=0, upper=0, lower=0, parameter [63:0] def=0)
  (input clk, input [63:0] BUS_Din, input [9:0] BUS_Adr, input BUS_wren, input BUS_rst,
   output [63:0] BUS_Dout, input [upper:lower] Din, output [upper:lower] Dout);
  reg [63:0] loaded = def;
  assign Dout = loaded[upper:lower];
  assign BUS_Dout = {{(63-upper){1'b0}}, Din};
endmodule

module handheld (
  input clk,
  input integer rate,               // clock enables per 48 clocks: 6 = 4 MHz, 12 = 8 MHz
  input sck_i, input si, output sck_o, output so
);
  integer acc = 0;
  reg ce = 0;
  always @(posedge clk) begin
    if (acc + rate >= 48) begin acc <= acc + rate - 48; ce <= 1; end
    else begin acc <= acc + rate; ce <= 0; end
  end

  reg rst = 1, sel_sc = 0, sel_sb = 0, wr_n = 1;
  reg [7:0] din = 0;
  wire [7:0] sb;
  wire [63:0] ss;
  wire irq, sc_start, sc_int_clock, sc_fast;
  integer irqs = 0;
  reg irq_d = 0;
  always @(posedge clk) begin
    irq_d <= irq;
    if (irq === 1'b1 && !irq_d) irqs <= irqs + 1;
  end

  link link (
    .clk_sys(clk), .ce(ce), .rst(rst),
    .sel_sc(sel_sc), .sel_sb(sel_sb), .cpu_wr_n(wr_n),
    .sc_start_in(din[7]), .sc_int_clock_in(din[0]), .sc_fast_in(din[1]),
    .sb_in(din), .serial_clk_in(sck_i), .serial_data_in(si),
    .serial_clk_out(sck_o), .serial_data_out(so), .sb(sb),
    .serial_irq(irq), .sc_start(sc_start), .sc_int_clock(sc_int_clock), .sc_fast(sc_fast),
    .SaveStateBus_Din(64'd0), .SaveStateBus_Adr(10'd0),
    .SaveStateBus_wren(1'b0), .SaveStateBus_rst(1'b0), .SaveStateBus_Dout(ss)
  );

  task cpu_write(input is_sc, input [7:0] v);
    begin
      @(negedge clk);
      while (!ce) @(negedge clk);
      din = v; sel_sc = is_sc; sel_sb = !is_sc; wr_n = 0;
      @(negedge clk);
      sel_sc = 0; sel_sb = 0; wr_n = 1;
    end
  endtask
endmodule

module tb;
  reg clk_a = 0, clk_b = 0;
  // 33.55 MHz on both sides, slightly different, unrelated phase
  always #14.901 clk_a = ~clk_a;
  initial begin #7.3; forever #14.903 clk_b = ~clk_b; end

  integer rate_a = 6, rate_b = 6;
  wire sck_a, so_a, sck_b, so_b;
  wire #40 sck_ab = sck_a;   // level shifters and cable
  wire #40 so_ab  = so_a;
  wire #40 so_ba  = so_b;

  handheld a (.clk(clk_a), .rate(rate_a), .sck_i(sck_ab), .si(so_ba), .sck_o(sck_a), .so(so_a)); // master
  handheld b (.clk(clk_b), .rate(rate_b), .sck_i(sck_ab), .si(so_ab), .sck_o(sck_b), .so(so_b)); // slave

  integer errors = 0;
  integer bad, ia, ib, n, waited;
  reg [7:0] x, y;
  real t0, t1, expected;

  // one byte each way; t1 is how long the master took
  task transfer(input fast);
    begin
      x = $random; y = $random;
      ia = a.irqs; ib = b.irqs;
      b.cpu_write(0, y);
      b.cpu_write(1, {6'b100000, fast, 1'b0});
      a.cpu_write(0, x);
      #(3000 + $urandom % 3000);
      a.cpu_write(1, {6'b100000, fast, 1'b1});
      t0 = $realtime; waited = 0;
      while (a.irqs == ia && waited < 2000) begin #1000; waited = waited + 1; end
      t1 = $realtime - t0;
      #8000;
      if (a.irqs != ia + 1 || b.irqs != ib + 1 || a.sb !== y || b.sb !== x) bad = bad + 1;
    end
  endtask

  task run(input fast, input integer ra, input integer rb, input integer count, input [8*40-1:0] name);
    begin
      rate_a = ra; rate_b = rb; bad = 0;
      #20000;
      for (n = 0; n < count; n = n + 1) transfer(fast);
      // 8 bits of 16 or 512 clock enables, a clock enable is 48 / rate clocks of 29.802 ns
      expected = 8.0 * (fast ? 16 : 512) * 48.0 / ra * 29.802;
      if (t1 < expected - 1500 || t1 > expected + 2500) begin
        $display("FAIL %0s: a byte took %0.1f us, expected %0.1f", name, t1 / 1000, expected / 1000);
        errors = errors + 1;
      end
      if (bad != 0) begin
        $display("FAIL %0s: %0d of %0d bytes wrong", name, bad, count);
        errors = errors + 1;
      end else $display("ok   %0s: %0d bytes, %0.1f us each", name, count, t1 / 1000);
    end
  endtask

  task check(input cond, input [8*60-1:0] name);
    if (cond === 1'b1) $display("ok   %0s", name);
    else begin $display("FAIL %0s", name); errors = errors + 1; end
  endtask

  reg [63:0] memory;
  integer left;

  initial begin
    repeat (40) @(negedge clk_a);
    a.rst = 0; b.rst = 0;

    //  fast  master slave
    run(0,  6,  6,  40, "slow, both normal speed");
    run(0, 12,  6,  40, "slow, master double speed");
    run(0,  6, 12,  40, "slow, slave double speed");
    run(1,  6,  6, 400, "fast, both normal speed");
    run(1, 12,  6, 400, "fast, master double speed");
    run(1,  6, 12, 400, "fast, slave double speed");
    run(1, 12, 12, 400, "fast, both double speed");
    run(1,  6, 18, 400, "fast, slave in 3x fast forward");
    run(1,  6,  3, 400, "fast, slave in 0.5x slow motion");

    // A memory made in the middle of a fast byte goes on at the fast clock
    rate_a = 6; rate_b = 6;
    #20000;
    a.cpu_write(0, 8'h5A);
    a.cpu_write(1, 8'h83);
    #15000;
    @(negedge clk_a);
    memory = a.ss;
    left = memory[5:2];
    #100000;
    a.cpu_write(1, 8'h00);
    check(a.sc_fast === 1'b0, "SC bit 1 can be cleared");
    a.link.iREG_SAVESTATE_HDMA.loaded = memory;
    a.rst = 1; repeat (4) @(negedge clk_a);
    ia = a.irqs;
    a.rst = 0;
    check(a.sc_fast && a.sc_start && a.sc_int_clock, "a memory keeps SC");
    #(left * 3815 + 1500);
    check(left > 0 && left < 8 && a.irqs == ia + 1, "a memory finishes its fast byte in time");

    // A memory from before the fast clock existed: bit 17 is 0, the byte stays slow
    a.link.iREG_SAVESTATE_HDMA.loaded = {47'd0, 9'd511, 1'b1, 1'b0, 4'd8, 2'b11};
    a.rst = 1; repeat (4) @(negedge clk_a);
    ia = a.irqs;
    a.rst = 0;
    #900000;
    check(!a.sc_fast && a.irqs == ia, "an old memory goes on slowly");
    #100000;
    check(a.irqs == ia + 1, "an old memory finishes its slow byte");

    if (errors == 0) $display("PASS"); else $display("FAIL %0d errors", errors);
    $finish;
  end
endmodule
