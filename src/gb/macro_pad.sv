// The buttons the game sees: the pad's, or the macro's while one plays (macro_player.sv).
//
// SPDX-License-Identifier: GPL-3.0-or-later
//
//   pad, joystick  {start, select, B, A, up, down, left, right}, as gb.v and sgb.v take them
//   keys           {L, R, down, up, left, right, start, select, B, A}, the order of the macro
//                  file; the Game Boy has no L and R

`default_nettype none

module macro_pad (
    input  wire [7:0] pad,
    input  wire       active,        // a macro plays: the pad is ignored
    input  wire [9:0] keys,
    output wire [7:0] joystick
);

    wire [7:0] macro = {keys[3], keys[2], keys[1], keys[0], keys[6], keys[7], keys[5], keys[4]};

    assign joystick = active ? macro : pad;

endmodule

`default_nettype wire
