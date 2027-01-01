// scaler_slot: which entry of video.json the Pocket is told to show, for both cores and
// every combination of Super Game Boy border, margin and Fill Screen.
//
// video.json, "scaler_modes" (tests/menu checks that the files say the same):
//   GBC core  0 game, 1 margin,           2 game filled, 3 margin filled
//   GB core   0 game, 1 border, 2 margin, 3 game filled, 4 border filled, 5 margin filled
`timescale 1ns/1ps

module tb_scaler_slot;
  reg border = 0, margin = 0, fill = 0;
  wire [10:0] gbc, gb;
  scaler_slot #(.ISGBC(1)) s_gbc (.border(border), .margin(margin), .fill(fill), .slot(gbc));
  scaler_slot #(.ISGBC(0)) s_gb  (.border(border), .margin(margin), .fill(fill), .slot(gb));

  integer errors = 0, i;
  task expect_slots(input b, input m, input f, input integer want_gbc, input integer want_gb, input [8*40-1:0] what);
    begin
      border = b; margin = m; fill = f; #1;
      if (gbc !== want_gbc || gb !== want_gb) begin
        errors = errors + 1;
        $display("FAIL: %0s: GBC slot %0d (expected %0d), GB slot %0d (expected %0d)", what, gbc, want_gbc, gb, want_gb);
      end else $display("ok:   %0s: GBC slot %0d, GB slot %0d", what, gbc, gb);
    end
  endtask

  initial begin
    //           border margin fill  GBC GB
    expect_slots(0,     0,     0,    0,  0, "game");
    expect_slots(0,     1,     0,    1,  2, "margin");
    expect_slots(0,     0,     1,    2,  3, "game, Fill Screen");
    expect_slots(0,     1,     1,    3,  5, "margin, Fill Screen");
    // a Super Game Boy border takes the place of the margin. The GBC core never shows one:
    // its menu has no entry for it, and the old bits select slot 1 there as they always did.
    expect_slots(1,     0,     0,    1,  1, "border");
    expect_slots(1,     1,     0,    1,  1, "border and margin");
    expect_slots(1,     0,     1,    3,  4, "border, Fill Screen");
    expect_slots(1,     1,     1,    3,  4, "border and margin, Fill Screen");
    // nothing but the slot number: the command bits below it stay zero in core_top
    for (i = 0; i < 8; i = i + 1) begin
      {border, margin, fill} = i[2:0]; #1;
      if (gbc > 3 || gb > 5) begin errors = errors + 1; $display("FAIL: a slot video.json does not have"); end
    end
    if (errors == 0) $display("PASS"); else $display("FAILED (%0d)", errors);
    $finish;
  end
endmodule
