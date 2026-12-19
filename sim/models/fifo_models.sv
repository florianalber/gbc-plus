// Simulation models of the Intel dual clock FIFOs the core uses (dcfifo, dcfifo_mixed_widths),
// "show ahead" off. The write pointer reaches the read side through three flip-flops and the
// other way round, as with the delay pipes of the originals.
// Without overflow or underflow checking the pointers simply move on, as in the FPGA: an
// overflow overwrites words that were not read yet and is reported each time (lost data).

module dcfifo_mixed_widths #(
  parameter lpm_width    = 8,
  parameter lpm_width_r  = 8,
  parameter lpm_numwords = 4,
  parameter lpm_widthu   = 2,
  parameter lpm_widthu_r = 2,
  parameter lpm_showahead = "OFF",
  parameter lpm_type = "dcfifo_mixed_widths",
  parameter intended_device_family = "Cyclone V",
  parameter overflow_checking = "ON",
  parameter underflow_checking = "ON",
  parameter use_eab = "ON",
  parameter rdsync_delaypipe = 5,
  parameter wrsync_delaypipe = 5,
  parameter write_aclr_synch = "OFF",
  parameter read_aclr_synch = "OFF",
  parameter clocks_are_synchronized = "FALSE",
  parameter add_usedw_msb_bit = "OFF"
) (
  input      [lpm_width-1:0]    data,
  input                         rdclk,
  input                         rdreq,
  input                         wrclk,
  input                         wrreq,
  input tri0                    aclr,
  output reg [lpm_width_r-1:0]  q,
  output                        rdempty,
  output                        rdfull,
  output     [lpm_widthu_r-1:0] rdusedw,
  output                        wrempty,
  output                        wrfull,
  output     [lpm_widthu-1:0]   wrusedw,
  output     [1:0]              eccstatus
);
  // kept in units of the narrower side, the low part of a wide word goes first
  localparam UW = (lpm_width < lpm_width_r) ? lpm_width : lpm_width_r;
  localparam NW = lpm_width / UW;
  localparam NR = lpm_width_r / UW;
  localparam UNITS = lpm_numwords * NW;
  localparam PW = $clog2(UNITS) + 1;

  reg [UW-1:0] mem [0:(1<<(PW-1))-1];
  reg [PW-1:0] wptr = 0, rptr = 0;
  reg [PW-1:0] wptr_s1 = 0, wptr_s2 = 0, wptr_s3 = 0;
  reg [PW-1:0] rptr_s1 = 0, rptr_s2 = 0, rptr_s3 = 0;
  reg          underflow_seen = 0;
  // for the report only: how many words were written and read since the start
  reg [31:0]   wr_total = 0, rd_total = 0;
  wire         lost = ($signed(wr_total - rd_total) + NW > UNITS);

  wire [PW-1:0] used_w = wptr - rptr_s3;
  wire [PW-1:0] used_r = wptr_s3 - rptr;

  assign wrfull    = (used_w + PW'(NW) > PW'(UNITS));
  assign wrempty   = (used_w == 0);
  assign rdempty   = (used_r < PW'(NR));
  assign rdfull    = (used_r >= PW'(UNITS));
  assign wrusedw   = lpm_widthu'(used_w / NW);
  assign rdusedw   = lpm_widthu_r'(used_r / NR);
  assign eccstatus = 2'b00;

  always @(posedge wrclk or posedge aclr) begin
    if (aclr) begin
      wptr <= 0; rptr_s1 <= 0; rptr_s2 <= 0; rptr_s3 <= 0; wr_total <= 0;
    end else begin
      rptr_s1 <= rptr; rptr_s2 <= rptr_s1; rptr_s3 <= rptr_s2;
      if (wrreq) begin
        if (wrfull) begin
          // with overflow checking the FIFO drops the word (the RTC FIFO lives on that); without,
          // it overwrites words that were not read yet
          if (overflow_checking == "OFF") begin
            // (after an unguarded read from the empty FIFO "full" means nothing, see below)
            if (lost) $display("[%0t] FIFO OVERFLOW in %m", $time);
            wr_total <= wr_total + NW;
            for (int k = 0; k < NW; k++) mem[(PW-1)'(wptr + PW'(k))] <= data[k*UW +: UW];
            wptr <= wptr + PW'(NW);
          end
        end else begin
          for (int k = 0; k < NW; k++) mem[(PW-1)'(wptr + PW'(k))] <= data[k*UW +: UW];
          wptr <= wptr + PW'(NW);
          wr_total <= wr_total + NW;
        end
      end
    end
  end

  always @(posedge rdclk or posedge aclr) begin
    if (aclr) begin
      rptr <= 0; wptr_s1 <= 0; wptr_s2 <= 0; wptr_s3 <= 0; rd_total <= 0;
    end else begin
      wptr_s1 <= wptr; wptr_s2 <= wptr_s1; wptr_s3 <= wptr_s2;
      if (rdreq) begin
        if (rdempty && underflow_checking != "OFF") begin
          // guarded: the read is ignored
        end else begin
          // Unguarded, a read from an empty FIFO moves the read pointer past the write pointer:
          // the FIFO then looks full of old words until the pointers meet again. The
          // data_unloader of this core lives on exactly that (it asks for its second word at
          // once and spins through old words until the real one has arrived).
          if (rdempty && !underflow_seen) begin
            underflow_seen <= 1;
            $display("[%0t] note: FIFO read while empty in %m (reported once)", $time);
          end
          for (int k = 0; k < NR; k++) q[k*UW +: UW] <= mem[(PW-1)'(rptr + PW'(k))];
          rptr <= rptr + PW'(NR);
          rd_total <= rd_total + NR;
        end
      end
    end
  end
endmodule

module dcfifo #(
  parameter lpm_width    = 8,
  parameter lpm_numwords = 4,
  parameter lpm_widthu   = 2,
  parameter lpm_showahead = "OFF",
  parameter lpm_type = "dcfifo",
  parameter intended_device_family = "Cyclone V",
  parameter overflow_checking = "ON",
  parameter underflow_checking = "ON",
  parameter use_eab = "ON",
  parameter rdsync_delaypipe = 5,
  parameter wrsync_delaypipe = 5,
  parameter write_aclr_synch = "OFF",
  parameter read_aclr_synch = "OFF",
  parameter clocks_are_synchronized = "FALSE",
  parameter add_usedw_msb_bit = "OFF"
) (
  input  [lpm_width-1:0]  data,
  input                   rdclk,
  input                   rdreq,
  input                   wrclk,
  input                   wrreq,
  input tri0              aclr,
  output [lpm_width-1:0]  q,
  output                  rdempty,
  output                  rdfull,
  output [lpm_widthu-1:0] rdusedw,
  output                  wrempty,
  output                  wrfull,
  output [lpm_widthu-1:0] wrusedw,
  output [1:0]            eccstatus
);
  dcfifo_mixed_widths #(
    .lpm_width(lpm_width), .lpm_width_r(lpm_width), .lpm_numwords(lpm_numwords),
    .lpm_widthu(lpm_widthu), .lpm_widthu_r(lpm_widthu),
    .overflow_checking(overflow_checking), .underflow_checking(underflow_checking)
  ) f (.*);
endmodule
