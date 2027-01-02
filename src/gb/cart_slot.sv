// The pins of the cartridge slot: who drives them, and with what.
//
// On a Game Boy cartridge bank 3 is A0-A7, bank 2 is A8-A15, bank 1 is D0-D7, bank 0 is
// {PHI, /WR, /RD, /CS} and pin 30 is /RES. A direction of 1 means the Pocket drives the bank.
//
// Three users share the slot:
//   - Play Cartridge (physical): the bus master that copies the ROM and the save (bm_*), then
//     the game's own accesses (cart_*).
//   - The tilt bridge (edb_own): it speaks the Game Boy Advance bus to an EverDrive GBA PRO.
//   - A game from the SD card. It has no use for the slot, except that a game with rumble sends
//     commands to a rumble cartridge (rumble_*).
//
// The slot has power in all three, because the link cable takes its 5 V from it (core.json,
// cartridge_adapter bit 30). So a game from the SD card can find any cartridge in the slot, also
// one with a save. Between budude2's 1.4.0 and this file the cartridge was out of reset then,
// PHI, /RD and /CS followed pins the core did not drive, and a rumble command pulled /WR low
// while A8-A15 and the data were not driven either: a write to an address nobody chose.
//
// Now, for a game from the SD card:
//   - The slot rests as in a core that does not use it (the APF template): address and data are
//     inputs, PHI, /WR, /RD and /CS are high, and cart_pin30_pwroff_reset is low, which lets the
//     Pocket hold /RES of a Game Boy cartridge low. Its mapper then ignores the bus and keeps
//     its RAM closed.
//   - A rumble command drives the whole address for as long as it lasts: A1 carries the bit the
//     rumble cartridge takes at the end of /WR (a DS Rumble Pak has only /WR and AD1 wired),
//     A0 and A2-A7 are low and A8-A15 high. To a Game Boy cartridge that is a write to FF00 or
//     FF02 with /CS high, which no mapper decodes as a register or as RAM. So a cartridge that
//     does not obey /RES keeps its registers and its save as well.
//
// With Play Cartridge the pins carry what they did before, with one exception: rumble commands
// are gone there. The game's cartridge is in the slot, not a rumble cartridge. A game with
// rumble on its own cartridge (the emulated mapper follows its registers) made the core pull
// /WR low between the game's accesses, with the address the CPU had on the bus at that moment
// and no data. While the CPU reads its program that address is below 8000, where a mapper has
// its registers.
//
// The idle state and the reset are from Jello's pull request 102 for budude2/openfpga-GBC.
module cart_slot (
  input  wire        physical,        // Play Cartridge
  input  wire        edb_own,         // the tilt bridge has the slot

  // tilt bridge, Game Boy Advance bus
  input  wire [15:0] edb_ad_out,
  input  wire        edb_ad_oe,
  input  wire [7:0]  edb_ahi_out,
  input  wire        edb_ahi_oe,
  input  wire        edb_cs_n,
  input  wire        edb_rd_n,
  input  wire        edb_wr_n,
  input  wire        edb_cs2_n,

  // bus master: copy of the ROM and of the save, replay of the mapper registers
  input  wire        bm_busy,
  input  wire [15:0] bm_a,
  input  wire        bm_phi,
  input  wire        bm_wr_n,
  input  wire        bm_rd_n,
  input  wire        bm_cs_n,
  input  wire [7:0]  bm_dout,
  input  wire        bm_dout_en,

  // the game's accesses to its cartridge
  input  wire        cart_access,
  input  wire        cart_wr,
  input  wire        cart_stb,
  input  wire        cart_phi,
  input  wire        cart_cs_n,
  input  wire [15:0] cart_a,
  input  wire [7:0]  cart_dout,

  // rumble command (rumbler.sv)
  input  wire        rumble_active,
  input  wire        rumble_wr_n,
  input  wire        rumble_bit,

  inout  wire [7:0]  cart_tran_bank3,
  output wire        cart_tran_bank3_dir,
  inout  wire [7:0]  cart_tran_bank2,
  output wire        cart_tran_bank2_dir,
  inout  wire [7:0]  cart_tran_bank1,
  output wire        cart_tran_bank1_dir,
  inout  wire [7:4]  cart_tran_bank0,
  output wire        cart_tran_bank0_dir,
  inout  wire        cart_tran_pin30,
  output wire        cart_tran_pin30_dir,
  output wire        cart_pin30_pwroff_reset,
  inout  wire        cart_tran_pin31,
  output wire        cart_tran_pin31_dir
);

wire rumble     = ~physical & rumble_active;
wire data_drive = bm_busy ? bm_dout_en : (cart_access & cart_wr);

assign cart_tran_bank3     = edb_own     ? (edb_ad_oe ? edb_ad_out[7:0] : 8'hzz)
                           : !physical   ? (rumble ? {6'd0, rumble_bit, 1'b0} : 8'hzz)
                           : bm_busy     ? bm_a[7:0]
                           : cart_access ? cart_a[7:0] : {6'hzz, 1'b0, 1'bz};
assign cart_tran_bank3_dir = edb_own ? edb_ad_oe : (physical | rumble);

assign cart_tran_bank2     = edb_own     ? (edb_ad_oe ? edb_ad_out[15:8] : 8'hzz)
                           : !physical   ? (rumble ? 8'hFF : 8'hzz)
                           : bm_busy     ? bm_a[15:8] : cart_a[15:8];
assign cart_tran_bank2_dir = edb_own ? edb_ad_oe : (physical | rumble);

assign cart_tran_bank1     = edb_own     ? (edb_ahi_oe ? edb_ahi_out : 8'hzz)
                           : !physical   ? 8'hzz
                           : !data_drive ? 8'hzz : bm_busy ? bm_dout : cart_dout;
assign cart_tran_bank1_dir = edb_own ? edb_ahi_oe : (physical & data_drive);

// {PHI, /WR, /RD, /CS}
assign cart_tran_bank0     = edb_own     ? {1'b0, edb_wr_n, edb_rd_n, edb_cs_n}
                           : !physical   ? {1'b1, ~rumble | rumble_wr_n, 2'b11}
                           : bm_busy     ? {bm_phi, bm_wr_n, bm_rd_n, bm_cs_n}
                           : {cart_phi,
                              cart_access ? ~(cart_wr & cart_stb)  : 1'b1,
                              cart_access ? ~(~cart_wr & cart_stb) : 1'b1,
                              cart_access ? cart_cs_n : 1'b1};
assign cart_tran_bank0_dir = 1'b1;

// Pin 30 is /RES of a Game Boy cartridge and /CS2 (save memory, tilt registers) of a Game Boy
// Advance one. Only the bridge drives it. While cart_pin30_pwroff_reset is low the Pocket pulls
// /RES of a Game Boy cartridge low by a circuit of its own.
assign cart_tran_pin30         = edb_own ? edb_cs2_n : 1'b0;
assign cart_tran_pin30_dir     = edb_own;
assign cart_pin30_pwroff_reset = physical | edb_own;

assign cart_tran_pin31     = 1'bz;
assign cart_tran_pin31_dir = 1'b0;

endmodule
