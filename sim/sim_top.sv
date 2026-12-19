// The Pocket around the core: core_top as it is built for the FPGA, with models of the memory
// chips on its pins. The clocks, the bridge (what the Pocket's firmware does) and the buttons
// come from sim_main.cpp.
`default_nettype none

module sim_top (
  input  wire        clk_74a,
  input  wire        clk_ram,     // 67.10886 MHz
  input  wire        clk_sys,     // 33.55443 MHz
  input  wire        clk_vid,     //  6.710885 MHz

  input  wire [31:0] bridge_addr,
  input  wire        bridge_rd,
  output wire [31:0] bridge_rd_data,
  input  wire        bridge_wr,
  input  wire [31:0] bridge_wr_data,

  input  wire [31:0] cont1_key,
  input  wire [31:0] cont2_key,

  output wire [23:0] video_rgb,
  output wire        video_de,
  output wire        video_vs,
  output wire        video_hs,

  output wire [15:0] audio_l,
  output wire [15:0] audio_r,

  // taps inside the core, for the test bench only
  output wire        running,        // the Game Boy is out of reset
  output wire        gb1_lcd_pix,    // a pixel of the first Game Boy's LCD stream
  output wire [14:0] gb1_lcd_data,
  output wire [1:0]  gb1_lcd_mode,
  output wire        gb1_lcd_on,
  output wire        gb1_ser_irq,    // a serial transfer of the first Game Boy is complete
  output wire [7:0]  gb1_ser_sb,
  output wire        gb1_ser_master,
  output wire [15:0] gb1_pc,
  output wire        gb2_lcd_pix,
  output wire [14:0] gb2_lcd_data,
  output wire [1:0]  gb2_lcd_mode,
  output wire        gb2_lcd_on,
  output wire        gb2_ser_irq,
  output wire [7:0]  gb2_ser_sb,
  output wire        gb2_ser_master,
  output wire [15:0] gb2_pc,
  output wire        view2
);

  tri1  [7:0]  cart_tran_bank3, cart_tran_bank2, cart_tran_bank1;
  tri1  [7:4]  cart_tran_bank0;
  tri1         cart_tran_pin30, cart_tran_pin31;
  tri1         port_tran_si, port_tran_so, port_tran_sck, port_tran_sd;
  wire         cart_tran_bank3_dir, cart_tran_bank2_dir, cart_tran_bank1_dir, cart_tran_bank0_dir;

  wire [21:16] cram0_a, cram1_a;
  wire [15:0]  cram0_dq, cram1_dq;
  wire         cram0_clk, cram0_adv_n, cram0_cre, cram0_ce0_n, cram0_ce1_n, cram0_oe_n, cram0_we_n, cram0_ub_n, cram0_lb_n;
  wire         cram1_clk, cram1_adv_n, cram1_cre, cram1_ce0_n, cram1_ce1_n, cram1_oe_n, cram1_we_n, cram1_ub_n, cram1_lb_n;

  wire [12:0]  dram_a;
  wire [1:0]   dram_ba, dram_dqm;
  wire [15:0]  dram_dq;
  wire         dram_clk, dram_cke, dram_ras_n, dram_cas_n, dram_we_n;

  wire [16:0]  sram_a;
  wire [15:0]  sram_dq;
  wire         aux_sda;

  core_top dut (
    .clk_74a                 ( clk_74a             ),
    .clk_74b                 ( clk_74a             ),

    .cart_tran_bank2         ( cart_tran_bank2     ),
    .cart_tran_bank2_dir     ( cart_tran_bank2_dir ),
    .cart_tran_bank3         ( cart_tran_bank3     ),
    .cart_tran_bank3_dir     ( cart_tran_bank3_dir ),
    .cart_tran_bank1         ( cart_tran_bank1     ),
    .cart_tran_bank1_dir     ( cart_tran_bank1_dir ),
    .cart_tran_bank0         ( cart_tran_bank0     ),
    .cart_tran_bank0_dir     ( cart_tran_bank0_dir ),
    .cart_tran_pin30         ( cart_tran_pin30     ),
    .cart_tran_pin30_dir     (                     ),
    .cart_pin30_pwroff_reset (                     ),
    .cart_tran_pin31         ( cart_tran_pin31     ),
    .cart_tran_pin31_dir     (                     ),

    .port_ir_rx              ( 1'b1                ),
    .port_ir_tx              (                     ),
    .port_ir_rx_disable      (                     ),

    .port_tran_si            ( port_tran_si        ),
    .port_tran_si_dir        (                     ),
    .port_tran_so            ( port_tran_so        ),
    .port_tran_so_dir        (                     ),
    .port_tran_sck           ( port_tran_sck       ),
    .port_tran_sck_dir       (                     ),
    .port_tran_sd            ( port_tran_sd        ),
    .port_tran_sd_dir        (                     ),

    .cram0_a                 ( cram0_a             ),
    .cram0_dq                ( cram0_dq            ),
    .cram0_wait              ( 1'b0                ),
    .cram0_clk               ( cram0_clk           ),
    .cram0_adv_n             ( cram0_adv_n         ),
    .cram0_cre               ( cram0_cre           ),
    .cram0_ce0_n             ( cram0_ce0_n         ),
    .cram0_ce1_n             ( cram0_ce1_n         ),
    .cram0_oe_n              ( cram0_oe_n          ),
    .cram0_we_n              ( cram0_we_n          ),
    .cram0_ub_n              ( cram0_ub_n          ),
    .cram0_lb_n              ( cram0_lb_n          ),

    .cram1_a                 ( cram1_a             ),
    .cram1_dq                ( cram1_dq            ),
    .cram1_wait              ( 1'b0                ),
    .cram1_clk               ( cram1_clk           ),
    .cram1_adv_n             ( cram1_adv_n         ),
    .cram1_cre               ( cram1_cre           ),
    .cram1_ce0_n             ( cram1_ce0_n         ),
    .cram1_ce1_n             ( cram1_ce1_n         ),
    .cram1_oe_n              ( cram1_oe_n          ),
    .cram1_we_n              ( cram1_we_n          ),
    .cram1_ub_n              ( cram1_ub_n          ),
    .cram1_lb_n              ( cram1_lb_n          ),

    .dram_a                  ( dram_a              ),
    .dram_ba                 ( dram_ba             ),
    .dram_dq                 ( dram_dq             ),
    .dram_dqm                ( dram_dqm            ),
    .dram_clk                ( dram_clk            ),
    .dram_cke                ( dram_cke            ),
    .dram_ras_n              ( dram_ras_n          ),
    .dram_cas_n              ( dram_cas_n          ),
    .dram_we_n               ( dram_we_n           ),

    .sram_a                  ( sram_a              ),
    .sram_dq                 ( sram_dq             ),
    .sram_oe_n               (                     ),
    .sram_we_n               (                     ),
    .sram_ub_n               (                     ),
    .sram_lb_n               (                     ),

    .vblank                  ( 1'b0                ),
    .dbg_tx                  (                     ),
    .dbg_rx                  ( 1'b1                ),
    .user1                   (                     ),
    .user2                   ( 1'b1                ),
    .aux_sda                 ( aux_sda             ),
    .aux_scl                 (                     ),
    .vpll_feed               (                     ),

    .video_rgb               ( video_rgb           ),
    .video_rgb_clock         (                     ),
    .video_rgb_clock_90      (                     ),
    .video_de                ( video_de            ),
    .video_skip              (                     ),
    .video_vs                ( video_vs            ),
    .video_hs                ( video_hs            ),

    .audio_mclk              (                     ),
    .audio_adc               ( 1'b0                ),
    .audio_dac               (                     ),
    .audio_lrck              (                     ),

    .bridge_endian_little    (                     ),
    .bridge_addr             ( bridge_addr         ),
    .bridge_rd               ( bridge_rd           ),
    .bridge_rd_data          ( bridge_rd_data      ),
    .bridge_wr               ( bridge_wr           ),
    .bridge_wr_data          ( bridge_wr_data      ),

    .cont1_key               ( cont1_key           ),
    .cont2_key               ( cont2_key           ),
    .cont3_key               ( 32'd0               ),
    .cont4_key               ( 32'd0               ),
    .cont1_joy               ( 32'd0               ),
    .cont2_joy               ( 32'd0               ),
    .cont3_joy               ( 32'd0               ),
    .cont4_joy               ( 32'd0               ),
    .cont1_trig              ( 16'd0               ),
    .cont2_trig              ( 16'd0               ),
    .cont3_trig              ( 16'd0               ),
    .cont4_trig              ( 16'd0               )
  );

  assign audio_l = dut.audio_l;
  assign audio_r = dut.audio_r;

  assign running        = ~(dut.reset | ~dut.loading_done);
  assign gb1_lcd_pix    = dut.ce_cpu & dut.lcd_clkena;
  assign gb1_lcd_data   = dut.lcd_data;
  assign gb1_lcd_mode   = dut.lcd_mode;
  assign gb1_lcd_on     = dut.lcd_on;
  assign gb1_ser_irq    = dut.gb.link.serial_irq_r;
  assign gb1_ser_sb     = dut.gb.link.sb_r;
  assign gb1_ser_master = dut.gb.link.sc_int_clock;
  assign gb1_pc         = dut.gb.cpu_addr;
`ifdef SIM_LINK2P
  assign gb2_lcd_pix    = dut.ce_cpu & dut.lcd2_clkena;
  assign gb2_lcd_data   = dut.lcd2_data;
  assign gb2_lcd_mode   = dut.lcd2_mode;
  assign gb2_lcd_on     = dut.lcd2_on;
  assign gb2_ser_irq    = dut.gb2.link.serial_irq_r;
  assign gb2_ser_sb     = dut.gb2.link.sb_r;
  assign gb2_ser_master = dut.gb2.link.sc_int_clock;
  assign gb2_pc         = dut.gb2.cpu_addr;
  assign view2          = dut.view2;
`else
  assign gb2_lcd_pix    = 1'b0;
  assign gb2_lcd_data   = 15'd0;
  assign gb2_lcd_mode   = 2'd0;
  assign gb2_lcd_on     = 1'b0;
  assign gb2_ser_irq    = 1'b0;
  assign gb2_ser_sb     = 8'd0;
  assign gb2_ser_master = 1'b0;
  assign gb2_pc         = 16'd0;
  assign view2          = 1'b0;
`endif

  sdram_chip sdram_chip (
    .clk   ( dram_clk   ),
    .a     ( dram_a     ),
    .ba    ( dram_ba    ),
    .dq    ( dram_dq    ),
    .dqm   ( dram_dqm   ),
    .ras_n ( dram_ras_n ),
    .cas_n ( dram_cas_n ),
    .we_n  ( dram_we_n  )
  );

  psram_chip psram0 (
    .clk   ( clk_ram     ),
    .a     ( cram0_a     ),
    .dq    ( cram0_dq    ),
    .adv_n ( cram0_adv_n ),
    .ce0_n ( cram0_ce0_n ),
    .ce1_n ( cram0_ce1_n ),
    .oe_n  ( cram0_oe_n  ),
    .we_n  ( cram0_we_n  ),
    .ub_n  ( cram0_ub_n  ),
    .lb_n  ( cram0_lb_n  )
  );

  psram_chip psram1 (
    .clk   ( clk_ram     ),
    .a     ( cram1_a     ),
    .dq    ( cram1_dq    ),
    .adv_n ( cram1_adv_n ),
    .ce0_n ( cram1_ce0_n ),
    .ce1_n ( cram1_ce1_n ),
    .oe_n  ( cram1_oe_n  ),
    .we_n  ( cram1_we_n  ),
    .ub_n  ( cram1_ub_n  ),
    .lb_n  ( cram1_lb_n  )
  );

endmodule
