// Memories of a physical cartridge on the SD card.
//
// SPDX-License-Identifier: GPL-3.0-or-later
//
// The Pocket keeps a Memory made during Play Cartridge only until the core is
// closed (there is no ROM file to file it under). So the core keeps the last
// one itself: rewind_ctrl copies the save for the Pocket into PSRAM, and this
// module asks the Pocket to write that copy into a file, with the APF target
// commands "open file" (0x0192) and "data slot write" (0x0184). The menu entry
// "Load Last Memory" reads the file back with "data slot read" (0x0180) into
// the savestate address, where it arrives like a Memory the Pocket loads.
//
// The file is m_<title, 11 characters>_<header checksum>.sta, in the first of
// the folders PATH0, PATH1 that the Pocket accepts.
//
// Everything here runs on clk_74a, like the bridge.

`default_nettype none

module mem_mirror #(
    parameter         PATH0    = "/Saves/gbc/common/",
    parameter         PATH1    = "/Saves/gbc/florianalber.GBCPlus/",
    parameter [15:0]  SLOT_ID  = 16'd21,
    parameter [31:0]  DATA_ADDR = 32'h50000000,  // the copy in PSRAM, read by the Pocket
    parameter [31:0]  LOAD_ADDR = 32'h40000000,  // the savestate address
    parameter integer TIMEOUT_BITS = 29
) (
    input  wire        clk,

    input  wire        save,          // level: a copy waits in PSRAM
    input  wire [18:0] save_bytes,
    input  wire        load,          // level: the menu asked for the last Memory
    input  wire [18:0] load_bytes,
    input  wire [87:0] title,
    input  wire [15:0] checksum,
    output reg         finished = 0,  // stays high until save and load are low
    output reg         failed = 0,
    output reg         load_sent = 0, // a load's data went to the savestate address (pulse)
    // what the last attempt did, for a test build: [0] save, [1] load, [4:2] result of the first
    // open, [5] second folder tried, [8:6] its result, [9] write/read asked, [12:10] its result,
    // [13] no answer, [14] done
    output reg  [14:0] diag = 0,

    // parameter struct for "open file", read by the Pocket
    input  wire [31:0] bridge_addr,
    input  wire        bridge_rd,
    output reg  [31:0] bridge_rd_data = 32'd0,

    // target commands
    output reg         cmd_open = 0,
    output reg         cmd_write = 0,
    output reg         cmd_read = 0,
    input  wire        cmd_done,
    input  wire [2:0]  cmd_err,
    output wire [15:0] cmd_id,
    output wire [31:0] cmd_bridgeaddr,
    output wire [31:0] cmd_length
);

  // a parameter may come padded with leading zero bytes (a ?: of two strings of different length)
  function automatic integer str_len(input [8*64-1:0] str, input integer n);
    integer j;
    begin
      str_len = n;
      for (j = n - 1; j >= 0 && str[8*j +: 8] == 8'h00; j = j - 1) str_len = j;
    end
  endfunction
  localparam integer N0 = $bits(PATH0) / 8;
  localparam integer N1 = $bits(PATH1) / 8;
  localparam [8*64-1:0] P0 = PATH0;
  localparam [8*64-1:0] P1 = PATH1;
  localparam integer L0 = str_len(P0, N0);
  localparam integer L1 = str_len(P1, N1);

  function automatic [7:0] clean(input [7:0] c);
    clean = ((c >= "A" && c <= "Z") || (c >= "a" && c <= "z") || (c >= "0" && c <= "9")) ? c : "_";
  endfunction
  function automatic [7:0] hex(input [3:0] n);
    hex = (n < 10) ? (8'h30 + n) : (8'h41 + n - 8'd10);
  endfunction

  reg path = 0;   // which folder is being tried

  function automatic [7:0] path_byte(input integer i);
    integer k, plen;
    begin
      plen = path ? L1 : L0;
      k = i - plen;
      if (i < plen)        path_byte = path ? P1[8*(L1-1-i) +: 8] : P0[8*(L0-1-i) +: 8];
      else if (k == 0)     path_byte = "m";
      else if (k == 1)     path_byte = "_";
      else if (k < 13)     path_byte = clean(title[8*(12-k) +: 8]);
      else if (k == 13)    path_byte = "_";
      else if (k < 18)     path_byte = hex(checksum[4*(17-k) +: 4]);
      else if (k == 18)    path_byte = ".";
      else if (k == 19)    path_byte = "s";
      else if (k == 20)    path_byte = "t";
      else if (k == 21)    path_byte = "a";
      else                 path_byte = 8'h00;
    end
  endfunction

  reg is_load = 0;

  // 256 bytes of path (first byte in bits 31:24), then flags and size as plain words
  wire [6:0] widx = bridge_addr[8:2];
  reg [31:0] word;
  integer b;
  always @* begin
    word = 32'd0;
    if (widx == 7'd64)      word = is_load ? 32'd0 : 32'd3;          // save: create, resize
    else if (widx == 7'd65) word = is_load ? 32'd0 : {13'd0, save_bytes};
    else if (widx < 7'd64)
      for (b = 0; b < 4; b = b + 1)
        word[8*(3-b) +: 8] = path_byte({25'd0, widx[5:0], 2'd0} + b);
  end
  // The bridge answers a read with the word latched at the read strobe (as the core's other
  // registers do). A word chosen from the current address arrives one word early, and the
  // Pocket then sees the path from its second word on: "malformed path".
  always @(posedge clk)
    if (bridge_rd && bridge_addr[31:28] == 4'h6) bridge_rd_data <= word;

  assign cmd_id         = SLOT_ID;
  assign cmd_bridgeaddr = is_load ? LOAD_ADDR : DATA_ADDR;
  // a load reads the whole file: 0xFFFFFFFF asks the Pocket for the largest legal length. An exact
  // length that is longer than the file is refused ("error or out of range").
  assign cmd_length     = is_load ? 32'hFFFFFFFF : {13'd0, save_bytes};

  localparam [2:0] IDLE = 0, OPEN = 1, OPEN_WAIT = 2, XFER = 3, XFER_WAIT = 4, DONE = 5;
  reg [2:0] state = IDLE;
  reg [TIMEOUT_BITS-1:0] timer = 0;
  reg [4:0] settle = 0;
  reg save_1 = 0, save_2 = 0, load_1 = 0, load_2 = 0;

  // cmd_done still shows the previous command for a few clocks after a new one is asked for
  wire done_now = cmd_done & (&settle);

  always @(posedge clk) begin
    {save_2, save_1} <= {save_1, save};
    {load_2, load_1} <= {load_1, load};
    cmd_open  <= 0;
    cmd_write <= 0;
    cmd_read  <= 0;
    load_sent <= 0;
    if (~&settle) settle <= settle + 5'd1;
    if (state != IDLE && state != DONE) timer <= timer + 1'd1;

    case (state)
      IDLE: begin
        timer <= 0;
        path  <= 0;
        if (!finished) begin
          if (save_2)      begin is_load <= 0; state <= OPEN; diag <= 15'd1; end
          else if (load_2) begin is_load <= 1; state <= OPEN; diag <= 15'd2; end
        end
      end
      OPEN: begin cmd_open <= 1; settle <= 0; state <= OPEN_WAIT; end
      OPEN_WAIT: begin
        cmd_open <= ~&settle;   // hold the request until the bridge has seen its edge
        if (done_now) begin
          if (!path) diag[4:2] <= cmd_err; else begin diag[5] <= 1; diag[8:6] <= cmd_err; end
          if (cmd_err <= 3'd1) state <= XFER;       // 0 opened, 1 created
          else if (!path) begin path <= 1; state <= OPEN; end
          else begin failed <= 1; state <= DONE; end
        end
      end
      XFER: begin
        diag[9]   <= 1;
        cmd_write <= ~is_load;
        cmd_read  <= is_load;
        settle    <= 0;
        state     <= XFER_WAIT;
      end
      XFER_WAIT: begin
        cmd_write <= ~is_load & ~&settle;
        cmd_read  <= is_load & ~&settle;
        if (done_now) begin
          diag[12:10] <= cmd_err;
          failed    <= (cmd_err != 0);
          load_sent <= is_load;
          state     <= DONE;
        end
      end
      DONE: begin
        finished <= 1;
        diag[14] <= 1;
        if (!save_2 && !load_2) begin finished <= 0; failed <= 0; state <= IDLE; end
      end
      default: state <= IDLE;
    endcase

    if (&timer && state != IDLE && state != DONE) begin
      failed    <= 1;
      diag[13]  <= 1;
      load_sent <= is_load && (state == XFER_WAIT);
      state     <= DONE;
    end
  end

endmodule

`default_nettype wire
