// Unit test for mem_mirror: a model of the bridge's target command engine
// (edge triggered requests, "done" kept until the next command) answers
// "open file", "data slot write" and "data slot read"; the test reads the
// parameter struct the way the Pocket would.
`timescale 1ns/1ps
module tb;
  reg clk = 0; always #6.7 clk = ~clk;
  integer errors = 0, i, opens = 0, writes = 0, reads = 0, sent = 0;
  reg save = 0, load = 0; reg [31:0] addr = 0; reg brd = 0; wire [31:0] rd;
  wire finished, failed, load_sent, cmd_open, cmd_write, cmd_read; reg cmd_done = 0; reg [2:0] cmd_err = 0;
  wire [15:0] id; wire [31:0] baddr, len;
  reg [2:0] open_result = 1, open_result2 = 1, xfer_result = 0; reg answer = 1;
  integer open_n = 0;

  mem_mirror #(.PATH0(1 ? "/Saves/gbc/common/" : "/Saves/gb/common/"), .PATH1("/Saves/gbc/florianalber.GBCPlus/"),
               .TIMEOUT_BITS(12)) dut (.clk(clk),
    .save(save), .save_bytes(19'd181040), .load(load), .load_bytes(19'd82736),
    .title("POKEMON YEL"), .checksum(16'h1A2B),
    .finished(finished), .failed(failed), .load_sent(load_sent), .bridge_addr(addr), .bridge_rd(brd), .bridge_rd_data(rd),
    .cmd_open(cmd_open), .cmd_write(cmd_write), .cmd_read(cmd_read), .cmd_done(cmd_done), .cmd_err(cmd_err),
    .cmd_id(id), .cmd_bridgeaddr(baddr), .cmd_length(len));

  always @(posedge clk) if (load_sent) sent = sent + 1;

  // bridge model
  reg open_1 = 0, write_1 = 0, read_1 = 0;
  always @(posedge clk) begin
    open_1 <= cmd_open; write_1 <= cmd_write; read_1 <= cmd_read;
    if (cmd_open & ~open_1) begin
      opens = opens + 1; open_n = open_n + 1;
      repeat (3) @(posedge clk); cmd_done <= 0;
      if (answer) begin repeat (200) @(posedge clk); cmd_err <= (open_n == 1) ? open_result : open_result2; cmd_done <= 1; end
    end
    if (cmd_write & ~write_1) begin
      writes = writes + 1;
      repeat (3) @(posedge clk); cmd_done <= 0;
      if (answer) begin repeat (500) @(posedge clk); cmd_err <= xfer_result; cmd_done <= 1; end
    end
    if (cmd_read & ~read_1) begin
      reads = reads + 1;
      repeat (3) @(posedge clk); cmd_done <= 0;
      if (answer) begin repeat (500) @(posedge clk); cmd_err <= xfer_result; cmd_done <= 1; end
    end
  end

  task rdw(input [31:0] a); begin addr = a; @(negedge clk); brd = 1; @(negedge clk); brd = 0; end endtask
  task check(input reg ok, input [511:0] what);
    begin if (!ok) begin errors = errors + 1; $display("FAIL: %0s", what); end else $display("ok:   %0s", what); end
  endtask

  reg [8*64-1:0] name, want;
  task getname(input integer n);
    begin
      name = 0;
      for (i = 0; i < n; i = i + 1) begin
        rdw(32'h60000000 + (i & ~3)); name[8*(n-1-i) +: 8] = rd[8*(3-(i & 3)) +: 8];
      end
      rdw(32'h60000000 + n); if (rd[8*(3-(n & 3)) +: 8] !== 8'd0) begin errors = errors + 1; $display("FAIL: not terminated"); end
    end
  endtask
  task run_save; begin open_n = 0; save = 1; wait (finished); @(posedge clk); end endtask
  task run_load; begin open_n = 0; load = 1; wait (finished); @(posedge clk); end endtask
  task stop; begin save = 0; load = 0; wait (!finished); repeat (4) @(posedge clk); end endtask

  initial begin
    repeat (5) @(posedge clk);
    getname(40);
    want = "/Saves/gbc/common/m_POKEMON_YEL_1A2B.sta";
    check(name === want, "path of the Memory file (first folder)");
    $display("      %0s", name[8*40-1:0]);
    rdw(32'h60000100); check(rd === 32'd3, "save: create and resize");
    rdw(32'h60000104); check(rd === 32'd181040, "save: file size");

    // save, first folder accepted
    run_save;
    check(opens == 1 && writes == 1 && !failed, "save: open (created), then one write");
    check(id === 16'd21 && baddr === 32'h50000000 && len === 32'd181040, "save: write parameters");
    stop;

    // save, first folder refused (malformed path): the second one is tried
    opens = 0; writes = 0; open_result = 4; open_result2 = 0;
    open_n = 0; save = 1;
    wait (opens == 2); repeat (5) @(posedge clk);
    getname(54);
    want = "/Saves/gbc/florianalber.GBCPlus/m_POKEMON_YEL_1A2B.sta";
    check(name === want, "path in the second folder");
    $display("      %0s", name[8*54-1:0]);
    wait (finished); @(posedge clk);
    check(opens == 2 && writes == 1 && !failed, "save: second folder after a refused first");
    stop;

    // both refused: no write, failed
    opens = 0; writes = 0; open_result = 4; open_result2 = 3;
    run_save;
    check(opens == 2 && writes == 0 && failed, "save: both folders refused");
    stop;

    // load: open without create, then read into the savestate address
    opens = 0; reads = 0; sent = 0; open_result = 0; open_result2 = 0;
    load = 1; wait (opens == 1); repeat (5) @(posedge clk);
    rdw(32'h60000100); check(rd === 32'd0, "load: no create, no resize");
    wait (finished); @(posedge clk);
    check(opens == 1 && reads == 1 && !failed && sent == 1, "load: open, one read, data sent");
    check(id === 16'd21 && baddr === 32'h40000000 && len === 32'hFFFFFFFF, "load: read parameters");
    stop;

    // load, no file anywhere: nothing is read
    opens = 0; reads = 0; sent = 0; open_result = 3; open_result2 = 3;
    run_load;
    check(opens == 2 && reads == 0 && failed && sent == 0, "load: no file, nothing read");
    stop;

    // no answer from the Pocket: gives up
    open_result = 0; answer = 0; opens = 0;
    run_save;
    check(failed, "timeout");
    stop;

    if (errors == 0) $display("PASS"); else $display("FAILED (%0d)", errors);
    $finish;
  end
endmodule
