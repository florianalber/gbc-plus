// SPDX-License-Identifier: GPL-3.0-or-later
// Testbench for src/gb/cheat_poker.sv together with CODES: a GameShark code in work RAM
// is written once per frame (vblank rise), a code that names a work RAM bank only while
// that bank is mapped, nothing while the savestate engine holds the port, and a Game Genie
// code never reaches the poker.
`timescale 1ns / 1ps
module tb_poker;
  reg clk = 0; always #5 clk = ~clk;
  reg reset = 1, vblank = 0, blocked = 0;
  reg [128:0] code = 0;
  reg [31:0] mask = 32'hFFFFFFFF;
  reg [2:0] wram_bank = 3'd2;
  wire [4:0] scan_index; wire [15:0] scan_addr; wire [7:0] scan_data; wire scan_poke, scan_bankq; wire [3:0] scan_bank;
  wire ovr; wire [7:0] gdata; wire avail; wire [5:0] cnt;
  wire poke_wr; wire [15:0] poke_addr; wire [7:0] poke_data;
  CODES #(.MAX_CODES(32)) codes (.clk(clk), .reset(reset), .enable(1'b1), .available(avail),
    .addr_in(16'h0000), .data_in(8'h00), .code(code), .enable_mask(mask), .genie_ovr(ovr), .genie_data(gdata),
    .scan_index(scan_index), .scan_addr(scan_addr), .scan_data(scan_data), .scan_poke(scan_poke),
    .scan_bank(scan_bank), .scan_bank_qual(scan_bankq), .entry_count(cnt));
  cheat_poker #(.MAX_CODES(32), .INDEX_W(5)) poker (.clk(clk), .reset(reset), .enable(1'b1), .vblank(vblank),
    .blocked(blocked), .scan_index(scan_index), .scan_addr(scan_addr), .scan_data(scan_data), .scan_poke(scan_poke),
    .scan_bank(scan_bank), .scan_bank_qual(scan_bankq), .wram_bank(wram_bank),
    .poke_wr(poke_wr), .poke_addr(poke_addr), .poke_data(poke_data));

  integer writes; reg [15:0] last_addr; reg [7:0] last_data; integer fails = 0;
  always @(posedge clk) if (poke_wr) begin writes = writes + 1; last_addr = poke_addr; last_data = poke_data; end

  // {strobe, bankq, bank, poke, group, usecmp, addr, compare, data}
  task add(input bankq, input [3:0] bank, input poke, input [4:0] grp, input [15:0] a, input [7:0] d);
    begin
      code = 0;
      code[107] = bankq; code[106:103] = bank; code[102] = poke; code[101:97] = grp;
      code[79:64] = a; code[7:0] = d;
      @(posedge clk); code[128] = 1; @(posedge clk); @(posedge clk); code[128] = 0; @(posedge clk);
    end
  endtask
  task frame; begin writes = 0; vblank = 1; repeat (200) @(posedge clk); vblank = 0; repeat (5) @(posedge clk); end endtask
  task check(input c, input [511:0] what); begin if (c) $display("ok   %0s", what); else begin $display("FAIL %0s", what); fails = fails + 1; end end endtask

  initial begin
    repeat (3) @(posedge clk); reset = 0; @(posedge clk);
    add(0, 0, 1, 0, 16'hC6AA, 8'h0C);          // GameShark 010CAAC6
    frame; check(writes == 1 && last_addr == 16'hC6AA && last_data == 8'h0C, "GameShark code written at vblank");
    frame; check(writes == 1, "written again next frame");
    add(1, 4'd3, 1, 1, 16'hD010, 8'h63);       // names WRAM bank 3, SVBK is 2
    frame; check(writes == 1, "bank-qualified code skipped while another bank is mapped");
    wram_bank = 3'd3;
    frame; check(writes == 2 && last_addr == 16'hD010, "bank-qualified code written while its bank is mapped");
    add(0, 0, 0, 2, 16'h4123, 8'hAA);          // Game Genie: read override, never poked
    frame; check(writes == 2, "Game Genie code is not poked");
    mask = 32'h0;
    frame; check(writes == 0, "nothing written with every cheat off");
    mask = 32'hFFFFFFFF; blocked = 1;
    frame; check(writes == 0, "nothing written while the savestate engine owns the port");
    blocked = 0;
    if (fails == 0) $display("\nPOKER: all checks passed"); else begin $display("\nPOKER: %0d failures", fails); $fatal(1); end
    $finish;
  end
endmodule
