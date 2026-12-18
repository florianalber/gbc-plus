// Rewind for the Game Boy core.
//
// SPDX-License-Identifier: GPL-3.0-or-later
//
// Sits between gb_savestates (the "gb" side) and save_state_controller (the
// "apf" side, Memories and Sleep). gb_savestates streams a state as a fixed
// sequence of 64 bit words, the same order for save and load. Normally that
// stream goes to the APF bridge. Every SNAP_FRAMES frames this module asks for
// a save of its own and keeps the stream in the two PSRAM chips instead, as a
// ring of SLOTS snapshots. While the rewind button is held it loads the ring
// backwards, one snapshot every STEP_FRAMES frames.
//
// A save or load asked for by the Pocket while a rewind transfer runs is held
// back until that transfer is done.

`default_nettype none

module rewind_ctrl #(
    parameter SNAP_FRAMES  = 15,   // frames between snapshots (4 per second)
    parameter STEP_FRAMES  = 6,    // frames between two steps back while the button is held
    parameter START_FRAMES = 120   // frames after reset before the first snapshot
) (
    input  wire        clk,
    input  wire        reset,       // core in reset or a ROM is loading: the ring is emptied

    input  wire        enable,      // setting, and not on a physical cartridge
    input  wire        button,      // rewind button held
    input  wire        hold_off,    // Pocket menu open: no new snapshots, no steps
    input  wire        vsync,

    output reg         rewinding,   // a step back is being loaded or the button is held

    // gb_savestates
    output reg         gb_save,
    output reg         gb_load,
    input  wire        gb_busy,
    input  wire        gb_req,
    input  wire [63:0] gb_din,      // from gb_savestates
    output wire [63:0] gb_dout,     // to gb_savestates
    output wire        gb_ack,

    // save_state_controller
    input  wire        apf_save,
    input  wire        apf_load,
    input  wire        apf_active,  // a Memory or Sleep transfer is under way
    input  wire        apf_save_hold, // a save for the Pocket waits while this is high (cartridge is being written)
    output wire        apf_busy,    // gb_busy as far as the Pocket's transfers are concerned
    output wire        apf_req,
    input  wire [63:0] apf_dout,
    input  wire        apf_ack,

    // PSRAM controllers, one per chip
    output reg         ps_chip,
    output reg         ps_bank,
    output reg  [21:0] ps_addr,
    output reg         ps_write,
    output reg         ps_read,
    output reg  [15:0] ps_wdata,
    input  wire        ps_busy,
    input  wire        ps_ravail,
    input  wire [15:0] ps_rdata
);

  localparam SLOTS_LOG2 = 6;      // 2 chips x 2 dies x 16 slots
  localparam SLOT_WORDS_LOG2 = 18; // 512 KiB per slot, a full state is 362 KiB

  reg [SLOTS_LOG2-1:0] head = 0;   // next slot to write
  reg [SLOTS_LOG2:0]   count = 0;  // valid snapshots, ending at head-1

  localparam [2:0] IDLE = 0, WAIT_BUSY = 1, RUN = 2, WORD = 3, WORD_GAP = 4, WORD_WAIT = 5;
  reg [2:0] state = IDLE;

  reg        active = 0;           // a rewind transfer owns gb_savestates
  reg        is_load = 0;
  reg [SLOTS_LOG2-1:0] slot;
  reg [SLOT_WORDS_LOG2-1:0] ptr;
  reg [63:0] data;
  reg [1:0]  widx;
  reg        my_ack = 0;
  reg        abort = 0;            // reset came during a transfer: its snapshot does not count

  reg        pend_save = 0, pend_load = 0;
  reg        vsync_1 = 0, busy_1 = 0;
  reg [7:0]  frames = 0;
  reg [7:0]  startup = 0;

  wire frame = vsync & ~vsync_1;
  wire apf_wants = apf_save | apf_load | pend_save | pend_load | apf_active;

  assign gb_dout  = active ? data : apf_dout;
  assign gb_ack   = active ? my_ack : apf_ack;
  assign apf_req  = gb_req & ~active;
  assign apf_busy = gb_busy & ~active;

  always @(posedge clk) begin
    vsync_1  <= vsync;
    busy_1   <= gb_busy;
    gb_save  <= 0;
    gb_load  <= 0;
    my_ack   <= 0;
    ps_write <= 0;
    ps_read  <= 0;

    // the Pocket's own requests wait for a running rewind transfer
    if (apf_save) pend_save <= 1;
    if (apf_load) pend_load <= 1;

    if (frame) begin
      if (frames != 8'hFF) frames <= frames + 8'd1;
      if (startup != START_FRAMES) startup <= startup + 8'd1;
    end

    case (state)
      IDLE: begin
        active <= 0;
        abort  <= 0;
        if (pend_save | pend_load) begin
          if (~gb_busy && !(pend_save && apf_save_hold)) begin
            gb_save   <= pend_save;
            gb_load   <= pend_load & ~pend_save;
            pend_save <= 0;
            pend_load <= pend_load & pend_save;
          end
        end else if (enable && !hold_off && !apf_wants && !gb_busy && startup == START_FRAMES) begin
          if (button) begin
            rewinding <= 1;
            if (frames >= STEP_FRAMES && count != 0) begin
              // step back: drop the newest snapshot unless it is the last one left
              if (count > 1) begin
                head  <= head - 1'd1;
                count <= count - 1'd1;
                slot  <= head - 2'd2;
              end else begin
                slot  <= head - 1'd1;
              end
              is_load <= 1;
              gb_load <= 1;
              active  <= 1;
              ptr     <= 0;
              frames  <= 0;
              state   <= WAIT_BUSY;
            end
          end else begin
            rewinding <= 0;
            if (frames >= SNAP_FRAMES) begin
              slot    <= head;
              is_load <= 0;
              gb_save <= 1;
              active  <= 1;
              ptr     <= 0;
              frames  <= 0;
              state   <= WAIT_BUSY;
            end
          end
        end else if (!button) begin
          rewinding <= 0;
        end
      end

      WAIT_BUSY: if (gb_busy) state <= RUN;

      RUN: begin
        if (gb_req) begin
          if (~is_load) data <= gb_din;
          widx  <= 0;
          state <= WORD;
        end else if (busy_1 & ~gb_busy) begin
          // transfer complete
          if (~is_load & ~abort & ~reset) begin
            head <= head + 1'd1;
            if (~count[SLOTS_LOG2]) count <= count + 1'd1;
          end
          active <= 0;
          state  <= IDLE;
        end
      end

      WORD: if (~ps_busy) begin
        ps_chip  <= slot[5];
        ps_bank  <= slot[4];
        ps_addr  <= {slot[3:0], ptr};
        ps_wdata <= data[15:0];
        ps_write <= ~is_load;
        ps_read  <= is_load;
        state    <= WORD_GAP;
      end

      // the controller raises busy one clock after it sees the strobe
      WORD_GAP: state <= WORD_WAIT;

      WORD_WAIT: if (is_load ? ps_ravail : ~ps_busy) begin
        // words go out low word first; reading shifts them back into place
        data <= {is_load ? ps_rdata : 16'h0, data[63:16]};
        ptr  <= ptr + 1'd1;
        widx <= widx + 1'd1;
        if (widx == 2'd3) begin
          my_ack <= 1;
          state  <= RUN;
        end else begin
          state  <= WORD;
        end
      end

      default: state <= IDLE;
    endcase

    if (reset) begin
      // a transfer that is under way finishes on its own; only the ring is emptied
      head    <= 0;
      count   <= 0;
      frames  <= 0;
      startup <= 0;
      if (state != IDLE) abort <= 1;
    end
  end

endmodule

`default_nettype wire
