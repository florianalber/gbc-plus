// One clock each time the Pocket tells the time of day, for play_clock.sv.
//
// SPDX-License-Identifier: GPL-3.0-or-later
//
// core_bridge_cmd raises rtc_valid with the first "Real-time Clock Data" command (0x0090)
// and leaves it high; the save of a cartridge with a clock uses it that way. play_clock sets
// its clock and begins a new second while its rtc_valid is high, so it must see one clock
// only: the first time, and again whenever the Pocket tells another time. The words of the
// command change together with rtc_valid and stand still from then on.

`default_nettype none

module time_told (
    input  wire        clk,
    input  wire        rtc_valid,
    input  wire [31:0] rtc_epoch_seconds,
    output reg         told = 1'b0
);

  reg        valid_d = 1'b0;
  reg [31:0] epoch_d = 32'd0;

  always @(posedge clk) begin
    valid_d <= rtc_valid;
    epoch_d <= rtc_epoch_seconds;
    told    <= rtc_valid && (!valid_d || rtc_epoch_seconds != epoch_d);
  end

endmodule

`default_nettype wire
