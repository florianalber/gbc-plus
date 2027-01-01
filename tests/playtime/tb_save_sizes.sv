// save_handler: the table of file sizes. The Pocket reads from it how many bytes of the save
// and of the play time record to write when the core is left. Both entries must be written
// again and again (the Pocket writes to the table as well), a physical cartridge has neither
// file, and the size of the save must not depend on the entry next to it.
//
// The loaders of the save are not part of this: they are replaced by empty modules.
`timescale 1ns/1ps

module data_loader #(parameter ADDRESS_MASK_UPPER_4 = 0, ADDRESS_SIZE = 28, WRITE_MEM_CLOCK_DELAY = 0,
                     WRITE_MEM_EN_CYCLE_LENGTH = 0, OUTPUT_WORD_SIZE = 1) (
  input wire clk_74a, clk_memory, bridge_wr, bridge_endian_little,
  input wire [31:0] bridge_addr, bridge_wr_data,
  output wire write_en, output wire [ADDRESS_SIZE-1:0] write_addr, output wire [8*OUTPUT_WORD_SIZE-1:0] write_data);
  assign write_en = 0; assign write_addr = 0; assign write_data = 0;
endmodule
module data_unloader #(parameter ADDRESS_MASK_UPPER_4 = 0, ADDRESS_SIZE = 28, READ_MEM_CLOCK_DELAY = 0,
                       INPUT_WORD_SIZE = 1) (
  input wire clk_74a, clk_memory, bridge_rd, bridge_endian_little,
  input wire [31:0] bridge_addr, output wire [31:0] bridge_rd_data,
  output wire read_en, output wire [ADDRESS_SIZE-1:0] read_addr, input wire [8*INPUT_WORD_SIZE-1:0] read_data);
  assign bridge_rd_data = 0; assign read_en = 0; assign read_addr = 0;
endmodule
module RTC_loader (
  input wire clk_sys, reset, external_reset_s, cart_download, RTC_valid, wr_in,
  output wire loading_done, input wire [16:0] addr_in, input wire [15:0] data_in,
  output wire [16:0] addr_out, output wire [15:0] data_out, output wire wr_out);
  assign loading_done = 1; assign addr_out = 0; assign data_out = 0; assign wr_out = 0;
endmodule

module tb_save_sizes;
  reg clk = 0; always #5 clk = ~clk;
  reg reset = 1, has_save = 0, raw = 0, rtc = 0;
  reg [7:0] mask = 0;

  wire [9:0]  a8, a10;
  wire        w8, w10;
  wire [31:0] d8, d10;

  // the slot "Play Time" is entry 8 of the GBC core's data.json and entry 10 of the GB core's
  save_handler #(.PLAYTIME_INDEX(8)) gbc (.clk_74a(clk), .clk_sys(clk), .reset(reset), .external_reset_s(1'b0),
    .pll_core_locked(1'b1), .bridge_rd(1'b0), .bridge_wr(1'b0), .bridge_endian_little(1'b0),
    .bridge_addr(32'd0), .bridge_wr_data(32'd0), .bridge_rd_data(),
    .datatable_addr(a8), .datatable_wren(w8), .datatable_data(d8), .datatable_q(32'd0),
    .bk_wr(), .bk_rtc_wr(), .bk_addr(), .bk_data(), .bk_q(16'd0),
    .cart_has_save(has_save), .raw_mode(raw), .ram_mask_file(mask), .cart_download(1'b0),
    .RTC_timestampOut(32'd0), .RTC_savedtimeOut(48'd0), .RTC_inuse(rtc), .RTC_valid(1'b0),
    .loaded_save_size(), .loading_done());
  save_handler #(.PLAYTIME_INDEX(10)) gb (.clk_74a(clk), .clk_sys(clk), .reset(reset), .external_reset_s(1'b0),
    .pll_core_locked(1'b1), .bridge_rd(1'b0), .bridge_wr(1'b0), .bridge_endian_little(1'b0),
    .bridge_addr(32'd0), .bridge_wr_data(32'd0), .bridge_rd_data(),
    .datatable_addr(a10), .datatable_wren(w10), .datatable_data(d10), .datatable_q(32'd0),
    .bk_wr(), .bk_rtc_wr(), .bk_addr(), .bk_data(), .bk_q(16'd0),
    .cart_has_save(has_save), .raw_mode(raw), .ram_mask_file(mask), .cart_download(1'b0),
    .RTC_timestampOut(32'd0), .RTC_savedtimeOut(48'd0), .RTC_inuse(rtc), .RTC_valid(1'b0),
    .loaded_save_size(), .loading_done());

  // the table as the Pocket would find it, and how often each word was written
  reg [31:0] table8 [0:1023], table10 [0:1023];
  integer    n8 [0:1023], n10 [0:1023];
  integer    i, errors = 0;
  always @(posedge clk) begin
    if (w8)  begin table8[a8]   <= d8;  n8[a8]   = n8[a8] + 1;   end
    if (w10) begin table10[a10] <= d10; n10[a10] = n10[a10] + 1; end
  end
  task clear;
    begin for (i = 0; i < 1024; i = i + 1) begin table8[i] = 32'hDEAD0000 + i; table10[i] = 32'hDEAD0000 + i; n8[i] = 0; n10[i] = 0; end end
  endtask

  task expect_sizes(input [31:0] save, input [31:0] playtime, input [8*48-1:0] what);
    integer others;
    begin
      clear;
      repeat (40) @(posedge clk);
      #1;
      others = 0;
      for (i = 0; i < 1024; i = i + 1) begin
        if (i != 3 && i != 17 && n8[i]  != 0) others = others + 1;
        if (i != 3 && i != 21 && n10[i] != 0) others = others + 1;
      end
      if (table8[3] !== save || table8[17] !== playtime || table10[3] !== save || table10[21] !== playtime ||
          n8[3] < 15 || n8[17] < 15 || n10[3] < 15 || n10[21] < 15 || others != 0) begin
        errors = errors + 1;
        $display("FAIL: %0s: GBC save %0d, play time %0d; GB save %0d, play time %0d; %0d other words written",
                 what, table8[3], table8[17], table10[3], table10[21], others);
      end else $display("ok:   %0s: save %0d bytes, play time %0d bytes", what, save, playtime);
    end
  endtask

  initial begin
    // in reset nothing is written
    clear;
    repeat (20) @(posedge clk);
    #1;
    if (w8 || w10 || n8[3] != 0 || n8[17] != 0) begin errors = errors + 1; $display("FAIL: the table is written in reset"); end
    else $display("ok:   nothing written in reset");
    @(negedge clk) reset = 0;

    expect_sizes(0, 16, "game without a save");
    has_save = 1; mask = 8'h0F;
    expect_sizes(8192, 16, "8 KB save");
    mask = 8'h3F; rtc = 1;
    expect_sizes(32768 + 16, 16, "32 KB save with a clock");
    mask = 8'hFF; rtc = 0;
    expect_sizes(131072, 16, "128 KB save");
    // a physical cartridge: the core is told it has no save file, and there is no play time file
    raw = 1; has_save = 0;
    expect_sizes(0, 0, "physical cartridge");
    raw = 0; has_save = 1; mask = 8'h01;
    expect_sizes(512, 16, "back to a file, 512 bytes");

    // a reset in between: the entries come back with the right sizes, none at the other's place
    @(negedge clk) reset = 1; repeat (3) @(posedge clk); @(negedge clk) reset = 0;
    expect_sizes(512, 16, "after a reset");
    for (i = 0; i < 50; i = i + 1) begin
      @(negedge clk) reset = 1; repeat (1 + i % 3) @(posedge clk); @(negedge clk) reset = 0;
      repeat (i % 5) @(posedge clk);
    end
    expect_sizes(512, 16, "after 50 short resets");

    if (errors == 0) $display("PASS"); else $display("FAILED (%0d)", errors);
    $finish;
  end
endmodule
