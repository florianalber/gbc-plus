// Finds the game's cheat file of Cheat Manager on the SD card.
//
// SPDX-License-Identifier: GPL-3.0-or-later
//
// Cheat Manager (GuardianSoul/openfpga-CheatManager) and its plugin keep the cheats of
//
//   /Assets/gbc/common/<any folders>/Zelda (USA).gbc    in
//   /Assets/cheats/common/gbc/Zelda (USA).cht
//
// The Pocket loads a data slot only from a name it can derive itself, so the core opens this
// file: it asks for the name of the game file ("get filename", 0x0190), builds the path, opens
// it on a deferload slot ("open file", 0x0192) and has it sent to the address of the Cheats
// slot ("data slot read", 0x0180). From there on it is a cheat file like any other.
// If there is no such file, nothing happens: a cheat file next to the game stays in effect.
//
// Everything here runs on clk_74a, like the bridge.

`default_nettype none

module cheat_file #(
    parameter         PREFIX    = "/Assets/cheats/common/gbc/",
    parameter [15:0]  GAME_ID   = 16'd1,          // slot of the game file
    parameter [15:0]  SLOT_ID   = 16'd22,         // deferload slot the cheat file is opened on
    parameter [31:0]  LOAD_ADDR = 32'h70000000,   // where the cheat parser listens
    parameter integer TIMEOUT_BITS = 29
) (
    input  wire        clk,

    input  wire        start,         // a game file is loaded; seen when idle
    output reg         finished = 0,  // pulse
    output reg         found = 0,     // the file was there and has been sent; valid with finished
    output reg         opened = 0,    // pulse: the file is there and comes next
    output wire        active,        // the target commands and the structs are this module's

    // the structs of 0x0190 (written by the Pocket) and 0x0192 (read by it)
    input  wire [31:0] bridge_addr,
    input  wire        bridge_wr,
    input  wire [31:0] bridge_wr_data,
    input  wire        bridge_rd,
    output reg  [31:0] bridge_rd_data = 32'd0,

    // target commands
    output reg         cmd_getfile = 0,
    output reg         cmd_open = 0,
    output reg         cmd_read = 0,
    input  wire        cmd_done,
    input  wire [2:0]  cmd_err,
    output wire [15:0] cmd_id,
    output wire [31:0] cmd_bridgeaddr,
    output wire [31:0] cmd_length
);

  // PREFIX may come padded with leading zero bytes (a ?: of two strings of different length)
  function automatic integer prefix_len(input integer n);
    integer j;
    begin
      prefix_len = n;
      for (j = n - 1; j >= 0 && PREFIX[8*j +: 8] == 8'h00; j = j - 1) prefix_len = j;
    end
  endfunction
  localparam integer PBITS = $bits(PREFIX);
  localparam integer PLEN  = prefix_len(PBITS / 8);

  localparam [3:0] IDLE = 0, GET = 1, GET_WAIT = 2, SCAN = 3, SCAN_BYTE = 4, BUILD = 5,
                   BUILD_BYTE = 6, OPEN = 7, OPEN_WAIT = 8, READ = 9, READ_WAIT = 10, DONE = 11;
  reg [3:0] state = IDLE;

  wire here = (bridge_addr[31:24] == 8'h68);

  // the game's path, 64 words, first byte in bits 31:24
  (* ramstyle = "MLAB, no_rw_check" *) reg [31:0] src [0:63];
  reg  [31:0] src_q;
  reg  [7:0]  si;               // byte looked at
  always @(posedge clk) begin
    if (bridge_wr && here && bridge_addr[23:8] == 16'd0 && state == GET_WAIT)
      src[bridge_addr[7:2]] <= bridge_wr_data;
    src_q <= src[si[7:2]];
  end
  wire [7:0] src_byte = src_q[8*(3 - si[1:0]) +: 8];

  // the cheat file's path, one memory for each byte of a word
  reg  [7:0] di;                // byte written
  reg  [7:0] dst_byte;
  reg        dst_we;
  wire [31:0] dst_q;
  genvar g;
  generate
    for (g = 0; g < 4; g = g + 1) begin : lane
      cheat_path_ram mem (
        .clk (clk),
        .we  (dst_we && di[1:0] == g),
        .wa  (di[7:2]),
        .d   (dst_byte),
        .ra  (bridge_addr[7:2]),
        .q   (dst_q[8*(3-g) +: 8])
      );
    end
  endgenerate

  // synthesis translate_off
  // The path is written in BUILD and read by the Pocket after OPEN, long after. A LUT RAM must not
  // be read in the clock after a write: Quartus does not check that way through the memory, and
  // simulation gives the new word regardless. tests/cheats fails if this is ever set.
  reg dst_we_q = 0;
  reg path_read_early = 0;
  always @(posedge clk) begin
    dst_we_q <= dst_we;
    if (bridge_rd && here && bridge_addr[23:8] == 16'd0 && (dst_we || dst_we_q)) begin
      path_read_early <= 1;
      $display("cheat_file: the path is read while it is written");
    end
  end
  // synthesis translate_on

  // The bridge answers a read with the word latched at the read strobe. After the 256 bytes of
  // path come flags and size: 0, open only what is there.
  always @(posedge clk)
    if (bridge_rd && here) bridge_rd_data <= (bridge_addr[23:8] == 16'd0) ? dst_q : 32'd0;

  // where the name stands in the game's path
  reg  [7:0] name_at, dot_at;
  reg        has_dot;
  wire [7:0] name_end  = (has_dot && dot_at > name_at) ? dot_at : si;   // si: the end of the path
  reg  [7:0] stop_at;
  wire [8:0] path_len  = PLEN + {1'b0, name_end - name_at} + 9'd4;

  reg  [2:0] tail;              // characters of ".cht" written
  wire       in_prefix = (di < PLEN);
  wire       in_name   = !in_prefix && (si != stop_at);
  wire [7:0] prefix_byte = in_prefix ? PREFIX[8*(PLEN-1-di) +: 8] : 8'd0;
  wire [7:0] tail_byte = (tail == 0) ? "." : (tail == 1) ? "c" : (tail == 2) ? "h" :
                         (tail == 3) ? "t" : 8'h00;

  assign active         = (state != IDLE) && (state != DONE);
  assign cmd_id         = (state == GET || state == GET_WAIT) ? GAME_ID : SLOT_ID;
  assign cmd_bridgeaddr = LOAD_ADDR;
  assign cmd_length     = 32'hFFFFFFFF;   // the whole file; an exact length that is too long is refused

  reg [TIMEOUT_BITS-1:0] timer = 0;
  reg [4:0] settle = 0;
  // cmd_done still shows the previous command for a few clocks after a new one is asked for
  wire done_now = cmd_done & (&settle);

  always @(posedge clk) begin
    cmd_getfile <= 0;
    cmd_open    <= 0;
    cmd_read    <= 0;
    dst_we      <= 0;
    finished    <= 0;
    opened      <= 0;
    if (~&settle) settle <= settle + 5'd1;
    if (active) timer <= timer + 1'd1;

    case (state)
      IDLE: begin
        timer    <= 0;
        if (start) begin found <= 0; state <= GET; end
      end

      GET: begin cmd_getfile <= 1; settle <= 0; state <= GET_WAIT; end
      GET_WAIT: begin
        cmd_getfile <= ~&settle;   // hold the request until the bridge has seen its edge
        si      <= 0;
        name_at <= 0;
        dot_at  <= 0;
        has_dot <= 0;
        if (done_now) state <= (cmd_err == 0) ? SCAN : DONE;
      end

      // find the last '/', the last '.' and the end; one clock for the memory, one to look
      SCAN: state <= SCAN_BYTE;
      SCAN_BYTE: begin
        state <= SCAN;
        si    <= si + 8'd1;
        if (src_byte == 8'h00) begin
          stop_at <= name_end;
          si      <= name_at;
          di      <= 8'hFF;       // the first byte is written at 0
          tail    <= 0;
          // a name, and room for the path and its zero
          state   <= (name_end != name_at && path_len < 9'd256) ? BUILD : DONE;
        end else if (&si) state <= DONE;       // no end: not a path
        else if (src_byte == "/") begin name_at <= si + 8'd1; has_dot <= 0; end
        else if (src_byte == ".") begin dot_at <= si; has_dot <= 1; end
      end

      // all 256 bytes: prefix, name, ".cht", zeros. di counts up to the byte being written
      BUILD: begin di <= di + 8'd1; state <= BUILD_BYTE; end
      BUILD_BYTE: begin
        dst_byte <= in_prefix ? prefix_byte : in_name ? src_byte : tail_byte;
        dst_we   <= 1;
        if (in_name) si <= si + 8'd1;
        else if (!in_prefix && tail != 3'd4) tail <= tail + 3'd1;
        state    <= (&di) ? OPEN : BUILD;
      end

      OPEN: begin cmd_open <= 1; settle <= 0; state <= OPEN_WAIT; end
      OPEN_WAIT: begin
        cmd_open <= ~&settle;
        if (done_now) begin
          opened <= (cmd_err == 0);
          state  <= (cmd_err == 0) ? READ : DONE;   // 3: no such file
        end
      end

      READ: begin cmd_read <= 1; settle <= 0; state <= READ_WAIT; end
      READ_WAIT: begin
        cmd_read <= ~&settle;
        if (done_now) begin found <= (cmd_err == 0); state <= DONE; end
      end

      DONE: begin
        finished <= 1;
        state    <= IDLE;
      end
      default: state <= IDLE;
    endcase

    if (&timer && active) state <= DONE;   // no answer from the Pocket
  end

endmodule

// 64 bytes of LUT RAM, written with the clock and read without one.
// A module of its own: while these lines stood in the generate loop of cheat_file, Quartus built
// each lane from 512 flip-flops and a multiplexer of 64 inputs, without a message (2,048 flip-flops
// and about 950 LUTs in all). The Build workflow checks that the four memories are in the fit's
// list of RAMs (scripts/ram_blocks.py --expect).
module cheat_path_ram (
    input  wire       clk,
    input  wire       we,
    input  wire [5:0] wa,
    input  wire [7:0] d,
    input  wire [5:0] ra,
    output wire [7:0] q
);
  (* ramstyle = "MLAB, no_rw_check" *) reg [7:0] mem [0:63];
  always @(posedge clk) if (we) mem[wa] <= d;
  assign q = mem[ra];
endmodule

`default_nettype wire
