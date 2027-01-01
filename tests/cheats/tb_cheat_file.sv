// Test of src/gb/cheat_file.sv with the core's own command engine (core_bridge_cmd.v) and the
// parser. The testbench is the Pocket: it polls the target command register, writes the name of
// the game file into the core, reads the path back over the bridge and sends the file.
`timescale 1ns / 1ps

module mf_datatable (input [9:0] address_a, address_b, input clock_a, clock_b,
                     input [31:0] data_a, data_b, input wren_a, wren_b, output [31:0] q_a, q_b);
  assign q_a = 0;
  assign q_b = 0;
endmodule

module synch_3 (input i, output reg o, input clk);
  always @(posedge clk) o <= i;
endmodule

module tb_cheat_file;
  reg clk = 0;
  always #6.7 clk = ~clk;

  reg  [31:0] addr = 0, wdata = 0;
  reg         rd = 0, wr = 0;
  wire [31:0] cmd_q, st_q;
  wire [31:0] rdata = (addr[31:24] == 8'h68) ? st_q : cmd_q;

  reg         start = 0;
  wire        finished, found, opened, active, getfile, open, read, done;
  wire [2:0]  err;
  wire [15:0] id;
  wire [31:0] baddr, len;

  core_bridge_cmd bridge (
    .clk(clk), .bridge_endian_little(1'b0), .bridge_addr(addr), .bridge_rd(rd), .bridge_rd_data(cmd_q),
    .bridge_wr(wr), .bridge_wr_data(wdata),
    .status_boot_done(1'b1), .status_setup_done(1'b0), .status_running(1'b1),
    .dataslot_requestread_ack(1'b1), .dataslot_requestread_ok(1'b1),
    .dataslot_requestwrite_ack(1'b1), .dataslot_requestwrite_ok(1'b1),
    .savestate_supported(1'b0), .savestate_addr(0), .savestate_size(0), .savestate_maxloadsize(0),
    .savestate_start_ack(1'b0), .savestate_start_busy(1'b0), .savestate_start_ok(1'b0), .savestate_start_err(1'b0),
    .savestate_load_ack(1'b0), .savestate_load_busy(1'b0), .savestate_load_ok(1'b0), .savestate_load_err(1'b0),
    .target_dataslot_read(read), .target_dataslot_write(1'b0), .target_dataslot_getfile(getfile),
    .target_dataslot_openfile(open), .target_dataslot_done(done), .target_dataslot_err(err),
    .target_dataslot_id(id), .target_dataslot_slotoffset(0), .target_dataslot_bridgeaddr(baddr),
    .target_dataslot_length(len), .target_buffer_param_struct(32'h68000000),
    .target_buffer_resp_struct(32'h68000000), .datatable_addr(10'd0), .datatable_wren(1'b0), .datatable_data(0));

  // padded like in core_top, where ?: picks between two strings of different length
  cheat_file #(.PREFIX(0 ? "/Assets/cheats/common/gbc/" : "/Assets/cheats/common/gb/"), .TIMEOUT_BITS(18)) dut (
    .clk(clk), .start(start), .finished(finished), .found(found), .opened(opened), .active(active),
    .bridge_addr(addr), .bridge_wr(wr), .bridge_wr_data(wdata), .bridge_rd(rd), .bridge_rd_data(st_q),
    .cmd_getfile(getfile), .cmd_open(open), .cmd_read(read), .cmd_done(done), .cmd_err(err),
    .cmd_id(id), .cmd_bridgeaddr(baddr), .cmd_length(len));

  // the parser at 0x7xxxxxxx, first byte in bits 31:24
  reg          pwr = 0, preset = 1;
  reg  [7:0]   pdata = 0;
  wire [31:0]  mask;
  wire [5:0]   codes;
  cheat_loader parser (.clk(clk), .reset(preset), .wr(pwr), .data(pdata), .need_enable(1'b1), .enable_mask(mask), .code_count(codes));

  integer fails = 0, gets = 0, opens = 0, reads = 0, i, ends = 0, openeds = 0;
  always @(posedge clk) if (finished) ends = ends + 1;
  // must come before the data: it clears the codes of a file next to the game
  always @(posedge clk) if (opened) begin openeds = openeds + 1; if (reads != 0) begin $display("FAIL opened after the read"); fails = fails + 1; end end

  task check(input ok, input [8*70-1:0] what);
    if (ok) $display("ok   %0s", what);
    else begin $display("FAIL %0s", what); fails = fails + 1; end
  endtask

  task bw(input [31:0] a, input [31:0] d);
    begin @(negedge clk); addr = a; wdata = d; wr = 1; @(negedge clk); wr = 0; repeat (6) @(negedge clk); end
  endtask
  // the Pocket takes the word some clocks after the strobe, with the next address already set
  reg [31:0] got;
  task br(input [31:0] a);
    begin @(negedge clk); addr = a; rd = 1; @(negedge clk); rd = 0; repeat (4) @(negedge clk); got = rdata; end
  endtask

  // the SD card
  reg [8*256-1:0] game, want;       // strings, right aligned
  reg             exists = 1;
  reg             answer = 1;
  reg [8*96-1:0]  file = "cheat0_code = \"010CAAC6\"\ncheat0_enable = false\ncheat1_code = \"0101A0C6\"\ncheat1_enable = true\n";
  reg [7:0]       path [0:255];
  reg [31:0]      cmd, p0, p1, p2, p3;
  integer         glen;

  function automatic integer slen(input [8*256-1:0] s);
    for (slen = 0; slen < 256 && s[8*slen +: 8] != 0; slen = slen + 1);
  endfunction
  function automatic [7:0] sbyte(input [8*256-1:0] s, input integer n, input integer k);
    sbyte = (k < n) ? s[8*(n-1-k) +: 8] : 8'h00;
  endfunction

  reg path_ok;
  integer wlen;
  task pocket;     // answers one command, if there is one
    begin
      br(32'hF8001000); cmd = got;
      if (cmd[31:16] == 16'h636D && answer) begin
        bw(32'hF8001000, {16'h6275, cmd[15:0]});
        br(32'hF8001020); p0 = got;
        br(32'hF8001024); p1 = got;
        br(32'hF8001028); p2 = got;
        br(32'hF800102C); p3 = got;
        case (cmd[15:0])
          16'h0190: begin
            gets = gets + 1;
            if (p0 !== 1 || p1 !== 32'h68000000) begin $display("FAIL get filename parameters"); fails = fails + 1; end
            glen = slen(game);
            for (i = 0; i < 256; i = i + 4)
              bw(p1 + i, {sbyte(game, glen, i), sbyte(game, glen, i+1), sbyte(game, glen, i+2), sbyte(game, glen, i+3)});
            bw(32'hF8001000, 32'h6F6B0000);
          end
          16'h0192: begin
            opens = opens + 1;
            if (p0 !== 22) begin $display("FAIL open slot"); fails = fails + 1; end
            path_ok = 1; wlen = slen(want);
            for (i = 0; i < 256; i = i + 4) begin
              br(p1 + i);
              if (got !== {sbyte(want, wlen, i), sbyte(want, wlen, i+1), sbyte(want, wlen, i+2), sbyte(want, wlen, i+3)}) path_ok = 0;
              if (!path_ok && i < 64) $write("%s", got);
            end
            br(p1 + 256); if (got !== 0) path_ok = 0;
            br(p1 + 260); if (got !== 0) path_ok = 0;
            bw(32'hF8001000, exists ? 32'h6F6B0000 : 32'h6F6B0003);
          end
          16'h0180: begin
            reads = reads + 1;
            if (p0 !== 22 || p1 !== 0 || p2 !== 32'h70000000 || p3 !== 32'hFFFFFFFF) begin $display("FAIL read parameters"); fails = fails + 1; end
            for (i = slen(file) - 1; i >= 0; i = i - 1) begin
              @(negedge clk); pdata = file[8*i +: 8]; pwr = 1; @(negedge clk); pwr = 0; repeat (3) @(negedge clk);
            end
            bw(32'hF8001000, 32'h6F6B0000);
          end
          default: begin $display("FAIL command %h", cmd); fails = fails + 1; end
        endcase
      end
    end
  endtask

  task go(input [8*256-1:0] g, input [8*256-1:0] w);
    begin
      game = g; want = w; gets = 0; opens = 0; reads = 0; ends = 0; openeds = 0; path_ok = 0;
      preset = 1; repeat (3) @(negedge clk); preset = 0;
      start = 1; wait (active); @(negedge clk); start = 0;
      while (active) pocket;
      repeat (5) @(negedge clk);
    end
  endtask

  // registers without a start value in core_bridge_cmd.v; the chip starts them at 0
  initial begin bridge.tstate = 0; bridge.hstate = 0; bridge.host_cmd_start = 0; bridge.target_0 = 0; end

  reg [8*256-1:0] longname;
  reg [7:0]       letter;
  initial begin
    repeat (10) @(negedge clk);

    go("/Assets/gb/common/Zelda (USA).gb", "/Assets/cheats/common/gb/Zelda (USA).cht");
    check(path_ok, "path of the cheat file, then zeros");
    check(gets == 1 && opens == 1 && reads == 1 && openeds == 1 && found && ends == 1, "name, open, read, once each");
    check(mask == 32'd1 && codes == 1, "the parser holds the cheat that is on");

    go("/Assets/gb/common/A.B/Dr. Mario (World) (Rev 1).gb", "/Assets/cheats/common/gb/Dr. Mario (World) (Rev 1).cht");
    check(path_ok && found, "folders with a dot, name with a dot");
    go("/Assets/gb/common/v1.0/Tetris", "/Assets/cheats/common/gb/Tetris.cht");
    check(path_ok && found, "name without an extension");
    go("X.gb", "/Assets/cheats/common/gb/X.cht");
    check(path_ok && found, "no folder, shorter than the one before");

    exists = 0;
    go("/Assets/gb/common/Tetris (World).gb", "/Assets/cheats/common/gb/Tetris (World).cht");
    check(path_ok && opens == 1 && reads == 0 && openeds == 0 && !found && ends == 1, "no cheat file: nothing is read, nothing cleared");
    exists = 1;

    // 25 characters of prefix, 4 of ".cht" and the zero leave 226 for the name
    longname = 0;
    for (i = 0; i < 226; i = i + 1) begin
      letter = 8'h61 + (i % 26);
      longname = {longname[8*255-1:0], letter};
    end
    go({longname[8*253-1:0], ".gb"}, ({224'd0, longname} << 32) | ".cht" | ({"/Assets/cheats/common/gb/"} << 8*230));
    check(path_ok && found, "longest name that fits");
    go({longname[8*252-1:0], "x.gb"}, 0);
    check(opens == 0 && !found && ends == 1, "one more: not opened");
    go("", 0);
    check(opens == 0 && !found && ends == 1, "no name: not opened");

    // no answer: gives up, and works again afterwards
    answer = 0;
    game = "/Assets/gb/common/A.gb"; ends = 0;
    start = 1; wait (active); @(negedge clk); start = 0;
    while (active) pocket;
    repeat (5) @(negedge clk);
    check(!found && ends == 1, "no answer from the Pocket: gives up");
    answer = 1; pocket;             // the late answer
    go("/Assets/gb/common/Zelda (USA).gb", "/Assets/cheats/common/gb/Zelda (USA).cht");
    check(path_ok && found, "the next game works again");

    check(!dut.path_read_early, "the path was never read in the clock after a write");

    if (fails == 0) $display("\nCHEAT FILE: all checks passed");
    else begin $display("\nCHEAT FILE: %0d FAILURES", fails); $fatal(1); end
    $finish;
  end
endmodule
