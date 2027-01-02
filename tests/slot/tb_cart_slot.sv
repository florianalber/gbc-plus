// The cartridge slot as a cartridge in it sees it: src/gb/cart_slot.sv with the real rumbler,
// the Pocket's level translators and three Game Boy cartridges with a save on the same pins.
//
// A game from the SD card must leave such a cartridge alone, whatever the pins it does not
// drive happen to carry (high, low, noise):
//   - at rest the slot looks like that of a core that does not use it, and /RES is held low,
//   - a rumble command reaches a rumble cartridge (one click per command, the bit set up before
//     /WR and held after it) and is a write to FF00 or FF02 for everything else,
//   - no mapper register and no byte of a save changes, not even on a cartridge that ignores
//     /RES, and not on one that selects its RAM by the address alone and never closes it.
// With Play Cartridge the pins carry the bus master and the game's accesses as before, and a
// game with rumble no longer adds /WR pulses of the core's own.
`timescale 1ns/1ps

// Game Boy cartridge: a mapper with a RAM enable and a RAM bank register, and a save RAM.
// A write counts for as long as /WR is low, as it does for a RAM chip.
module gb_cart #(
  parameter OBEYS_RES = 1,   // /RES clears the mapper and closes the RAM (original mappers)
  parameter USES_CS   = 1,   // the RAM needs /CS low; 0: chosen by A15-A13 alone
  parameter RAM_OPEN  = 0    // 1: no RAM enable register, the RAM is always writable
) (
  input wire clk, input wire clear,
  input wire [15:0] a, input wire [7:0] d, input wire wr_n, input wire cs_n, input wire res_n
);
  reg        ramg;
  reg [7:0]  rambank;
  reg [7:0]  ram [0:63];
  integer    reg_wr, ram_wr, i;
  wire       in_reset = (OBEYS_RES != 0) & ~res_n;
  wire       ram_sel  = (a[15:13] == 3'b101) & ((USES_CS == 0) | ~cs_n) & (ramg | (RAM_OPEN != 0));
  always @(posedge clk) begin
    if (clear) begin
      ramg <= 1'b1; rambank <= 8'h03; reg_wr <= 0; ram_wr <= 0;   // the game left its RAM enabled
      for (i = 0; i < 64; i = i + 1) ram[i] <= 8'h40 + i[7:0];
    end else if (in_reset) begin
      ramg <= 1'b0; rambank <= 8'h00;
    end else if (!wr_n) begin
      if (!a[15]) begin
        reg_wr <= reg_wr + 1;
        if (a[14:13] == 2'b00) ramg    <= (d[3:0] == 4'hA);
        if (a[14:13] == 2'b10) rambank <= d;
      end
      if (ram_sel) begin ram_wr <= ram_wr + 1; ram[a[5:0]] <= d; end
    end
  end
  function integer ram_changed; input dummy; integer k; begin
    ram_changed = 0;
    for (k = 0; k < 64; k = k + 1) if (ram[k] !== 8'h40 + k[7:0]) ram_changed = ram_changed + 1;
  end endfunction
endmodule

module tb;
  reg clk = 0; always #5 clk = ~clk;

  // ---- what core_top feeds the slot ----
  reg         physical = 0, edb_own = 0;
  reg  [15:0] edb_ad_out = 0; reg edb_ad_oe = 0; reg [7:0] edb_ahi_out = 0; reg edb_ahi_oe = 0;
  reg         edb_cs_n = 1, edb_rd_n = 1, edb_wr_n = 1, edb_cs2_n = 1;
  reg         bm_busy = 0; reg [15:0] bm_a = 0; reg bm_phi = 0, bm_wr_n = 1, bm_rd_n = 1, bm_cs_n = 1;
  reg  [7:0]  bm_dout = 0; reg bm_dout_en = 0;
  reg         cart_access = 0, cart_wr = 0, cart_stb = 0, cart_phi = 0, cart_cs_n = 1;
  reg  [15:0] cart_a = 0; reg [7:0] cart_dout = 0;
  reg         reset = 1, rumble_en = 1, rumbling = 0;
  wire        r_wr_n, r_bit, r_active;

  rumbler rumbler (.clk(clk), .reset(reset), .rumble_en(rumble_en), .rumbling(rumbling),
                   .cart_wr(r_wr_n), .cart_rumble(r_bit), .active(r_active));

  wire [7:0] b3, b2, b1; wire [7:4] b0; wire p30, p31;
  wire       d3, d2, d1, d0, d30, d31, pwroff;

  cart_slot dut (
    .physical(physical), .edb_own(edb_own),
    .edb_ad_out(edb_ad_out), .edb_ad_oe(edb_ad_oe), .edb_ahi_out(edb_ahi_out), .edb_ahi_oe(edb_ahi_oe),
    .edb_cs_n(edb_cs_n), .edb_rd_n(edb_rd_n), .edb_wr_n(edb_wr_n), .edb_cs2_n(edb_cs2_n),
    .bm_busy(bm_busy), .bm_a(bm_a), .bm_phi(bm_phi), .bm_wr_n(bm_wr_n), .bm_rd_n(bm_rd_n), .bm_cs_n(bm_cs_n),
    .bm_dout(bm_dout), .bm_dout_en(bm_dout_en),
    .cart_access(cart_access), .cart_wr(cart_wr), .cart_stb(cart_stb), .cart_phi(cart_phi), .cart_cs_n(cart_cs_n),
    .cart_a(cart_a), .cart_dout(cart_dout),
    .rumble_active(r_active), .rumble_wr_n(r_wr_n), .rumble_bit(r_bit),
    .cart_tran_bank3(b3), .cart_tran_bank3_dir(d3), .cart_tran_bank2(b2), .cart_tran_bank2_dir(d2),
    .cart_tran_bank1(b1), .cart_tran_bank1_dir(d1), .cart_tran_bank0(b0), .cart_tran_bank0_dir(d0),
    .cart_tran_pin30(p30), .cart_tran_pin30_dir(d30), .cart_pin30_pwroff_reset(pwroff),
    .cart_tran_pin31(p31), .cart_tran_pin31_dir(d31));

  // ---- level translators: a line the Pocket does not drive carries what the test says ----
  integer     fmode = 0;                     // 0 high, 1 low, 2 noise
  reg  [15:0] fl_a = 16'hFFFF; reg [7:0] fl_d = 8'hFF; reg [3:0] fl_c = 4'hF;
  always @(posedge clk) begin
    fl_a <= (fmode == 0) ? 16'hFFFF : (fmode == 1) ? 16'h0000 : $random;
    fl_d <= (fmode == 0) ? 8'hFF    : (fmode == 1) ? 8'h00    : $random;
    fl_c <= (fmode == 0) ? 4'hF     : (fmode == 1) ? 4'h0     : $random;
  end
  wire [15:0] c_a; wire [7:0] c_d; wire [7:4] c_c;     // at the cartridge: address, data, {PHI, /WR, /RD, /CS}
  genvar g;
  generate
    for (g = 0; g < 8; g = g + 1) begin : tr
      assign c_a[g]     = (d3 === 1'b1 && b3[g] !== 1'bz) ? b3[g] : fl_a[g];
      assign c_a[8 + g] = (d2 === 1'b1 && b2[g] !== 1'bz) ? b2[g] : fl_a[8 + g];
      assign c_d[g]     = (d1 === 1'b1 && b1[g] !== 1'bz) ? b1[g] : fl_d[g];
    end
    for (g = 4; g < 8; g = g + 1) begin : tr0
      assign c_c[g]     = (d0 === 1'b1 && b0[g] !== 1'bz) ? b0[g] : fl_c[g - 4];
    end
  endgenerate
  // /RES: the Pocket's own circuit pulls it low unless the core drives cart_pin30_pwroff_reset high
  wire c_res = (pwroff !== 1'b1) ? 1'b0 : (d30 === 1'b1 && p30 !== 1'bz) ? p30 : 1'b1;

  reg clear = 1;
  gb_cart #(.OBEYS_RES(1), .USES_CS(1), .RAM_OPEN(0)) orig (clk, clear, c_a, c_d, c_c[6], c_c[4], c_res);
  gb_cart #(.OBEYS_RES(0), .USES_CS(1), .RAM_OPEN(0)) deaf (clk, clear, c_a, c_d, c_c[6], c_c[4], c_res);
  gb_cart #(.OBEYS_RES(0), .USES_CS(0), .RAM_OPEN(1)) bare (clk, clear, c_a, c_d, c_c[6], c_c[4], c_res);

  // ---- watchers ----
  integer errors = 0;
  integer watch_sd = 0, hold_min = 8, keep_bit = 1;
  integer e_ctl, e_data, e_res, e_irq, e_cmd, e_rest, e_addr, e_setup, e_hold;
  integer n_stb, n_low, clicks, run, hold_left, r_low;
  reg wr_q = 1'b1, a1_q = 1'b0, pak = 1'b0, ok_q = 1'b0, a1_held = 1'b0;
  // the whole address of a command: A8-A15 high, A1 the bit, the rest low, all driven
  wire addr_ok = (d3 === 1'b1) & (d2 === 1'b1) & (c_a[15:8] == 8'hFF) & (c_a[7:2] == 6'd0) & ~c_a[0];
  always @(posedge clk) begin
    wr_q <= c_c[6]; a1_q <= c_a[1]; ok_q <= addr_ok;
    if (!r_wr_n) r_low <= r_low + 1;                       // the rumbler did ask for a strobe
    if (!c_c[6]) begin
      n_low <= n_low + 1;
      if (!addr_ok) e_addr <= e_addr + 1;
    end
    // the address has to stand for 8 clocks before /WR falls ...
    run <= !addr_ok ? 0 : (!ok_q || c_a[1] != a1_q) ? 1 : run + 1;
    if (!c_c[6] && wr_q && run < 8) e_setup <= e_setup + 1;
    // ... and for hold_min clocks after it rises, where the rumble cartridge takes A1
    if (c_c[6] && !wr_q) begin
      n_stb <= n_stb + 1;
      if (a1_q != pak) clicks <= clicks + 1;
      pak <= a1_q; a1_held <= a1_q; hold_left <= hold_min - 1;
      if (!addr_ok || (keep_bit != 0 && c_a[1] != a1_q)) e_hold <= e_hold + 1;
    end else if (hold_left > 0) begin
      hold_left <= hold_left - 1;
      if (!addr_ok || (keep_bit != 0 && c_a[1] != a1_held)) e_hold <= e_hold + 1;
    end

    if (watch_sd != 0) begin
      if (b0[7] !== 1'b1 || b0[5] !== 1'b1 || b0[4] !== 1'b1 || d0 !== 1'b1) e_ctl <= e_ctl + 1;
      if (d1 !== 1'b0 || b1 !== 8'hzz) e_data <= e_data + 1;
      if (pwroff !== 1'b0 || d30 !== 1'b0 || c_res !== 1'b0) e_res <= e_res + 1;
      if (p31 !== 1'bz || d31 !== 1'b0) e_irq <= e_irq + 1;
      if (r_active) begin
        if (d3 !== 1'b1 || d2 !== 1'b1 || b2 !== 8'hFF || b3 !== {6'd0, r_bit, 1'b0}) e_cmd <= e_cmd + 1;
      end else begin
        if (d3 !== 1'b0 || d2 !== 1'b0 || b3 !== 8'hzz || b2 !== 8'hzz || b0[6] !== 1'b1) e_rest <= e_rest + 1;
      end
    end
  end

  task start; begin
    @(negedge clk); clear = 1; @(negedge clk); clear = 0;
    e_ctl = 0; e_data = 0; e_res = 0; e_irq = 0; e_cmd = 0; e_rest = 0; e_addr = 0; e_setup = 0; e_hold = 0;
    n_stb = 0; n_low = 0; clicks = 0; r_low = 0; hold_left = 0; run = 0; pak = r_bit;
    @(negedge clk);
  end endtask

  function integer carts_touched; input dummy; begin
    carts_touched = orig.reg_wr + orig.ram_wr + orig.ram_changed(0)
                  + deaf.reg_wr + deaf.ram_wr + deaf.ram_changed(0) + (deaf.ramg !== 1'b1) + (deaf.rambank !== 8'h03)
                  + bare.reg_wr + bare.ram_wr + bare.ram_changed(0);
  end endfunction

  task report(input [8*64-1:0] what, input integer ok, input [8*64-1:0] more);
    begin
      if (ok != 0 && carts_touched(0) == 0)
        $display("ok:   %0s: %0s", what, more);
      else begin
        errors = errors + 1;
        $display("FAIL: %0s: %0s", what, more);
        $display("      strobes %0d (%0d clicks), pins: control %0d data %0d /RES %0d IRQ %0d command %0d rest %0d, address %0d setup %0d hold %0d",
                 n_stb, clicks, e_ctl, e_data, e_res, e_irq, e_cmd, e_rest, e_addr, e_setup, e_hold);
        $display("      cartridge that obeys /RES: %0d register writes, %0d RAM writes, %0d bytes changed", orig.reg_wr, orig.ram_wr, orig.ram_changed(0));
        $display("      cartridge that ignores /RES: %0d register writes, %0d RAM writes, %0d bytes changed, RAM enable %0d, RAM bank %0d", deaf.reg_wr, deaf.ram_wr, deaf.ram_changed(0), deaf.ramg, deaf.rambank);
        $display("      cartridge with its RAM always open: %0d register writes, %0d RAM writes, %0d bytes changed", bare.reg_wr, bare.ram_wr, bare.ram_changed(0));
      end
    end
  endtask

  wire pins_sd_ok = (e_ctl + e_data + e_res + e_irq + e_cmd + e_rest + e_addr + e_setup + e_hold) == 0;
  reg [8*64-1:0] txt;
  reg [8*8-1:0]  fname;

  // ---- Play Cartridge and the bridge: the pins against what they have to carry ----
  reg [7:0] x3, x2, x1; reg [3:0] x0; reg xd3, xd2, xd1, x30, xd30, xpw; reg dd;
  integer bad, k, seed = 11;
  task shuffle; begin
    edb_ad_out = $random(seed); edb_ad_oe = $random(seed); edb_ahi_out = $random(seed); edb_ahi_oe = $random(seed);
    edb_cs_n = $random(seed); edb_rd_n = $random(seed); edb_wr_n = $random(seed); edb_cs2_n = $random(seed);
    bm_busy = ($random(seed) & 3) == 0; bm_a = $random(seed); bm_phi = $random(seed); bm_wr_n = $random(seed);
    bm_rd_n = $random(seed); bm_cs_n = $random(seed); bm_dout = $random(seed); bm_dout_en = $random(seed);
    cart_access = $random(seed); cart_wr = $random(seed); cart_stb = $random(seed); cart_phi = $random(seed);
    cart_cs_n = $random(seed); cart_a = $random(seed); cart_dout = $random(seed);
    rumbling = $random(seed);
  end endtask
  task compare; begin
    if (b3 !== x3 || d3 !== xd3 || b2 !== x2 || d2 !== xd2 || b1 !== x1 || d1 !== xd1 || b0 !== x0 || d0 !== 1'b1
        || p30 !== x30 || d30 !== xd30 || pwroff !== xpw || p31 !== 1'bz || d31 !== 1'b0) begin
      bad = bad + 1;
      if (bad < 4) $display("      A0-7 %b/%b (%b/%b) A8-15 %b/%b (%b/%b) D %b/%b (%b/%b) ctl %b (%b) pin30 %b/%b (%b/%b) pwroff %b (%b)",
                            b3, d3, x3, xd3, b2, d2, x2, xd2, b1, d1, x1, xd1, b0, x0, p30, d30, x30, xd30, pwroff, xpw);
    end
  end endtask

  initial begin
    repeat (4) @(negedge clk); reset = 0;

    // ---- a game from the SD card ----
    watch_sd = 1;
    for (fmode = 0; fmode < 3; fmode = fmode + 1) begin
      fname = (fmode == 0) ? "high" : (fmode == 1) ? "low" : "noise";

      start; repeat (20000) @(negedge clk);
      $sformat(txt, "%0s lines: no strobe, cartridge in reset", fname);
      report("game from the SD card, slot at rest", pins_sd_ok && n_low == 0, txt);

      start; rumbling = 1; repeat (6 * 85300) @(negedge clk); rumbling = 0;
      wait (!r_active); repeat (2000) @(negedge clk);
      $sformat(txt, "%0s lines: %0d commands to FF00/FF02, %0d clicks", fname, n_stb, clicks);
      report("game from the SD card rumbles", pins_sd_ok && n_stb >= 6 && clicks == n_stb, txt);

      // fast forward, slow motion, a game that switches its motor all the time
      start;
      for (k = 0; k < 4 * 85300; k = k + 1) begin
        @(negedge clk); if (($urandom(seed) % 50) == 0) rumbling = $urandom(seed);
      end
      rumbling = 0; wait (!r_active); repeat (2000) @(negedge clk);
      $sformat(txt, "%0s lines: %0d commands, %0d clicks", fname, n_stb, clicks);
      report("motor switched on and off at random", pins_sd_ok && n_stb >= 3 && clicks == n_stb, txt);

      // resets while a command is on its way: /WR may end early, never without its address
      start; hold_min = 1; keep_bit = 0;
      for (k = 0; k < 400; k = k + 1) begin
        rumbling = 1; repeat (1 + ($urandom(seed) % 30)) @(negedge clk);
        reset = 1; rumbling = $urandom(seed); repeat (1 + ($urandom(seed) % 3)) @(negedge clk); reset = 0;
        repeat ($urandom(seed) % 4) @(negedge clk);
      end
      rumbling = 0; wait (!r_active); repeat (200) @(negedge clk);
      hold_min = 8; keep_bit = 1;
      $sformat(txt, "%0s lines: %0d strobes, each with its address", fname, n_stb);
      report("resets in the middle of a command", pins_sd_ok && n_stb > 50, txt);
    end
    watch_sd = 0;

    // ---- Play Cartridge ----
    // a game with rumble on its own cartridge: the rumbler may run, the slot does not hear it
    physical = 1; fmode = 2; @(negedge clk);
    start; rumbling = 1; cart_phi = 1;
    repeat (3 * 85300) begin @(negedge clk); cart_a = {1'b0, 15'($urandom(seed))}; end
    rumbling = 0; wait (!r_active); @(negedge clk);
    $sformat(txt, "rumbler asked for /WR in %0d clocks, slot: %0d", r_low, n_low);
    report("Play Cartridge, game with rumble", n_low == 0 && r_low > 20 && pwroff === 1'b1 && c_res === 1'b1, txt);

    bad = 0;
    for (k = 0; k < 200000; k = k + 1) begin
      @(negedge clk); shuffle; #1;
      dd  = bm_busy ? bm_dout_en : (cart_access & cart_wr);
      x3  = bm_busy ? bm_a[7:0]  : cart_access ? cart_a[7:0] : 8'bzzzzzz0z;   xd3 = 1'b1;
      x2  = bm_busy ? bm_a[15:8] : cart_a[15:8];                              xd2 = 1'b1;
      x1  = !dd ? 8'hzz : bm_busy ? bm_dout : cart_dout;                      xd1 = dd;
      x0  = bm_busy ? {bm_phi, bm_wr_n, bm_rd_n, bm_cs_n}
                    : {cart_phi, cart_access ? ~(cart_wr & cart_stb) : 1'b1, cart_access ? ~(~cart_wr & cart_stb) : 1'b1,
                       cart_access ? cart_cs_n : 1'b1};
      x30 = 1'b0; xd30 = 1'b0; xpw = 1'b1;
      compare;
    end
    start;
    $sformat(txt, "%0d of 200000 random states differ", bad);
    report("Play Cartridge, bus master and game on the pins", bad == 0, txt);

    // ---- the tilt bridge has the slot ----
    physical = 0; edb_own = 1; bad = 0;
    for (k = 0; k < 50000; k = k + 1) begin
      @(negedge clk); shuffle; #1;
      x3  = edb_ad_oe  ? edb_ad_out[7:0]  : 8'hzz;  xd3 = edb_ad_oe;
      x2  = edb_ad_oe  ? edb_ad_out[15:8] : 8'hzz;  xd2 = edb_ad_oe;
      x1  = edb_ahi_oe ? edb_ahi_out      : 8'hzz;  xd1 = edb_ahi_oe;
      x0  = {1'b0, edb_wr_n, edb_rd_n, edb_cs_n};
      x30 = edb_cs2_n; xd30 = 1'b1; xpw = 1'b1;
      compare;
    end
    start;
    $sformat(txt, "%0d of 50000 random states differ", bad);
    report("tilt bridge, its bus on the pins and /RES its own", bad == 0, txt);

    if (errors == 0) $display("PASS"); else $display("FAIL: %0d", errors);
    $finish;
  end
endmodule
