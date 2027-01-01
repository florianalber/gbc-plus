// The time of day from the Pocket to the text, through the core's own command engine:
// core_bridge_cmd.v takes the command "Real-time Clock Data" (0x0090), time_told.sv makes one
// clock of it and play_clock.sv counts on from there. core_bridge_cmd leaves rtc_valid high
// after the first command, and a play_clock that saw it high all the time would stand still:
// this test fails if the clock, the session time or the total do not move on after the command.
// A second is 64 clocks here.
`timescale 1ns/1ps

module mf_datatable (input [9:0] address_a, address_b, input clock_a, clock_b,
                     input [31:0] data_a, data_b, input wren_a, wren_b, output [31:0] q_a, q_b);
  assign q_a = 0;
  assign q_b = 0;
endmodule

module synch_3 (input i, output reg o, input clk);
  always @(posedge clk) o <= i;
endmodule

module tb_pocket_time;
  localparam HZ = 64;

  reg clk = 0; always #5 clk = ~clk;
  reg  [31:0] addr = 0, wdata = 0;
  reg         rd = 0, wr = 0, running = 0;
  reg  [1:0]  mode = 1;
  wire [31:0] cmd_q, pt_q, epoch, date, tod;
  wire        valid, told;
  wire [2:0]  len;
  wire [23:0] txt;

  core_bridge_cmd bridge (
    .clk(clk), .bridge_endian_little(1'b0), .bridge_addr(addr), .bridge_rd(rd), .bridge_rd_data(cmd_q),
    .bridge_wr(wr), .bridge_wr_data(wdata),
    .status_boot_done(1'b1), .status_setup_done(1'b1), .status_running(1'b1),
    .dataslot_requestread_ack(1'b1), .dataslot_requestread_ok(1'b1),
    .dataslot_requestwrite_ack(1'b1), .dataslot_requestwrite_ok(1'b1),
    .rtc_epoch_seconds(epoch), .rtc_date_bcd(date), .rtc_time_bcd(tod), .rtc_valid(valid),
    .savestate_supported(1'b0), .savestate_addr(0), .savestate_size(0), .savestate_maxloadsize(0),
    .savestate_start_ack(1'b0), .savestate_start_busy(1'b0), .savestate_start_ok(1'b0), .savestate_start_err(1'b0),
    .savestate_load_ack(1'b0), .savestate_load_busy(1'b0), .savestate_load_ok(1'b0), .savestate_load_err(1'b0),
    .target_dataslot_read(1'b0), .target_dataslot_write(1'b0), .target_dataslot_getfile(1'b0),
    .target_dataslot_openfile(1'b0), .target_dataslot_id(16'd0), .target_dataslot_slotoffset(0),
    .target_dataslot_bridgeaddr(0), .target_dataslot_length(0), .target_buffer_param_struct(0),
    .target_buffer_resp_struct(0), .datatable_addr(10'd0), .datatable_wren(1'b0), .datatable_data(0));

  time_told tt (.clk(clk), .rtc_valid(valid), .rtc_epoch_seconds(epoch), .told(told));

  // as in core_top: the record of the total is at 0x8xxxxxxx
  play_clock #(.CLK_HZ(HZ), .REGION(4'h8)) dut (.clk(clk), .mode(mode), .rtc_valid(told), .rtc_time_bcd(tod[23:0]),
    .running(running), .bridge_wr(wr), .bridge_rd(rd), .bridge_addr(addr), .bridge_wr_data(wdata),
    .bridge_rd_data(pt_q), .disp_len(len), .disp_txt(txt));

  integer errors = 0, pulses = 0;
  always @(posedge clk) if (told) pulses = pulses + 1;

  task check(input ok, input [8*72-1:0] what);
    begin
      if (!ok) begin errors = errors + 1; $display("FAIL: %0s", what); end
      else $display("ok:   %0s", what);
    end
  endtask
  function [8*6-1:0] shown(input dummy);
    integer k; reg [3:0] c;
    begin
      shown = 0;
      for (k = 0; k < len; k = k + 1) begin
        c = txt[4*(5 - k) +: 4];
        shown = {shown[8*5-1:0], c == 4'd10 ? 8'h3A : {4'h3, c}};
      end
    end
  endfunction
  task secs(input integer n); begin repeat (n * HZ) @(negedge clk); end endtask
  task bw(input [31:0] a, input [31:0] d);
    begin @(negedge clk); addr = a; wdata = d; wr = 1; @(negedge clk); wr = 0; repeat (4) @(negedge clk); end
  endtask
  reg [31:0] got;
  task br(input [31:0] a);
    begin @(negedge clk); addr = a; rd = 1; @(negedge clk); rd = 0; repeat (4) @(negedge clk); got = cmd_q; end
  endtask
  // the Pocket: parameters, then the command, then it waits for "OK"
  task tell_time(input [31:0] seconds, input [31:0] date_bcd, input [31:0] time_bcd);
    integer n;
    begin
      bw(32'hF8000020, seconds); bw(32'hF8000024, date_bcd); bw(32'hF8000028, time_bcd);
      bw(32'hF8000000, {16'h434D, 16'h0090});
      got = 0;
      for (n = 0; n < 50 && got[31:16] != 16'h4F4B; n = n + 1) br(32'hF8000000);
      if (got[31:16] != 16'h4F4B) begin errors = errors + 1; $display("FAIL: command 0090 was not answered: %08x", got); end
    end
  endtask

  // registers without a start value in core_bridge_cmd.v; the chip starts them at 0
  initial begin bridge.tstate = 0; bridge.hstate = 0; bridge.host_cmd_start = 0; bridge.target_0 = 0; end

  initial begin
    secs(2);
    check(len == 0 && pulses == 0, "no clock before the Pocket has told the time");

    tell_time(32'd1830000000, 32'h20270101, 32'h00123450);
    check(valid === 1'b1 && pulses == 1, "the first command: rtc_valid stays high, one clock for play_clock");
    secs(1);
    check(shown(0) == "12:34", "clock shows 12:34");
    secs(12);
    check(shown(0) == "12:35" && pulses == 1, "12 seconds later it shows 12:35");
    running = 1; mode = 2; secs(61);
    check(shown(0) == "0:01", "the session time counts: 0:01 after 61 s");
    mode = 3; secs(1);
    check(shown(0) == "0:01", "the total counts along");
    mode = 1; secs(1);
    check(shown(0) == "12:36", "the clock went on meanwhile: 12:36");

    // the Pocket tells the time again: the clock follows, the play times do not start over
    tell_time(32'd1830003600, 32'h20270101, 32'h00133458);
    check(pulses == 2, "a second command with another time: one more clock");
    secs(1);
    check(shown(0) == "13:34", "clock shows 13:34");
    secs(2);
    check(shown(0) == "13:35", "and runs on: 13:35");
    mode = 2; secs(54);
    check(shown(0) == "0:02", "the session time kept its count: 0:02 after two minutes");

    // the same time once more changes nothing
    tell_time(32'd1830003600, 32'h20270101, 32'h00133458);
    check(pulses == 2, "the same time told again: no clock for play_clock");
    mode = 1; secs(1);
    check(shown(0) == "13:35", "the clock is not set back to 13:34");

    // a record loaded at 0x8xxxxxxx is taken, one at 0x7xxxxxxx (the cheats) is not
    running = 0;
    bw(32'h70000000, "PLAY"); bw(32'h70000004, 32'h00055500); bw(32'h70000008, ~32'h00055500); bw(32'h7000000C, 0);
    mode = 3; secs(1);
    check(shown(0) == "0:02", "a cheat file does not change the total");
    bw(32'h80000000, "PLAY"); bw(32'h80000004, 32'h00123456); bw(32'h80000008, ~32'h00123456); bw(32'h8000000C, 0);
    secs(1);
    check(shown(0) == "12:34", "the play time file is loaded at 0x80000000: 12:34");
    // and the commands of the Pocket (0xF8...) do not touch it
    tell_time(32'd1830007200, 32'h20270101, 32'h00143500);
    secs(1);
    check(shown(0) == "12:34" && pulses == 3, "a command leaves the total alone");

    if (errors == 0) $display("PASS"); else $display("FAILED (%0d)", errors);
    $finish;
  end
endmodule
