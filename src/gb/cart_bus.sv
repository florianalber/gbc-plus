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
//    With copy_ram set, the cartridge's RAM is read as well (ram_*), into the
//    emulated mapper's RAM, from where it can be backed up to the SD card.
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
    // One bus cycle has the shape of a machine cycle of the Game Boy's CPU at normal speed, as the
    // core puts it on the pins (and as a reproduction cartridge was measured to need it): address,
    // PHI low 4 clocks later, /RD or /WR low after 8, /WR high after 16, PHI high after 20,
    // data taken and /RD high after 24. The numbers are values of the cycle's counter, which
    // starts one clock after the address; what is done at a count shows on the pins two clocks
    // after the address plus the count.
    parameter CYCLE  = 31,   // clocks per bus cycle
    parameter PHI_LO = 2,    // PHI low from here ...
    parameter PHI_HI = 18,   // ... to here
    parameter RD_LO  = 6,    // read: /RD low from here ...
    parameter RD_HI  = 22,   // ... to here
    parameter SAMPLE = 23,   // read: the data that was on the pins when /RD rose
    parameter WR_LO  = 6,    // write: /WR low from here ...
    parameter WR_HI  = 14    // ... to here
) (
    input  wire        clk,

    input  wire        dump_start,     // pulse: begin a dump
    output reg         dump_active = 0,
    output reg         dump_done = 0,  // stays high until the next dump begins
    output reg  [8:0]  dump_bank = 0,  // progress
    output reg  [9:0]  dump_banks = 0, // number of 16 KiB banks
    output wire [7:0]  dump_frac,      // progress as a fraction of 256

    input  wire        copy_ram,       // also read the cartridge's RAM
    output reg         ram_wr = 0,     // one 16 bit word of cartridge RAM, low byte first
    output reg  [15:0] ram_waddr = 0,  // word index
    output reg  [15:0] ram_wdata = 0,
    output reg  [17:0] ram_bytes = 0,  // size of the cartridge's RAM, 0 if none (or not copied)
    output reg         ram_blank = 0,  // every byte of that RAM is the same: there is no save in it
    output reg  [87:0] title = 0,      // header 0x134..0x13E
    output reg  [15:0] checksum = 0,   // header 0x14E..0x14F

    input  wire        replay_start,   // pulse: write the three registers below
    input  wire [7:0]  replay_en,
    input  wire [7:0]  replay_bank,
    input  wire [7:0]  replay_mode,
    output wire        busy,           // dump or replay under way: this module owns the bus

    // cartridge
    output reg  [15:0] bus_a = 0,
    output reg         bus_rd_n = 1,
    output reg         bus_wr_n = 1,
    output reg         bus_cs_n = 1,   // RAM chip select, low for A000-BFFF
    output reg         bus_phi = 1,
    output reg  [7:0]  bus_dout = 0,
    output reg         bus_dout_en = 0,
    input  wire [7:0]  bus_din,

    // ROM data to the core, like a file download
    output reg         ioctl_wr = 0,
    output reg  [24:0] ioctl_addr = 0,
    output reg  [15:0] ioctl_dout = 0
);

  localparam [3:0] IDLE = 0, HDR_TYPE = 1, HDR_SIZE = 2, BANK_SEL = 3, DATA = 4, NEXT = 5,
                   FINISH = 6, REPLAY = 7, HDR_RAM = 8, RAM_SEL = 9, RAM_DATA = 10, RAM_NEXT = 11;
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
  wire       is_mbc2 = (ctype == 8'h05 || ctype == 8'h06);
  reg [4:0]  ram_banks = 0, ram_bank = 0;   // 8 KiB banks
  reg [13:0] ram_len = 0;                   // bytes read per bank
  wire       mbc1_low = is_mbc1 && dump_bank[4:0] == 5'd0 && dump_bank != 0; // banks 0x20, 0x40, 0x60

  reg [1:0]  step = 0;
  reg [13:0] offs = 0;
  reg [7:0]  low_byte = 0;
  reg [7:0]  ram_first = 0;                 // first byte of the RAM, for ram_blank
  // MBC2 has four data lines, the upper half of a byte is whatever the bus floats to
  wire [7:0] ram_cmp = rd_data | (is_mbc2 ? 8'hF0 : 8'h00);
  reg        replay_pend = 0, dump_pend = 0, ram_off = 0;

  // progress: dump_banks is a power of two, so every bank adds 1024/dump_banks
  reg [10:0] prog = 0, prog_step = 0;
  assign dump_frac = prog[10] ? 8'hFF : prog[9:2];

  task automatic bus_read(input [15:0] a);
    begin bus_a <= a; bus_cs_n <= ~(a[15:13] == 3'b101); cyc_wr <= 0; go <= 1; end
  endtask
  task automatic bus_write(input [15:0] a, input [7:0] d);
    begin bus_a <= a; bus_cs_n <= 1; bus_dout <= d; cyc_wr <= 1; go <= 1; end
  endtask

  always @(posedge clk) begin
    din_r    <= bus_din;
    ioctl_wr <= 0;
    ram_wr   <= 0;
    cyc_done <= 0;
    go       <= 0;

    if (replay_start) replay_pend <= 1;
    if (dump_start)   dump_pend   <= 1;

    // ---- bus cycle engine
    if (go) begin
      cyc  <= 1;
      tick <= 0;
      bus_dout_en <= cyc_wr;
    end else if (cyc) begin
      tick <= tick + 6'd1;
      if (tick == PHI_LO) bus_phi <= 0;
      if (tick == PHI_HI) bus_phi <= 1;
      if (cyc_wr) begin
        if (tick == WR_LO) bus_wr_n <= 0;
        if (tick == WR_HI) bus_wr_n <= 1;
      end else begin
        if (tick == RD_LO)  bus_rd_n <= 0;
        if (tick == RD_HI)  bus_rd_n <= 1;
        if (tick == SAMPLE) rd_data  <= din_r;
      end
      if (tick == CYCLE - 2) begin
        cyc         <= 0;
        cyc_done    <= 1;
        bus_dout_en <= 0;
        bus_rd_n    <= 1;
        bus_wr_n    <= 1;
        bus_phi     <= 1;
        bus_cs_n    <= 1;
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
          prog        <= 0;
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
        prog_step  <= (rd_data <= 8'd8) ? (11'd512 >> rd_data[3:0]) : 11'd8;
        bus_read(16'h0149);
        state <= HDR_RAM;
      end

      HDR_RAM: if (cyc_done) begin
        // RAM size code: 1 = 2 KiB, 2 = 8 KiB, 3 = 32 KiB, 4 = 128 KiB, 5 = 64 KiB; MBC2 has 512 nibbles
        ram_len   <= 14'h2000;
        ram_banks <= 0;
        if (is_mbc2) begin ram_banks <= 1; ram_len <= 14'h0200; end
        else case (rd_data)
          8'd1: begin ram_banks <= 1; ram_len <= 14'h0800; end
          8'd2: ram_banks <= 1;
          8'd3: ram_banks <= 4;
          8'd4: ram_banks <= 16;
          8'd5: ram_banks <= 8;
          default: ;
        endcase
        ram_bytes <= 0;
        ram_blank <= 0;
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
        if (dump_bank == 0 && offs[13:4] == 10'h013 && offs[3:0] >= 4'h4 && offs[3:0] <= 4'hE) title[8*(14 - offs[3:0]) +: 8] <= rd_data;
        if (dump_bank == 0 && offs == 14'h014E) checksum[15:8] <= rd_data;
        if (dump_bank == 0 && offs == 14'h014F) checksum[7:0]  <= rd_data;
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
        prog <= prog + prog_step;
        if ({1'b0, dump_bank} + 10'd1 == dump_banks) begin
          ram_bank <= 0;
          state    <= (copy_ram && ram_banks != 0) ? RAM_SEL : FINISH;
        end else begin
          dump_bank <= dump_bank + 9'd1;
          state     <= BANK_SEL;
        end
      end

      // cartridge RAM: enable it, (MBC1: mode 1,) select the bank, read A000 and up
      RAM_SEL: if (!cyc && !go) begin
        step <= step + 2'd1;
        case (step)
          0: bus_write(16'h0000, 8'h0A);
          1: bus_write(16'h6000, {7'd0, is_mbc1});
          2: bus_write(16'h4000, {3'd0, ram_bank});
          3: begin offs <= 0; state <= RAM_DATA; bus_read(16'hA000); end
        endcase
      end

      RAM_DATA: if (cyc_done) begin
        if (ram_bank == 0 && offs == 0) begin
          ram_first <= ram_cmp;
          ram_blank <= 1;
        end else if (ram_cmp != ram_first) ram_blank <= 0;
        if (!offs[0]) begin
          low_byte <= rd_data;
        end else begin
          ram_waddr <= {ram_bank[3:0], offs[12:1]};
          ram_wdata <= {rd_data, low_byte};
          ram_wr    <= 1;
        end
        offs <= offs + 14'd1;
        if (offs + 14'd1 == ram_len) state <= RAM_NEXT;
        else bus_read(16'hA000 + {2'd0, offs + 14'd1});
      end

      RAM_NEXT: begin
        step <= 0;
        if (ram_bank + 5'd1 == ram_banks) begin
          ram_bytes <= ram_banks * ram_len;
          state     <= FINISH;
        end else begin
          ram_bank <= ram_bank + 5'd1;
          state    <= RAM_SEL;
        end
      end

      // leave the mapper as a reset would: bank 1, mode 0, RAM bank 0
      FINISH: if (!cyc && !go) begin
        step <= step + 2'd1;
        case (step)
          0: bus_write(16'h2100, 8'd1);
          1: bus_write(is_mbc5 ? 16'h3000 : 16'h6000, 8'd0);
          2: bus_write(16'h4000, 8'd0);
          3: if (!ram_off) begin
            // RAM disabled again; step stays at 3 for one more pass
            ram_off <= 1;
            step    <= 3;
            bus_write(16'h0000, 8'h00);
          end else begin
            ram_off     <= 0;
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
