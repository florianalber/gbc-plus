// Link hold, as in GBA Plus: while the game exchanges bytes with another console, and for
// about a second after the last byte, fast forward, slow motion and rewind rest.
//
// SPDX-License-Identifier: GPL-3.0-or-later
//
// A rewind snapshot stops the core for some milliseconds, four times a second. A byte on the
// link cable takes one millisecond. When the other console gives the clock, it does not wait:
// a byte it sends during such a stop never arrives, and the two games lose step. Fast forward
// and slow motion change the pace of one side only, and a step back takes one side to a point
// the other has left.
//
// "partner" comes from link.v. Without a cable it never rises, so a game played alone keeps
// everything.

`default_nettype none

module link_hold #(
    parameter [5:0] FRAMES = 6'd63   // frames the hold outlasts the last byte
) (
    input  wire clk,
    input  wire reset,
    input  wire partner,             // a byte was exchanged with another console
    input  wire frame,               // one pulse per frame of game time
    output reg  hold = 1'b0
);

    reg [5:0] count = 6'd0;

    always @(posedge clk) begin
        hold <= partner | (|count);
        if (reset) begin
            count <= 6'd0;
            hold  <= 1'b0;
        end else if (partner)
            count <= FRAMES;
        else if (frame && |count)
            count <= count - 6'd1;
    end

endmodule

`default_nettype wire
