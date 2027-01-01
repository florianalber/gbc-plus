`timescale 1ns/1ps
// The work RAM of the Game Boy core (ram_part.sv: 8 KiB built, 32 KiB of addresses) against the
// 32 KiB RAM it replaces. Both get the same accesses: the Game Boy on port A, and on port B the
// savestate engine (gb_savestates.vhd: every address in turn, the data one clock later) and a
// cheat. The savestates read must be the same byte for byte, and a loaded savestate must bring
// back the 8 KiB, also one whose upper 24 KiB are not zeros.
module tb_ram_part;
  reg clk_a = 0, clk_b = 0;
  always #119.2 clk_a = ~clk_a;      // 4.19 MHz, the Game Boy
  always #14.901 clk_b = ~clk_b;     // 33.55 MHz, savestates

  reg  [14:0] aa = 0, ab = 0;
  reg   [7:0] da = 0, db = 0;
  reg         wa = 0, wb = 0;
  wire  [7:0] qa_new, qb_new, qa_old, qb_old;

  ram_part #(15, 13) dut (.clock_a(clk_a), .address_a(aa), .data_a(da), .wren_a(wa), .q_a(qa_new),
                          .clock_b(clk_b), .address_b(ab), .data_b(db), .wren_b(wb), .q_b(qb_new));
  ram_part #(15, 15) old (.clock_a(clk_a), .address_a(aa), .data_a(da), .wren_a(wa), .q_a(qa_old),
                          .clock_b(clk_b), .address_b(ab), .data_b(db), .wren_b(wb), .q_b(qb_old));

  integer errors = 0, i, seed = 32'h5eed0001;
  reg [7:0] game [0:8191];           // what the game wrote
  reg [7:0] state_new [0:32767], state_old [0:32767], foreign [0:32767];

  task check(input ok, input [8*48-1:0] what, input integer at);
    if (!ok) begin
      errors = errors + 1;
      if (errors <= 10) $display("FAIL %0s at %0d", what, at);
    end
  endtask

  // the Game Boy writes its 8 KiB (bank 0 at 0x0000, bank 1 at 0x1000)
  task game_fill;
    begin
      for (i = 0; i < 8192; i = i + 1) begin
        game[i] = $random(seed);
        @(negedge clk_a); aa = i; da = game[i]; wa = 1;
      end
      @(negedge clk_a); wa = 0;
    end
  endtask
  task game_check(input [8*48-1:0] what);
    begin
      for (i = 0; i < 8192; i = i + 1) begin
        @(negedge clk_a); aa = i;
        @(negedge clk_a);
        check(qa_new === game[i], what, i);
        check(qa_old === game[i], "reference RAM", i);
      end
    end
  endtask
  // Port B is driven as by registers of clk_b: it changes just after the edge and is read at one.
  // gb_savestates, SAVEMEMORY_*: the byte of address n is taken at the edge after the RAM took n,
  // when the port already shows n + 1.
  task state_save;
    begin
      @(posedge clk_b); #1 ab = 0; wb = 0;
      @(posedge clk_b); #1 ab = 1;
      for (i = 0; i < 32768; i = i + 1) begin
        @(posedge clk_b);
        state_new[i] = qb_new; state_old[i] = qb_old;
        #1 ab = i + 2;
      end
      @(posedge clk_b); #1 ab = 0;
    end
  endtask
  // gb_savestates, LOADMEMORY_WRITE: address, data and write enable together, one byte a clock
  task state_load(input integer which);
    begin
      for (i = 0; i < 32768; i = i + 1) begin
        @(posedge clk_b); #1 ab = i; db = which ? foreign[i] : state_old[i]; wb = 1;
      end
      @(posedge clk_b); #1 wb = 0; ab = 0;
    end
  endtask

  initial begin
    // 1. play, then save: the same file as before, zeros above 8 KiB
    game_fill;
    state_save;
    for (i = 0; i < 32768; i = i + 1) begin
      check(state_new[i] === state_old[i], "savestate differs from the 32 KiB RAM", i);
      check(state_new[i] === (i < 8192 ? game[i] : 8'd0), "savestate content", i);
    end

    // 2. play on, then load that savestate: the 8 KiB are back
    for (i = 0; i < 8192; i = i + 1) begin
      @(negedge clk_a); aa = i; da = ~game[i]; wa = 1;
    end
    @(negedge clk_a); wa = 0;
    state_load(0);
    game_check("RAM after loading its savestate");

    // 3. a savestate with other bytes above 8 KiB does not overwrite the 8 KiB
    for (i = 0; i < 32768; i = i + 1) foreign[i] = $random(seed);
    for (i = 0; i < 8192; i = i + 1) game[i] = foreign[i];
    state_load(1);
    for (i = 0; i < 8192; i = i + 1) begin
      @(negedge clk_a); aa = i;
      @(negedge clk_a);
      check(qa_new === game[i], "RAM after a savestate with a full upper part", i);
    end
    state_save;
    for (i = 0; i < 32768; i = i + 1)
      check(state_new[i] === (i < 8192 ? game[i] : 8'd0), "savestate after that load", i);

    // 4. a cheat pokes below 8 KiB through port B and the game reads it
    @(posedge clk_b); #1 ab = 15'h1234; db = 8'hA5; wb = 1;
    @(posedge clk_b); #1 wb = 0; ab = 0;
    game[15'h1234] = 8'hA5;
    @(negedge clk_a); aa = 15'h1234;
    @(negedge clk_a);
    check(qa_new === 8'hA5, "poke through port B", 15'h1234);

    // 5. single reads around the border: the byte belongs to the address of the clock before
    @(posedge clk_b); #1 ab = 15'h1FFF;
    @(posedge clk_b); #1 ab = 15'h2000;
    @(posedge clk_b); check(qb_new === game[15'h1FFF], "read below the border", 0); #1 ab = 15'h0000;
    @(posedge clk_b); check(qb_new === 8'd0,            "read above the border", 0);
    @(posedge clk_b); check(qb_new === game[0],          "read after the border", 0);

    if (errors == 0) $display("PASS work RAM of the Game Boy core: savestates as with 32 KiB, 8 KiB built");
    else             $display("FAILED %0d checks", errors);
    $finish;
  end
endmodule
