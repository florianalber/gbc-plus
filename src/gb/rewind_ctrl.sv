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
// A save asked for by the Pocket while a rewind transfer runs is held back
// until that transfer is done.
//
// A load from the Pocket (a Memory, or the state written at Sleep when the
// Pocket wakes up) does not go to gb_savestates directly. The Pocket pushes
// the state over the bridge without any flow control, into a FIFO of 16 KiB,
// and it does so right after "Reset Exit", while a Play Cartridge session is
// still copying the cartridge with the core held in reset. So the state is
// taken in at bridge speed into a slot of its own in PSRAM (the "inbox",
// slot 63; the rewind ring uses the other 63), and loaded into the core from
// there as soon as the core runs. A rewind transfer that is under way when
// a load comes in is cut short: its PSRAM accesses are skipped, and whatever
// it leaves in the core is overwritten by the inbox afterwards.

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
    input  wire        apf_done,    // the Pocket has sent all data of a load and asked for it
    input  wire        clear,       // the Pocket reset the core: a waiting inbox is dropped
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
  localparam [SLOTS_LOG2-1:0] INBOX = 6'd63;   // the Pocket's loads
  localparam [SLOTS_LOG2-1:0] LAST  = 6'd62;   // the ring is slots 0..62
  localparam [SLOTS_LOG2:0]   RING  = 7'd63;

  reg [SLOTS_LOG2-1:0] head = 0;   // next slot to write
  reg [SLOTS_LOG2:0]   count = 0;  // valid snapshots, ending at head-1

  function [SLOTS_LOG2-1:0] prev(input [SLOTS_LOG2-1:0] s);
    prev = (s == 0) ? LAST : s - 1'd1;
  endfunction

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

  reg        applying = 0;         // the running transfer loads the inbox into the core

  reg        pend_save = 0;
  reg        vsync_1 = 0, busy_1 = 0;
  reg [7:0]  frames = 0;
  reg [7:0]  startup = 0;

  // inbox
  localparam [2:0] I_IDLE = 0, I_REQ = 1, I_ACK = 2, I_WORD = 3, I_GAP = 4, I_WAIT = 5;
  reg [2:0]  istate = I_IDLE;
  reg        in_run = 0;           // a load from the Pocket is coming in
  reg        in_full = 0;          // ... and is complete, waiting to go into the core
  reg        in_req = 0;
  reg [SLOT_WORDS_LOG2-1:0] iptr;
  reg [63:0] idata;
  reg [1:0]  iwidx;
  reg        in_any = 0;           // at least one word arrived

  wire frame = vsync & ~vsync_1;
  wire apf_wants = apf_save | apf_load | pend_save | apf_active | in_run | in_full;
  wire ps_free = (state != WORD_GAP) && (state != WORD_WAIT);  // the ring has no access outstanding

  assign gb_dout  = active ? data : apf_dout;
  assign gb_ack   = active ? my_ack : (apf_ack & ~in_run);
  assign apf_req  = in_run ? in_req : (gb_req & ~active);
  assign apf_busy = in_run | (gb_busy & ~active);

  always @(posedge clk) begin
    vsync_1  <= vsync;
    busy_1   <= gb_busy;
    gb_save  <= 0;
    gb_load  <= 0;
    my_ack   <= 0;
    ps_write <= 0;
    ps_read  <= 0;

    in_req   <= 0;

    // the Pocket's own saves wait for a running rewind transfer
    if (apf_save) pend_save <= 1;

    if (frame) begin
      if (frames != 8'hFF) frames <= frames + 8'd1;
      if (startup != START_FRAMES) startup <= startup + 8'd1;
    end

    case (state)
      IDLE: begin
        active   <= 0;
        abort    <= 0;
        applying <= 0;
        if (in_full) begin
          // a load from the Pocket goes into the core as soon as it runs
          if (~gb_busy && ~reset && ~in_run && ~apf_active) begin
            slot     <= INBOX;
            is_load  <= 1;
            gb_load  <= 1;
            active   <= 1;
            applying <= 1;
            ptr      <= 0;
            state    <= WAIT_BUSY;
          end
        end else if (pend_save) begin
          if (~gb_busy && !apf_save_hold && !in_run) begin
            gb_save   <= 1;
            pend_save <= 0;
          end
        end else if (enable && !hold_off && !apf_wants && !gb_busy && startup == START_FRAMES) begin
          if (button) begin
            rewinding <= 1;
            if (frames >= STEP_FRAMES && count != 0) begin
              // step back: drop the newest snapshot unless it is the last one left
              if (count > 1) begin
                head  <= prev(head);
                count <= count - 1'd1;
                slot  <= prev(prev(head));
              end else begin
                slot  <= prev(head);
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
            head <= (head == LAST) ? 6'd0 : head + 1'd1;
            if (count != RING) count <= count + 1'd1;
          end
          if (applying & ~abort) begin
            // the Pocket's state is in: the older snapshots belong to another timeline
            in_full <= 0;
            head    <= 0;
            count   <= 0;
            frames  <= 0;
          end
          active <= 0;
          state  <= IDLE;
        end
      end

      // a load from the Pocket is coming in: this transfer is cut short
      WORD: if (in_run) begin
        abort  <= 1;
        my_ack <= 1;
        state  <= RUN;
      end else if (~ps_busy && !in_run) begin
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

    // ---- inbox: takes in a load from the Pocket at bridge speed
    case (istate)
      I_IDLE: if (apf_load) begin
        in_run  <= 1;
        in_full <= 0;
        in_any  <= 0;
        iptr    <= 0;
        istate  <= I_REQ;
      end

      I_REQ: begin
        in_req <= 1;
        istate <= I_ACK;
      end

      I_ACK: if (apf_ack) begin
        idata  <= apf_dout;
        iwidx  <= 0;
        in_any <= 1;
        istate <= I_WORD;
      end else if (apf_done) begin
        in_run  <= 0;
        in_full <= in_any;
        istate  <= I_IDLE;
      end

      I_WORD: if (~ps_busy && ps_free) begin
        ps_chip  <= INBOX[5];
        ps_bank  <= INBOX[4];
        ps_addr  <= {INBOX[3:0], iptr};
        ps_wdata <= idata[15:0];
        ps_write <= 1;
        istate   <= I_GAP;
      end

      I_GAP: istate <= I_WAIT;

      I_WAIT: if (~ps_busy) begin
        idata  <= {16'h0, idata[63:16]};
        iptr   <= iptr + 1'd1;
        iwidx  <= iwidx + 1'd1;
        istate <= (iwidx == 2'd3) ? I_REQ : I_WORD;
      end

      default: istate <= I_IDLE;
    endcase

    if (clear) begin
      in_full <= 0;
    end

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
