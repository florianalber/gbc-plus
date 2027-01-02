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
//
// Mirror (slot 62, the ring then has 62): while mirror_en is high, a save for
// the Pocket is also copied into PSRAM on its way out. The Pocket keeps the
// Memories of a physical cartridge only until the core is closed, so the core
// writes that copy to a file of its own on the SD card (mem_mirror.sv), which
// reads it through the rd_* port.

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
    output reg  [2:0]  level = 0,   // for the indicator: snapshots left to step back to, 0 (none) .. 7 (all 62)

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

    // mirror of the Pocket's saves
    input  wire        mirror_en,   // copy the next save for the Pocket (sampled at its start)
    output reg         mirror_ready = 0, // a copy waits to be written to the SD card
    output wire [18:0] mirror_bytes,
    input  wire        mirror_written,   // it has been written (or that failed): let go of it
    input  wire        rd_en,       // read port for the writer: byte address, 16 bits, held
    input  wire [18:0] rd_addr,     //   for a fixed number of clocks (data_unloader)
    output reg  [15:0] rd_data,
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
  localparam [SLOTS_LOG2-1:0] INBOX  = 6'd63;  // the Pocket's loads
  localparam [SLOTS_LOG2-1:0] MIRROR = 6'd62;  // copy of the last save for the Pocket
  localparam [SLOTS_LOG2-1:0] LAST   = 6'd61;  // the ring is slots 0..61
  localparam [SLOTS_LOG2:0]   RING   = 7'd62;

  reg [SLOTS_LOG2-1:0] head = 0;   // next slot to write
  reg [SLOTS_LOG2:0]   count = 0;  // valid snapshots, ending at head-1

  function [SLOTS_LOG2-1:0] prev(input [SLOTS_LOG2-1:0] s);
    prev = (s == 0) ? LAST : s - 1'd1;
  endfunction

  // The newest snapshot is the picture that stands, so one alone leaves nothing to go back to.
  always @(posedge clk)
    level <= count >= 7'd55 ? 3'd7 : count >= 7'd46 ? 3'd6 : count >= 7'd38 ? 3'd5 :
             count >= 7'd29 ? 3'd4 : count >= 7'd20 ? 3'd3 : count >= 7'd11 ? 3'd2 :
             count >= 7'd2  ? 3'd1 : 3'd0;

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
  // mirror
  localparam [2:0] M_IDLE = 0, M_WORD = 1, M_GAP = 2, M_WAIT = 3, M_ACK = 4;
  reg [2:0]  mstate = M_IDLE;
  reg        m_cap = 0;            // the running save for the Pocket is being copied
  reg        m_seen = 0;           // ... and gb_savestates has started it
  reg        m_ack = 0, m_ackd = 0;
  reg [SLOT_WORDS_LOG2-1:0] mptr;
  reg [63:0] mdata;
  reg [1:0]  mwidx;
  assign mirror_bytes = {mptr, 1'b0};

  // read port
  localparam [1:0] R_IDLE = 0, R_GAP = 1, R_WAIT = 2;
  reg [1:0]  rstate = R_IDLE;
  reg        rd_en_1 = 0, rd_pend = 0;

  wire apf_wants = apf_save | apf_load | pend_save | apf_active | in_run | in_full | mirror_ready;
  wire ring_free  = (state != WORD_GAP) && (state != WORD_WAIT);   // the ring has no access outstanding
  wire inbox_free = (istate != I_GAP) && (istate != I_WAIT);
  wire mirror_free = (mstate != M_GAP) && (mstate != M_WAIT) && (rstate == R_IDLE);
  wire ps_free = ring_free && mirror_free;

  assign gb_dout  = active ? data : apf_dout;
  assign gb_ack   = active ? my_ack : m_cap ? m_ack : (apf_ack & ~in_run);
  assign apf_req  = in_run ? in_req : (gb_req & ~active);
  assign apf_busy = in_run | (gb_busy & ~active);

  reg issued;   // one PSRAM access may start per clock; the ring, inbox, mirror and read port take turns

  always @(posedge clk) begin
    issued = 0;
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
            if (mirror_en && !mirror_ready) begin
              m_cap  <= 1;
              m_seen <= 0;
              mptr   <= 0;
            end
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
      end else if (~ps_busy && !in_run && mirror_free) begin
        issued = 1;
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

      I_WORD: if (~ps_busy && ring_free && mirror_free && !rd_pend && !issued) begin
        issued = 1;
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

    // ---- mirror: copies a save for the Pocket on its way out
    m_ack <= 0;
    if (apf_ack) m_ackd <= 1;
    if (m_cap && gb_busy) m_seen <= 1;
    case (mstate)
      M_IDLE: if (m_cap && gb_req) begin
        mdata  <= gb_din;
        mwidx  <= 0;
        m_ackd <= 0;
        mstate <= M_WORD;
      end else if (m_cap && m_seen && !gb_busy) begin
        m_cap        <= 0;
        mirror_ready <= (mptr != 0);
      end

      M_WORD: if (~ps_busy && ring_free && inbox_free && rstate == R_IDLE && !issued) begin
        issued = 1;
        ps_chip  <= MIRROR[5];
        ps_bank  <= MIRROR[4];
        ps_addr  <= {MIRROR[3:0], mptr};
        ps_wdata <= mdata[15:0];
        ps_write <= 1;
        mstate   <= M_GAP;
      end

      M_GAP: mstate <= M_WAIT;

      M_WAIT: if (~ps_busy) begin
        mdata  <= {16'h0, mdata[63:16]};
        mptr   <= mptr + 1'd1;
        mwidx  <= mwidx + 1'd1;
        mstate <= (mwidx == 2'd3) ? M_ACK : M_WORD;
      end

      // the Pocket has taken the word as well: now gb_savestates may go on
      M_ACK: if (m_ackd | apf_ack) begin
        m_ack  <= 1;
        mstate <= M_IDLE;
      end

      default: mstate <= M_IDLE;
    endcase
    if (mirror_written) mirror_ready <= 0;

    // ---- read port for the SD writer
    rd_en_1 <= rd_en;
    if (rd_en & ~rd_en_1) rd_pend <= 1;
    case (rstate)
      R_IDLE: if (rd_pend && ~ps_busy && ring_free && inbox_free && mstate != M_GAP && mstate != M_WAIT
                  && !issued) begin
        issued = 1;
        ps_chip <= MIRROR[5];
        ps_bank <= MIRROR[4];
        ps_addr <= {MIRROR[3:0], rd_addr[18:1]};
        ps_read <= 1;
        rd_pend <= 0;
        rstate  <= R_GAP;
      end
      R_GAP: rstate <= R_WAIT;
      R_WAIT: if (ps_ravail) begin
        rd_data <= ps_rdata;
        rstate  <= R_IDLE;
      end
      default: rstate <= R_IDLE;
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
