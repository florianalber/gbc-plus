// Which picture of video.json ("scaler_modes") the Pocket's scaler is told to show.
//
// SPDX-License-Identifier: GPL-3.0-or-later
//
// The core draws three pictures: the game alone, the game inside a Super Game Boy border
// (GB core) and the game with a margin. video.json lists each of them twice. The second
// ones are for "Fill Screen": the same picture, stretched over the whole TV (16:9) while
// the Pocket sits in the Dock, and over the Pocket's own screen, which only the border does
// not fill already. The Pocket knows itself whether it is docked (video.json,
// "dock_aspect_w"), so the core only has to name the slot.
//
// tests/menu checks these numbers against video.json, tests/video the choice.

`default_nettype none

module scaler_slot #(
    parameter ISGBC = 1
) (
    input  wire        border,   // a Super Game Boy border is shown: 256x224
    input  wire        margin,   // the margin is on: 200x180
    input  wire        fill,     // "Fill Screen"
    output wire [10:0] slot
);

  localparam [10:0] SLOT_GAME   = 11'd0;                   // 160x144
  localparam [10:0] SLOT_BORDER = 11'd1;                   // 256x224, GB core
  localparam [10:0] SLOT_MARGIN = ISGBC ? 11'd1 : 11'd2;   // 200x180
  localparam [10:0] SLOT_FILL   = ISGBC ? 11'd2 : 11'd3;   // from here on: the same, filled

  wire [10:0] picture = border ? SLOT_BORDER : margin ? SLOT_MARGIN : SLOT_GAME;
  assign slot = fill ? picture + SLOT_FILL : picture;

endmodule

`default_nettype wire
