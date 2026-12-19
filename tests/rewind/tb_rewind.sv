// Unit test for rewind_ctrl with the real PSRAM controller, a pin level PSRAM
// model and a model of gb_savestates' stream (one request per 64 bit word).
`timescale 1ns/1ps
module psram_chip(input [21:16] a, inout [15:0] dq, input adv_n, ce0_n, ce1_n, oe_n, we_n);
  reg [15:0] mem [0:(1<<23)-1];
  reg [21:0] la; reg die;
  always @(posedge adv_n) begin la = {a, dq}; die = ~ce1_n; end
  wire [15:0] #1 dq_held = dq;   // the controller releases dq on the edge that ends the write
  always @(posedge we_n) mem[{die, la}] = dq_held;
  assign #5 dq = (~oe_n & (~ce0_n | ~ce1_n)) ? mem[{die, la}] : 16'hzzzz;
endmodule

module tb;
  localparam WORDS = 300;       // dwords per state in this test
  reg clk = 0; always #14.9 clk = ~clk;
  reg reset = 0, enable = 1, button = 0, hold_off = 0, vsync = 0;
  wire rewinding, gb_save, gb_load, gb_ack; wire [63:0] gb_dout;
  reg gb_busy = 0, gb_req = 0; reg [63:0] gb_din = 0;
  reg apf_save = 0, apf_load = 0, apf_active = 0, apf_ack = 0, apf_save_hold = 0, apf_done = 0, clear = 0; reg [63:0] apf_dout = 0;
  wire apf_busy, apf_req;
  reg mirror_en = 0, mirror_written = 0, rd_en = 0; reg [18:0] rd_addr = 0;
  wire mirror_ready; wire [18:0] mirror_bytes; wire [15:0] rd_data;
  wire chip, bank, wr, rd; wire [21:0] addr; wire [15:0] wdata, rdata0, rdata1;
  wire busy0, busy1, rav0, rav1;
  wire [21:16] a0, a1; wire [15:0] dq0, dq1;
  wire adv0, ce00, ce01, oe0, we0, adv1, ce10, ce11, oe1, we1;

  rewind_ctrl #(.SNAP_FRAMES(3), .STEP_FRAMES(2), .START_FRAMES(4)) dut (
    .clk(clk), .reset(reset), .enable(enable), .button(button), .hold_off(hold_off), .vsync(vsync),
    .rewinding(rewinding), .gb_save(gb_save), .gb_load(gb_load), .gb_busy(gb_busy), .gb_req(gb_req),
    .gb_din(gb_din), .gb_dout(gb_dout), .gb_ack(gb_ack),
    .apf_save(apf_save), .apf_load(apf_load), .apf_active(apf_active), .apf_done(apf_done), .clear(clear),
    .apf_save_hold(apf_save_hold), .apf_busy(apf_busy),
    .mirror_en(mirror_en), .mirror_ready(mirror_ready), .mirror_bytes(mirror_bytes), .mirror_written(mirror_written),
    .rd_en(rd_en), .rd_addr(rd_addr), .rd_data(rd_data),
    .apf_req(apf_req), .apf_dout(apf_dout), .apf_ack(apf_ack),
    .ps_chip(chip), .ps_bank(bank), .ps_addr(addr), .ps_write(wr), .ps_read(rd), .ps_wdata(wdata),
    .ps_busy(chip ? busy1 : busy0), .ps_ravail(chip ? rav1 : rav0), .ps_rdata(chip ? rdata1 : rdata0));
  psram #(.CLOCK_SPEED(33.55443)) p0 (.clk(clk), .bank_sel(bank), .addr(addr), .write_en(wr & ~chip), .data_in(wdata),
    .write_high_byte(1'b1), .write_low_byte(1'b1), .read_en(rd & ~chip), .read_avail(rav0), .data_out(rdata0), .busy(busy0),
    .cram_a(a0), .cram_dq(dq0), .cram_wait(1'b0), .cram_clk(), .cram_adv_n(adv0), .cram_cre(), .cram_ce0_n(ce00),
    .cram_ce1_n(ce01), .cram_oe_n(oe0), .cram_we_n(we0), .cram_ub_n(), .cram_lb_n());
  psram #(.CLOCK_SPEED(33.55443)) p1 (.clk(clk), .bank_sel(bank), .addr(addr), .write_en(wr & chip), .data_in(wdata),
    .write_high_byte(1'b1), .write_low_byte(1'b1), .read_en(rd & chip), .read_avail(rav1), .data_out(rdata1), .busy(busy1),
    .cram_a(a1), .cram_dq(dq1), .cram_wait(1'b0), .cram_clk(), .cram_adv_n(adv1), .cram_cre(), .cram_ce0_n(ce10),
    .cram_ce1_n(ce11), .cram_oe_n(oe1), .cram_we_n(we1), .cram_ub_n(), .cram_lb_n());
  psram_chip c0 (a0, dq0, adv0, ce00, ce01, oe0, we0);
  psram_chip c1 (a1, dq1, adv1, ce10, ce11, oe1, we1);

  // ---- model of the game: a generation counter that advances every frame, and its savestates
  integer gen = 0;            // "game time"
  integer saves = 0, loads = 0, errors = 0, apf_words = 0, last_loaded = -1;
  integer save_clks = 0, t0;
  integer i;
  function [63:0] word(input integer g, input integer n);
    word = {g[15:0], n[15:0], ~g[15:0], g[15:0] ^ n[15:0] ^ 16'hA5C3};
  endfunction

  always begin  // frames
    repeat (19960) @(posedge clk);
    if (!gb_busy) gen = gen + 1;
    vsync = 1; repeat (40) @(posedge clk); vsync = 0;
  end

  reg pend_s = 0, pend_l = 0;
  always @(posedge clk) begin if (gb_save) pend_s <= 1; if (gb_load) pend_l <= 1; end

  task xfer(input integer n, input reg ld, output reg [63:0] got);
    begin
      gb_din = ld ? 64'hx : word(gen, n);
      gb_req = 1; @(posedge clk); #1 gb_req = 0;
      while (!gb_ack) @(posedge clk);
      got = gb_dout; #1;
    end
  endtask

  reg [63:0] got; integer g;
  always begin
    @(posedge clk);
    if (pend_s) begin
      pend_s <= 0;
      while (!vsync) @(posedge clk);
      #1 gb_busy = 1; repeat (100) @(posedge clk);
      t0 = $time;
      for (i = 0; i < WORDS; i = i + 1) begin xfer(i, 0, got); repeat (9) @(posedge clk); end
      save_clks = ($time - t0) / 29.8;
      #1 gb_busy = 0; saves = saves + 1;
    end else if (pend_l) begin
      pend_l <= 0;
      #1 gb_busy = 1; repeat (100) @(posedge clk);
      for (i = 0; i < WORDS; i = i + 1) begin
        xfer(i, 1, got);
        if (dut.active) begin
          if (i == 0) g = got[63:48];
          if (got !== word(g, i)) begin errors = errors + 1; if (errors < 5) $display("bad word %0d: %h", i, got); end
        end
        repeat (8) begin @(posedge clk); if (got !== gb_dout) errors = errors + 1; end
      end
      if (dut.active) begin last_loaded = g; gen = g; end
      #1 gb_busy = 0; loads = loads + 1;
    end
  end

  // the Pocket's side. Saves: answers every request. Loads: the bridge pushes the state into a
  // FIFO of 2048 64 bit words (16 KiB) at its own pace, no matter whether anybody reads it.
  integer q_in = 0, q_out = 0, q_total = 0, overflow = 0, push_gap = 40, load_gen = 0;
  reg loading = 0, want = 0, asked = 0;
  always @(posedge clk) begin
    apf_ack <= 0;
    apf_done <= 0;
    if (!loading) begin
      if (apf_req) begin apf_words = apf_words + 1; apf_ack <= 1; apf_dout <= 64'hDEAD_0000_0000_0000 | apf_words; end
    end else begin
      if (apf_req) want <= 1;
      if ((apf_req | want) && q_out < q_in && !apf_ack) begin
        apf_ack <= 1; apf_dout <= word(load_gen, q_out); q_out = q_out + 1; want <= 0;
      end
      // a level, like save_state_controller: until the receiver lets go of busy
      if (asked && q_out == q_in && q_in == q_total && apf_busy) apf_done <= 1;
    end
  end
  task pocket_load(input integer g, input integer n);   // pushes n words of state g, then asks for the load
    begin
      load_gen = g; q_in = 0; q_out = 0; q_total = n; asked = 0; loading = 1; overflow = 0;
      apf_active = 1;
      fork
        begin @(posedge clk); #1 apf_load = 1; @(posedge clk); #1 apf_load = 0; end
        begin
          while (q_in < n) begin
            repeat (push_gap) @(posedge clk);
            if (q_in - q_out >= 2048) overflow = overflow + 1;
            q_in = q_in + 1;
          end
        end
      join
      repeat (200) @(posedge clk); asked = 1;
      while (!apf_done) @(posedge clk);
      while (apf_busy) @(posedge clk);
      repeat (20) @(posedge clk); asked = 0; loading = 0; apf_active = 0;
    end
  endtask

  task check(input reg ok, input [511:0] what);
    begin if (!ok) begin errors = errors + 1; $display("FAIL: %0s", what); end else $display("ok:   %0s", what); end
  endtask

  integer s0, l0, g0, w0, e0;
  initial begin
    reset = 1; repeat (10) @(posedge clk); reset = 0;
    // 1. snapshots are taken every 3 frames after the start delay
    repeat (20000 * 40) @(posedge clk);
    check(saves >= 10 && saves <= 13, "snapshots at the frame interval");
    check(apf_words == 0, "snapshot stream stays away from the Pocket");
    $display("      one snapshot of %0d words took %0d clocks (%0d per word incl. 10 of the model)", WORDS, save_clks, save_clks / WORDS);
    // 2. holding the button walks back through them, newest first
    while (dut.active | gb_busy) @(posedge clk);
    s0 = saves; g0 = gen; button = 1;
    repeat (20000 * 5) @(posedge clk);
    check(loads >= 2 && last_loaded < g0 && last_loaded >= 0, "rewind loads an older state");
    check(saves == s0, "no snapshots while rewinding");
    repeat (20000 * 80) @(posedge clk);
    check(errors == 0, "every loaded word matches what was saved");
    check(dut.count == 1, "ring runs down to the oldest snapshot and stays there");
    g = last_loaded; button = 0;
    repeat (20000 * 10) @(posedge clk);
    check(saves > s0 && rewinding == 0, "snapshots resume after release");
    // 3. a save from the Pocket passes through, also when it arrives during a snapshot
    w0 = apf_words; s0 = saves;
    @(posedge dut.active); repeat (50) @(posedge clk);
    apf_active = 1; apf_save = 1; @(posedge clk); #1 apf_save = 0;
    repeat (20000 * 4) @(posedge clk);
    check(apf_words - w0 == WORDS, "Pocket save gets its whole stream after the snapshot");
    apf_active = 0;
    // 3b. a save from the Pocket waits while the cartridge is being written
    repeat (20000 * 2) @(posedge clk);
    w0 = apf_words; apf_save_hold = 1;
    apf_active = 1; apf_save = 1; @(posedge clk); #1 apf_save = 0;
    repeat (20000 * 4) @(posedge clk);
    check(apf_words == w0, "Pocket save is held back during a cartridge write");
    apf_save_hold = 0;
    repeat (20000 * 4) @(posedge clk);
    check(apf_words - w0 == WORDS, "and runs afterwards");
    apf_active = 0;
    // 3c. a save for the Pocket with the mirror on: also lands in PSRAM, readable at the port
    repeat (20000 * 2) @(posedge clk);
    while (dut.active | gb_busy) @(posedge clk);
    w0 = apf_words; mirror_en = 1;
    apf_active = 1; apf_save = 1; @(posedge clk); #1 apf_save = 0;
    @(posedge gb_busy); g = gen;
    repeat (20000 * 4) @(posedge clk);
    apf_active = 0; mirror_en = 0;
    check(apf_words - w0 == WORDS, "Pocket save still gets its whole stream");
    check(mirror_ready && mirror_bytes == WORDS * 8, "mirror holds the whole save");
    s0 = saves; repeat (20000 * 8) @(posedge clk);
    check(saves == s0, "no snapshots while the copy waits");
    e0 = 0;
    for (i = 0; i < WORDS * 4; i = i + 1) begin   // like data_unloader: 16 bits, held for 24 clocks
      @(posedge clk); #1 rd_addr = i * 2; rd_en = 1; repeat (24) @(posedge clk); #1
      if (rd_data !== ((word(g, i / 4) >> (16 * (i % 4))) & 16'hFFFF)) begin
        e0 = e0 + 1; if (e0 < 6) $display("      port %0d: %h, want %h", i, rd_data, (word(g, i / 4) >> (16 * (i % 4))) & 16'hFFFF);
      end
      rd_en = 0; repeat (3) @(posedge clk);
    end
    check(e0 == 0, "every word reads back through the port");
    errors = errors + e0;
    mirror_written = 1; repeat (10) @(posedge clk); mirror_written = 0;
    check(!mirror_ready, "released after the writer is done");
    repeat (20000 * 8) @(posedge clk);
    check(saves > s0, "snapshots resume");
    // 4. a load from the Pocket goes through the inbox into the core
    l0 = loads; e0 = errors;
    pocket_load(5000, WORDS);
    repeat (20000 * 2) @(posedge clk);
    check(overflow == 0 && loads == l0 + 1 && last_loaded == 5000 && errors == e0, "Pocket load reaches the core through PSRAM");
    check(dut.count <= 1, "and starts a new ring");
    // 4b. the load arrives while the core is held in reset (cartridge being copied), more data
    //     than the FIFO holds, at the fastest bridge pace
    repeat (20000 * 10) @(posedge clk);
    reset = 1; l0 = loads; push_gap = 20;
    pocket_load(6000, 3000);
    check(overflow == 0, "FIFO does not overflow while the core is in reset");
    check(loads == l0 && dut.in_full, "state waits in PSRAM while the core is in reset");
    repeat (20000 * 2) @(posedge clk);
    reset = 0;
    repeat (20000 * 2) @(posedge clk);
    check(loads == l0 + 1 && last_loaded == 6000 && errors == e0, "and goes in once the core runs");
    push_gap = 40;
    // 4c. a load that comes in during a snapshot cuts the snapshot short
    repeat (20000 * 10) @(posedge clk);
    @(posedge dut.active); repeat (300) @(posedge clk);
    l0 = loads; s0 = dut.count;
    pocket_load(7000, WORDS);
    repeat (20000 * 2) @(posedge clk);
    check(overflow == 0 && last_loaded == 7000 && errors == e0, "load during a snapshot");
    // 4d. Pocket resets the core before the waiting state went in: it is dropped
    reset = 1; l0 = loads;
    pocket_load(8000, WORDS);
    clear = 1; repeat (10) @(posedge clk); clear = 0; reset = 0;
    repeat (20000 * 2) @(posedge clk);
    check(loads == l0 && !dut.in_full, "reset by the Pocket drops a waiting state");
    // 5. the ring wraps over all 62 slots and reset empties it
    repeat (20000 * 3 * 70) @(posedge clk);
    check(dut.count == 62, "ring fills to 62 snapshots");
    button = 1; repeat (20000 * 2 * 70) @(posedge clk);
    check(errors == 0 && dut.count == 1, "rewind across both chips and the wrap");
    button = 0; reset = 1; repeat (10) @(posedge clk); reset = 0; repeat (3000) @(posedge clk);
    check(dut.count == 0, "reset empties the ring");
    // 6. menu open: nothing happens
    hold_off = 1; s0 = saves; repeat (20000 * 20) @(posedge clk);
    check(saves == s0, "no snapshots while the menu is open");
    if (errors == 0) $display("PASS"); else $display("FAILED (%0d)", errors);
    $finish;
  end
endmodule
