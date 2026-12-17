// Bus master for a physical Game Boy cartridge.
//
// SPDX-License-Identifier: GPL-3.0-or-later
//
// Two jobs, both with the core's CPU out of the way:
//
// 1. Dump. Reads the whole ROM from the cartridge, bank by bank, and hands it
//    to the core as 16 bit words on the same signals a ROM file download uses
//    (ioctl_*). After that the game runs from SDRAM through the emulated
//    mapper, exactly like a ROM file.
// 2. Replay. Writes the three mapper registers that matter for the cartridge's
//    RAM (RAM enable, RAM bank, banking mode) to the cartridge, after a reset
//    or a savestate load has changed them in the emulated mapper.
//
// Bank switching for the dump, by cartridge type (header byte 0x147):
//   MBC1 (01-03):  0x2100 <- bank[4:0], 0x4000 <- bank[6:5], read 4000-7FFF.
//                  Banks 0x20/0x40/0x60: mode 1 (0x6000 <- 1), read 0000-3FFF.
//   MBC5 (19-1E):  0x2100 <- bank[7:0], 0x3000 <- bank[8].
//   everything else (ROM only, MBC2, MBC3, HuC1/3, MBC7, camera):
//                  0x2100 <- bank[7:0].
// MBC1 multicarts, MMM01, MBC6 and TAMA5 need other sequences and do not dump
// correctly.

`default_nettype none

module cart_bus #(
    parameter CYCLE  = 24,   // clocks per bus cycle
    parameter SAMPLE = 20,   // read: data taken this many clocks after the address
    parameter WR_LO  = 4,    // write: /WR low from here ...
    parameter WR_HI  = 16    // ... to here
) (
    input  wire        clk,

    input  wire        dump_start,     // pulse: begin a dump
    output reg         dump_active = 0,
    output reg         dump_done = 0,  // stays high until the next dump begins
    output reg  [8:0]  dump_bank = 0,  // progress
    output reg  [9:0]  dump_banks = 0, // number of 16 KiB banks

    input  wire        replay_start,   // pulse: write the three registers below
    input  wire [7:0]  replay_en,
    input  wire [7:0]  replay_bank,
    input  wire [7:0]  replay_mode,
    output wire        busy,           // dump or replay under way: this module owns the bus

    // cartridge
    output reg  [15:0] bus_a = 0,
    output reg         bus_rd_n = 1,
    output reg         bus_wr_n = 1,
    output reg  [7:0]  bus_dout = 0,
    output reg         bus_dout_en = 0,
    input  wire [7:0]  bus_din,

    // ROM data to the core, like a file download
    output reg         ioctl_wr = 0,
    output reg  [24:0] ioctl_addr = 0,
    output reg  [15:0] ioctl_dout = 0
);

  localparam [3:0] IDLE = 0, HDR_TYPE = 1, HDR_SIZE = 2, BANK_SEL = 3, DATA = 4, NEXT = 5,
                   FINISH = 6, REPLAY = 7;
  reg [3:0] state = IDLE;
  reg       replay_active = 0;
  assign busy = dump_active | replay_active;

  // one bus cycle
  reg        go = 0, cyc = 0, cyc_wr = 0;
  reg [5:0]  tick = 0;
  reg        cyc_done = 0;
  reg [7:0]  din_r = 0, rd_data = 0;

  reg [7:0]  ctype = 0;
  wire       is_mbc1 = (ctype >= 8'h01 && ctype <= 8'h03);
  wire       is_mbc5 = (ctype >= 8'h19 && ctype <= 8'h1E);
  wire       mbc1_low = is_mbc1 && dump_bank[4:0] == 5'd0 && dump_bank != 0; // banks 0x20, 0x40, 0x60

  reg [1:0]  step = 0;
  reg [13:0] offs = 0;
  reg [7:0]  low_byte = 0;
  reg        replay_pend = 0, dump_pend = 0;

  task automatic bus_read(input [15:0] a);
    begin bus_a <= a; cyc_wr <= 0; go <= 1; end
  endtask
  task automatic bus_write(input [15:0] a, input [7:0] d);
    begin bus_a <= a; bus_dout <= d; cyc_wr <= 1; go <= 1; end
  endtask

  always @(posedge clk) begin
    din_r    <= bus_din;
    ioctl_wr <= 0;
    cyc_done <= 0;
    go       <= 0;

    if (replay_start) replay_pend <= 1;
    if (dump_start)   dump_pend   <= 1;

    // ---- bus cycle engine
    if (go) begin
      cyc  <= 1;
      tick <= 0;
      bus_rd_n    <= cyc_wr;
      bus_dout_en <= cyc_wr;
    end else if (cyc) begin
      tick <= tick + 6'd1;
      if (cyc_wr) begin
        if (tick == WR_LO) bus_wr_n <= 0;
        if (tick == WR_HI) bus_wr_n <= 1;
      end else if (tick == SAMPLE) begin
        rd_data <= din_r;
      end
      if (tick == CYCLE - 2) begin
        cyc         <= 0;
        cyc_done    <= 1;
        bus_dout_en <= 0;
        bus_rd_n    <= 1;
      end
    end

    // ---- sequencer
    case (state)
      IDLE: if (!cyc && !go) begin
        if (dump_pend) begin
          dump_pend   <= 0;
          dump_active <= 1;
          dump_done   <= 0;
          dump_bank   <= 0;
          bus_read(16'h0147);
          state <= HDR_TYPE;
        end else if (replay_pend) begin
          replay_pend   <= 0;
          replay_active <= 1;
          step  <= 0;
          bus_write(16'h0000, replay_en);
          state <= REPLAY;
        end
      end

      HDR_TYPE: if (cyc_done) begin
        ctype <= rd_data;
        bus_read(16'h0148);
        state <= HDR_SIZE;
      end

      HDR_SIZE: if (cyc_done) begin
        // 32 KiB << code; unknown codes are read as 2 MiB
        dump_banks <= (rd_data <= 8'd8) ? (10'd2 << rd_data[3:0]) : 10'd128;
        step  <= 0;
        state <= BANK_SEL;
      end

      // select dump_bank on the cartridge, one write per pass
      BANK_SEL: if (!cyc && !go) begin
        step <= step + 2'd1;
        if (dump_bank == 0) begin
          offs <= 0; state <= DATA; bus_read(16'h0000);
        end else if (is_mbc1) begin
          case (step)
            0: bus_write(16'h2100, {3'd0, dump_bank[4:0]});
            1: bus_write(16'h4000, {6'd0, dump_bank[6:5]});
            2: bus_write(16'h6000, {7'd0, mbc1_low});
            3: begin offs <= 0; state <= DATA; bus_read(mbc1_low ? 16'h0000 : 16'h4000); end
          endcase
        end else begin
          case (step)
            0: bus_write(16'h2100, dump_bank[7:0]);
            1: if (is_mbc5) bus_write(16'h3000, {7'd0, dump_bank[8]});
            2: ;
            3: begin offs <= 0; state <= DATA; bus_read(16'h4000); end
          endcase
        end
      end

      DATA: if (cyc_done) begin
        if (!offs[0]) begin
          low_byte <= rd_data;
        end else begin
          ioctl_addr <= {2'd0, dump_bank, offs[13:1], 1'b0};
          ioctl_dout <= {rd_data, low_byte};
          ioctl_wr   <= 1;
        end
        offs <= offs + 14'd1;
        if (&offs) state <= NEXT;
        else bus_read({bus_a[15:14], offs + 14'd1});
      end

      NEXT: begin
        step <= 0;
        if ({1'b0, dump_bank} + 10'd1 == dump_banks) begin
          state <= FINISH;
        end else begin
          dump_bank <= dump_bank + 9'd1;
          state     <= BANK_SEL;
        end
      end

      // leave the mapper as a reset would: bank 1, mode 0, RAM bank 0
      FINISH: if (!cyc && !go) begin
        step <= step + 2'd1;
        case (step)
          0: bus_write(16'h2100, 8'd1);
          1: bus_write(is_mbc5 ? 16'h3000 : 16'h6000, 8'd0);
          2: bus_write(16'h4000, 8'd0);
          3: begin
            dump_active <= 0;
            dump_done   <= 1;
            // the last word stays on ioctl_* for the core's write logic
            state <= IDLE;
          end
        endcase
      end

      REPLAY: if (cyc_done) begin
        step <= step + 2'd1;
        case (step)
          0: bus_write(16'h4000, replay_bank);
          1: bus_write(16'h6000, replay_mode);
          default: begin replay_active <= 0; state <= IDLE; end
        endcase
      end

      default: state <= IDLE;
    endcase
  end

endmodule

`default_nettype wire
