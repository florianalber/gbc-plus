// Unit test for cart_backup: a model of the bridge's target command engine
// (edge triggered requests, "done" kept until the next command) answers
// "open file" and "data slot write"; the test reads the parameter struct the
// way the Pocket would and checks the file name, flags and size.
`timescale 1ns/1ps
module tb;
  reg clk = 0; always #6.7 clk = ~clk;
  integer errors = 0, i, opens = 0, writes = 0;
  reg start = 0; reg [31:0] addr = 0; reg brd = 0; wire [31:0] rd;
  wire finished, failed, cmd_open, cmd_write; reg cmd_done = 0; reg [2:0] cmd_err = 0;
  wire [15:0] id; wire [31:0] baddr, len;
  reg [2:0] open_result = 1, write_result = 0; reg answer = 1;

  cart_backup #(.PREFIX(1 ? "/Saves/gb/florianalber.GBPlus/" : "/Saves/gbc/florianalber.GBCPlus/"), .TIMEOUT_BITS(12)) dut (.clk(clk), .start(start),
    .title("POKEMON YEL"), .checksum(16'h1A2B), .ring(3'd3), .long_ring(3'd6), .bytes(18'd32768),
    .finished(finished), .failed(failed), .bridge_addr(addr), .bridge_rd(brd), .bridge_rd_data(rd),
    .cmd_open(cmd_open), .cmd_write(cmd_write), .cmd_done(cmd_done), .cmd_err(cmd_err),
    .cmd_id(id), .cmd_bridgeaddr(baddr), .cmd_length(len));

  // bridge model
  reg open_1 = 0, write_1 = 0;
  always @(posedge clk) begin
    open_1 <= cmd_open; write_1 <= cmd_write;
    if (cmd_open & ~open_1) begin
      opens = opens + 1;
      repeat (3) @(posedge clk); cmd_done <= 0;
      if (answer) begin repeat (200) @(posedge clk); cmd_err <= open_result; cmd_done <= 1; end
    end
    if (cmd_write & ~write_1) begin
      writes = writes + 1;
      repeat (3) @(posedge clk); cmd_done <= 0;
      if (answer) begin repeat (500) @(posedge clk); cmd_err <= write_result; cmd_done <= 1; end
    end
  end

  task rdw(input [31:0] a); begin addr = a; @(negedge clk); brd = 1; @(negedge clk); brd = 0; end endtask
  task check(input reg ok, input [511:0] what);
    begin if (!ok) begin errors = errors + 1; $display("FAIL: %0s", what); end else $display("ok:   %0s", what); end
  endtask

  reg [8*52-1:0] name; reg [8*52-1:0] want;
  // what the Pocket sees as the file name at each "open file"
  reg [8*56-1:0] seen [0:1];
  integer j, n0;
  reg open_n = 0;
  always @(negedge clk) begin   // sampled: cmd_open has zero-time glitches in simulation
    if (cmd_open & ~open_n) begin
      n0 = opens;
      for (j = 0; j < 56; j = j + 4) begin rdw(32'h30000000 + j); seen[n0 & 1][8*(52-j) +: 32] = rd; end
    end
    open_n = cmd_open;
  end
  task run; begin start = 1; wait (finished); @(posedge clk); end endtask
  task stop; begin start = 0; wait (!finished); repeat (4) @(posedge clk); end endtask

  initial begin
    want = "/Saves/gb/florianalber.GBPlus/POKEMON_YEL_1A2B_3.sav";
    repeat (5) @(posedge clk);
    for (i = 0; i < 52; i = i + 1) begin
      rdw(32'h30000000 + (i & ~3)); name[8*(51-i) +: 8] = rd[8*(3-(i & 3)) +: 8];
    end
    check(name === want, "path of the backup file");
    $display("      %0s", name);
    rdw(32'h30000000 + 52); check(rd[31:24] === 8'd0, "path is zero terminated");
    rdw(32'h30000100); check(rd === 32'd3, "flags: create and resize");
    rdw(32'h30000104); check(rd === 32'd32768, "file size");

    run;
    check(opens == 2 && writes == 2 && !failed, "two files: open (created) and write, each");
    check(seen[0] === {want, 32'd0}, "the first is the short lived backup");
    check(seen[1] === {"/Saves/gb/florianalber.GBPlus/POKEMON_YEL_1A2B_L6.sav", 24'd0}, "the second is the long lived one");
    check(id === 16'd20 && baddr === 32'h20000000 && len === 32'd32768, "write parameters");
    stop;

    // the stale "done" of the previous command must not end the next one early
    run;
    check(opens == 4 && writes == 4 && !failed, "second run waits for its own answers");
    stop;

    open_result = 3;
    run;
    check(failed && opens == 5 && writes == 4, "open fails: no write, reported as failed");
    stop;

    open_result = 0; write_result = 5;
    run;
    check(failed && opens == 6 && writes == 5, "write error is reported, no second file");
    stop;

    write_result = 0;
    run;
    check(!failed && opens == 8 && seen[0] === {want, 32'd0}, "after a failure it starts with the short lived one again");
    stop;

    start = 1; wait (writes == 7 + 1 && cmd_write); start = 0;   // Play Cartridge ends during the first write
    repeat (2000) @(posedge clk);
    check(opens == 9 && writes == 8 && !finished, "given up in the middle: no second file, ready again");

    answer = 0;
    run;
    check(failed, "no answer from the Pocket: gives up after the timeout");
    if (errors == 0) $display("PASS"); else $display("FAILED (%0d)", errors);
    $finish;
  end
  initial begin #50000000 $display("FAILED (timeout)"); $finish; end
endmodule
