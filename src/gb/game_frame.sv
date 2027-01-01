// One pulse per frame of game time: 70224 periods of the Game Boy's 4.19 MHz clock.
//
// SPDX-License-Identifier: GPL-3.0-or-later
//
// Counted from the clock enable of the core, so it follows fast forward and slow motion and
// stands still while the core does. Unlike the LCD's vertical sync it also runs while the
// game has the LCD switched off, as it is for a moment after a soft reset.

`default_nettype none

module game_frame #(
    parameter PERIOD = 70224         // 456 dots in 154 lines
) (
    input  wire clk,
    input  wire ce,                  // 4.19 MHz clock enable (speedcontrol)
    output reg  frame = 1'b0
);

    reg [16:0] div = 17'd0;

    always @(posedge clk) begin
        frame <= 1'b0;
        if (ce) begin
            if (div == PERIOD - 1) begin
                div   <= 17'd0;
                frame <= 1'b1;
            end else
                div <= div + 17'd1;
        end
    end

endmodule

`default_nettype wire
