// Link hold (link_hold.sv, the "partner" output of link.v): a Pocket on a cable with a console
// that gives the clock, as in a trade. The Pocket's side is modelled with what rewind does to
// it: a snapshot every 15 frames, which stops the core for a while. Time is scaled: a frame
// is 4096 clock enables (one byte time) instead of 70224, a stop 2.5 ms.
//
// Checked: without the hold, bytes sent during a stop are lost (this is why it exists); with
// it none is lost after the first byte, no snapshot is made while bytes flow, snapshots
// come back a second after the last byte; the side that gives the clock holds too; a game
// alone never sets the hold, whether the open port reads FF or 00, and neither does a console
// that waits for a clock that never comes.
`timescale 1ns/1ps

module eReg_SavestateV #(parameter index=0, Adr=0, upper=0, lower=0, parameter [63:0] def=0)
  (input clk, input [63:0] BUS_Din, input [9:0] BUS_Adr, input BUS_wren, input BUS_rst,
   output [63:0] BUS_Dout, input [upper:lower] Din, output [upper:lower] Dout);
  assign Dout = def[upper:lower];
  assign BUS_Dout = {{(63-upper){1'b0}}, Din};
endmodule

module console #(parameter SNAPSHOTS = 0) (
  input clk,
  input use_hold,                   // 0: rewind does not know about the link (as before)
  input sck_i, input si, output sck_o, output so
);
  // 4.19 MHz clock enable, stopped while a snapshot is made
  reg [2:0] div = 0;
  reg ce = 0, stop = 0;
  always @(posedge clk) begin div <= div + 1'd1; ce <= (div == 0) && !stop; end

  reg rst = 1, sel_sc = 0, sel_sb = 0, wr_n = 1;
  reg [7:0] din = 0;
  wire [7:0] sb;
  wire [63:0] ss;
  wire irq, sc_start, sc_int_clock, sc_fast, partner, frame, hold;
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
    .partner(partner),
    .SaveStateBus_Din(64'd0), .SaveStateBus_Adr(10'd0),
    .SaveStateBus_wren(1'b0), .SaveStateBus_rst(1'b0), .SaveStateBus_Dout(ss)
  );

  game_frame #(.PERIOD(4096)) game_frame (.clk(clk), .ce(ce), .frame(frame));
  link_hold link_hold (.clk(clk), .reset(rst), .partner(partner), .frame(frame), .hold(hold));

  // rewind: a snapshot every 15 frames, 2.5 ms long, none while it is held off
  integer frames = 0, snapshots = 0, stop_left = 0;
  always @(posedge clk) if (SNAPSHOTS != 0) begin
    if (frame) frames <= frames + 1;
    if (stop) begin
      stop_left <= stop_left - 1;
      if (stop_left == 0) stop <= 0;
    end else if (frames >= 15 && !(use_hold && hold)) begin
      stop <= 1; stop_left <= 84000; frames <= 0; snapshots <= snapshots + 1;
    end
  end

  // a write of the game's CPU, which stands still with the core
  task cpu_write(input is_sc, input [7:0] v);
    begin
      @(negedge clk);
      while (!ce) @(negedge clk);
      din = v; sel_sc = is_sc; sel_sb = !is_sc; wr_n = 0;
      @(negedge clk);
      while (!ce) @(negedge clk);
      @(negedge clk);
      sel_sc = 0; sel_sb = 0; wr_n = 1;
    end
  endtask
endmodule

module tb;
  reg clk_a = 0, clk_b = 0;
  always #14.901 clk_a = ~clk_a;
  initial begin #7.3; forever #14.903 clk_b = ~clk_b; end

  reg use_hold = 0;
  wire sck_a, so_a, sck_b, so_b;
  wire #40 sck_ab = sck_a;
  wire #40 so_ab  = so_a;
  wire #40 so_ba  = so_b;

  // a: the other console, gives the clock. b: the Pocket, with rewind snapshots.
  console                    a (.clk(clk_a), .use_hold(1'b0),     .sck_i(1'b1),   .si(so_ba), .sck_o(sck_a), .so(so_a));
  console #(.SNAPSHOTS(1))   b (.clk(clk_b), .use_hold(use_hold), .sck_i(sck_ab), .si(so_ab), .sck_o(sck_b), .so(so_b));

  // c: a Pocket with nothing in the link port; the level of the open data pin is "open"
  reg open = 1;
  wire sck_c, so_c;
  console c (.clk(clk_a), .use_hold(1'b1), .sck_i(1'b1), .si(open), .sck_o(sck_c), .so(so_c));

  integer errors = 0;
  task check(input cond, input [8*80-1:0] name);
    if (cond === 1'b1) $display("ok   %0s", name);
    else begin $display("FAIL %0s", name); errors = errors + 1; end
  endtask

  // The Pocket's game: every byte that arrives is kept, the next one put up.
  integer b_got = 0, b_bad = 0, b_seen = 0;
  reg streaming = 0;
  function [7:0] x_of(input integer i); x_of = ((i * 37 + 11) & 8'hFF) | 8'h01; endfunction   // from a
  function [7:0] y_of(input integer i); y_of = ((i * 91 + 5) & 8'hFF) ^ 8'hA5; endfunction    // from b
  initial forever begin
    @(posedge clk_b);
    if (streaming && b.irqs != b_seen) begin
      b_seen = b.irqs;
      if (b_got > 0 && b.sb !== x_of(b_got)) b_bad = b_bad + 1;
      b_got = b_got + 1;
      b.cpu_write(0, y_of(b_got));
      b.cpu_write(1, 8'h80);
    end
  end

  // The other console sends "count" bytes, one every 1.3 ms, and counts the answers that are
  // not the Pocket's next byte. The first byte is left out: nothing can protect it.
  integer a_bad, snaps_before, snaps_during, i, ia, waited;
  task stream(input integer count);
    begin
      // start right after a snapshot, so that the first byte gets through
      @(negedge b.stop);
      #200000;
      b_got = 0; b_bad = 0; a_bad = 0; b_seen = b.irqs;
      b.cpu_write(0, y_of(0));
      b.cpu_write(1, 8'h80);
      streaming = 1;
      for (i = 0; i < count; i = i + 1) begin
        ia = a.irqs;
        a.cpu_write(0, x_of(i));
        a.cpu_write(1, 8'h81);
        waited = 0;
        while (a.irqs == ia && waited < 3000) begin #1000; waited = waited + 1; end
        if (i == 0) snaps_before = b.snapshots;
        else if (a.sb !== y_of(i)) a_bad = a_bad + 1;
        #300000;
      end
      snaps_during = b.snapshots - snaps_before;
      streaming = 0;
    end
  endtask

  integer frames0, n;
  initial begin
    repeat (40) @(negedge clk_a);
    a.rst = 0; b.rst = 0; c.rst = 0;

    // ---- as before: rewind does not know about the link
    use_hold = 0;
    stream(60);
    check(snaps_during >= 3, "without the hold, snapshots go on while bytes flow");
    check(a_bad > 0 && b_bad > 0, "without the hold, bytes sent during a snapshot are lost");
    $display("     (%0d of 59 answers wrong at the other console, %0d of %0d bytes wrong at the Pocket)", a_bad, b_bad, b_got);

    // let the hold of this run end, as after a trade
    #1000;
    a.rst = 1; b.rst = 1; repeat (8) @(negedge clk_a); a.rst = 0; b.rst = 0;

    // ---- with the hold
    use_hold = 1;
    check(!b.hold, "a reset ends the hold");
    stream(60);
    check(snaps_during == 0, "with the hold, no snapshot is made while bytes flow");
    check(a_bad == 0 && b_bad == 0 && b_got == 60, "with the hold, no byte is lost after the first");
    check(b.hold, "the hold is on after the last byte");
    check(a.hold, "the console that gives the clock holds as well, once it gets answers");

    // it ends 63 frames after the last byte, and rewind makes snapshots again
    frames0 = 0; n = b.snapshots;
    while (b.hold && frames0 < 200) begin @(posedge b.frame); frames0 = frames0 + 1; end
    check(frames0 >= 60 && frames0 <= 64, "the hold ends about 63 frames after the last byte");
    #8000000;
    check(b.snapshots > n, "after the hold, snapshots are made again");

    // ---- a game alone: nothing in the link port
    open = 1;
    c.cpu_write(0, 8'h42); c.cpu_write(1, 8'h81);
    #1500000;
    check(c.irqs == 1 && c.sb === 8'hFF && !c.hold, "a byte sent into an open port (reads FF) sets no hold");
    open = 0;
    c.cpu_write(0, 8'h42); c.cpu_write(1, 8'h81);
    #1500000;
    check(c.irqs == 2 && c.sb === 8'h00 && !c.hold, "a byte sent into an open port (reads 00) sets no hold");
    c.cpu_write(0, 8'h42); c.cpu_write(1, 8'h80);
    #3000000;
    check(c.irqs == 2 && !c.hold, "waiting for a clock that never comes sets no hold");

    if (errors == 0) $display("PASS"); else $display("FAIL %0d errors", errors);
    $finish;
  end
endmodule
