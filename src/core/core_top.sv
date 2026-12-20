`default_nettype none

`define isgbc 1
// Link variant ("GBC Plus Link"): two Game Boy Colors in one FPGA, their link ports wired to
// each other. Full screen shows one of them, the left trigger switches; picture, sound and the
// buttons of the Pocket follow. Not in this variant: Memories, Sleep, Rewind,
// Super Game Boy. A physical cartridge can be the first Game Boy (its save stays on the
// cartridge, no SD backup). The build workflow removes the "//" for this variant.
//`define link2p

module core_top (

  //
  // physical connections
  //

  ///////////////////////////////////////////////////
  // clock inputs 74.25mhz. not phase aligned, so treat these domains as asynchronous

  input   wire            clk_74a, // mainclk1
  input   wire            clk_74b, // mainclk1 

  ///////////////////////////////////////////////////
  // cartridge interface
  // switches between 3.3v and 5v mechanically
  // output enable for multibit translators controlled by pic32

  // GBA AD[15:8]
  inout   wire    [7:0]   cart_tran_bank2,
  output  wire            cart_tran_bank2_dir,

  // GBA AD[7:0]
  inout   wire    [7:0]   cart_tran_bank3,
  output  wire            cart_tran_bank3_dir,

  // GBA A[23:16]
  inout   wire    [7:0]   cart_tran_bank1,
  output  wire            cart_tran_bank1_dir,

  // GBA [7] PHI#
  // GBA [6] WR#
  // GBA [5] RD#
  // GBA [4] CS1#/CS#
  //     [3:0] unwired
  inout   wire    [7:4]   cart_tran_bank0,
  output  wire            cart_tran_bank0_dir,

  // GBA CS2#/RES#
  inout   wire            cart_tran_pin30,
  output  wire            cart_tran_pin30_dir,
  // when GBC cart is inserted, this signal when low or weak will pull GBC /RES low with a special circuit
  // the goal is that when unconfigured, the FPGA weak pullups won't interfere.
  // thus, if GBC cart is inserted, FPGA must drive this high in order to let the level translators
  // and general IO drive this pin.
  output  wire            cart_pin30_pwroff_reset,

  // GBA IRQ/DRQ
  inout   wire            cart_tran_pin31,
  output  wire            cart_tran_pin31_dir,

  // infrared
  input   wire            port_ir_rx,
  output  wire            port_ir_tx,
  output  wire            port_ir_rx_disable, 

  // GBA link port
  inout   wire            port_tran_si,
  output  wire            port_tran_si_dir,
  inout   wire            port_tran_so,
  output  wire            port_tran_so_dir,
  inout   wire            port_tran_sck,
  output  wire            port_tran_sck_dir,
  inout   wire            port_tran_sd,
  output  wire            port_tran_sd_dir,
   
  ///////////////////////////////////////////////////
  // cellular psram 0 and 1, two chips (64mbit x2 dual die per chip)

  output  wire    [21:16] cram0_a,
  inout   wire    [15:0]  cram0_dq,
  input   wire            cram0_wait,
  output  wire            cram0_clk,
  output  wire            cram0_adv_n,
  output  wire            cram0_cre,
  output  wire            cram0_ce0_n,
  output  wire            cram0_ce1_n,
  output  wire            cram0_oe_n,
  output  wire            cram0_we_n,
  output  wire            cram0_ub_n,
  output  wire            cram0_lb_n,

  output  wire    [21:16] cram1_a,
  inout   wire    [15:0]  cram1_dq,
  input   wire            cram1_wait,
  output  wire            cram1_clk,
  output  wire            cram1_adv_n,
  output  wire            cram1_cre,
  output  wire            cram1_ce0_n,
  output  wire            cram1_ce1_n,
  output  wire            cram1_oe_n,
  output  wire            cram1_we_n,
  output  wire            cram1_ub_n,
  output  wire            cram1_lb_n,

  ///////////////////////////////////////////////////
  // sdram, 512mbit 16bit

  output  wire    [12:0]  dram_a,
  output  wire    [1:0]   dram_ba,
  inout   wire    [15:0]  dram_dq,
  output  wire    [1:0]   dram_dqm,
  output  wire            dram_clk,
  output  wire            dram_cke,
  output  wire            dram_ras_n,
  output  wire            dram_cas_n,
  output  wire            dram_we_n,

  ///////////////////////////////////////////////////
  // sram, 1mbit 16bit

  output  wire    [16:0]  sram_a,
  inout   wire    [15:0]  sram_dq,
  output  wire            sram_oe_n,
  output  wire            sram_we_n,
  output  wire            sram_ub_n,
  output  wire            sram_lb_n,

  ///////////////////////////////////////////////////
  // vblank driven by dock for sync in a certain mode

  input   wire            vblank,

  ///////////////////////////////////////////////////
  // i/o to 6515D breakout usb uart

  output  wire            dbg_tx,
  input   wire            dbg_rx,

  ///////////////////////////////////////////////////
  // i/o pads near jtag connector user can solder to

  output  wire            user1,
  input   wire            user2,

  ///////////////////////////////////////////////////
  // RFU internal i2c bus 

  inout   wire            aux_sda,
  output  wire            aux_scl,

  ///////////////////////////////////////////////////
  // RFU, do not use
  output  wire            vpll_feed,

  //
  // logical connections
  //

  ///////////////////////////////////////////////////
  // video, audio output to scaler
  output  wire    [23:0]  video_rgb,
  output  wire            video_rgb_clock,
  output  wire            video_rgb_clock_90,
  output  wire            video_de,
  output  wire            video_skip,
  output  wire            video_vs,
  output  wire            video_hs,
      
  output  wire            audio_mclk,
  input   wire            audio_adc,
  output  wire            audio_dac,
  output  wire            audio_lrck,

  ///////////////////////////////////////////////////
  // bridge bus connection
  // synchronous to clk_74a
  output  wire            bridge_endian_little,
  input   wire    [31:0]  bridge_addr,
  input   wire            bridge_rd,
  output  reg     [31:0]  bridge_rd_data,
  input   wire            bridge_wr,
  input   wire    [31:0]  bridge_wr_data,

  ///////////////////////////////////////////////////
  // controller data
  // 
  // key bitmap:
  //   [0]    dpad_up
  //   [1]    dpad_down
  //   [2]    dpad_left
  //   [3]    dpad_right
  //   [4]    face_a
  //   [5]    face_b
  //   [6]    face_x
  //   [7]    face_y
  //   [8]    trig_l1
  //   [9]    trig_r1
  //   [10]   trig_l2
  //   [11]   trig_r2
  //   [12]   trig_l3
  //   [13]   trig_r3
  //   [14]   face_select
  //   [15]   face_start
  //   [31:28] type
  // joy values - unsigned
  //   [ 7: 0] lstick_x
  //   [15: 8] lstick_y
  //   [23:16] rstick_x
  //   [31:24] rstick_y
  // trigger values - unsigned
  //   [ 7: 0] ltrig
  //   [15: 8] rtrig
  //
  input   wire    [31:0]  cont1_key,
  input   wire    [31:0]  cont2_key,
  input   wire    [31:0]  cont3_key,
  input   wire    [31:0]  cont4_key,
  input   wire    [31:0]  cont1_joy,
  input   wire    [31:0]  cont2_joy,
  input   wire    [31:0]  cont3_joy,
  input   wire    [31:0]  cont4_joy,
  input   wire    [15:0]  cont1_trig,
  input   wire    [15:0]  cont2_trig,
  input   wire    [15:0]  cont3_trig,
  input   wire    [15:0]  cont4_trig
);

// not using the IR port, so turn off both the LED, and
// disable the receive circuit to save power
assign port_ir_tx = 0;
assign port_ir_rx_disable = 1;

// bridge endianness
assign bridge_endian_little = 0;

assign port_tran_sd     = 1'bz;
assign port_tran_sd_dir = 1'b0;     // SD is input and not used
assign video_skip       = 1'b0;

// tie off the rest of the pins we are not using
// (both PSRAM chips hold the rewind snapshots, see rewind_ctrl)
assign sram_a      = 'h0;
assign sram_dq     = {16{1'bZ}};
assign sram_oe_n   = 1;
assign sram_we_n   = 1;
assign sram_ub_n   = 1;
assign sram_lb_n   = 1;

assign dbg_tx      = 1'bZ;
assign user1       = 1'bZ;
assign aux_scl     = 1'bZ;
assign vpll_feed   = 1'bZ;

//
// host/target command handler
//
wire            reset_n;                // driven by host commands, can be used as core-wide reset
wire    [31:0]  cmd_bridge_rd_data;
    
// bridge host commands
// synchronous to clk_74a
wire            status_boot_done  = pll_core_locked_s; 
wire            status_setup_done = pll_core_locked_s; // rising edge triggers a target command
wire            status_running    = reset_n;           // we are running as soon as reset_n goes high

wire            dataslot_requestread;
wire    [15:0]  dataslot_requestread_id;
wire            dataslot_requestread_ack = 1;
wire            dataslot_requestread_ok  = 1;

wire            dataslot_requestwrite;
wire    [15:0]  dataslot_requestwrite_id;
wire    [31:0]  dataslot_requestwrite_size;
wire            dataslot_requestwrite_ack = 1;
wire            dataslot_requestwrite_ok  = 1;

wire            dataslot_update;
wire    [15:0]  dataslot_update_id;
wire    [31:0]  dataslot_update_size;

wire            dataslot_allcomplete;

wire     [31:0] rtc_epoch_seconds;
wire     [31:0] rtc_date_bcd;
wire     [31:0] rtc_time_bcd;
wire            rtc_valid;

`ifdef link2p
wire            savestate_supported   = 0; // a Memory would hold one of the two Game Boys only
`else
wire            savestate_supported   = 1;
`endif
wire    [31:0]  savestate_addr        = 32'h40000000;
wire    [31:0]  savestate_size        = 49968 + cart_ram_size_bytes; // 32768 + 16384 + 160 + 128 + 528 + cart_ram_size_bytes
// the largest state (128 KiB cartridge RAM): with Play Cartridge the size is only known once the
// cartridge has been copied, and the Pocket asks before that when it wakes up
wire    [31:0]  savestate_maxloadsize = 49968 + 131072;

wire            savestate_start;
wire            savestate_start_ack;
wire            savestate_start_busy;
wire            savestate_start_ok;
wire            savestate_start_err;

wire            savestate_load;
wire            savestate_load_ack;
wire            savestate_load_busy;
wire            savestate_load_ok;
wire            savestate_load_err;

wire            osnotify_inmenu;
wire            osnotify_adapter_play;

// bridge target commands
// synchronous to clk_74a

// driven by cart_backup (SD backup of a physical cartridge's save) and mem_mirror
// (Memories of a physical cartridge); cart_backup only runs at the start of Play Cartridge
wire            target_dataslot_read;
wire            target_dataslot_write;
wire            target_dataslot_getfile = 1'b0;
wire            target_dataslot_openfile;

wire            target_dataslot_ack;        
wire            target_dataslot_done;
wire    [2:0]   target_dataslot_err;

wire    [15:0]  target_dataslot_id;
wire    [31:0]  target_dataslot_slotoffset = 32'd0;
wire    [31:0]  target_dataslot_bridgeaddr;
wire    [31:0]  target_dataslot_length;

wire            backup_sel;   // cart_backup has the target commands, else mem_mirror
wire    [31:0]  target_buffer_param_struct = backup_sel ? 32'h30000000 : 32'h60000000; // "open file" structs
wire    [31:0]  target_buffer_resp_struct  = 32'h30000000; // unused
wire    [31:0]  backup_rd_data, mirror_rd_data, mirror_struct_data;
    
// bridge data slot access
// synchronous to clk_74a

wire    [9:0]   datatable_addr;
wire            datatable_wren;
wire    [31:0]  datatable_data;
wire    [31:0]  datatable_q;

wire            bw_en;

core_bridge_cmd icb (
  .clk                        ( clk_74a                    ),
  .reset_n                    ( reset_n                    ),

  .bridge_endian_little       ( bridge_endian_little       ),
  .bridge_addr                ( bridge_addr                ),
  .bridge_rd                  ( bridge_rd                  ),
  .bridge_rd_data             ( cmd_bridge_rd_data         ),
  .bridge_wr                  ( bridge_wr                  ),
  .bridge_wr_data             ( bridge_wr_data             ),
  
  .status_boot_done           ( status_boot_done           ),
  .status_setup_done          ( status_setup_done          ),
  .status_running             ( status_running             ),

  .dataslot_requestread       ( dataslot_requestread       ),
  .dataslot_requestread_id    ( dataslot_requestread_id    ),
  .dataslot_requestread_ack   ( dataslot_requestread_ack   ),
  .dataslot_requestread_ok    ( dataslot_requestread_ok    ),

  .dataslot_requestwrite      ( dataslot_requestwrite      ),
  .dataslot_requestwrite_id   ( dataslot_requestwrite_id   ),
  .dataslot_requestwrite_size ( dataslot_requestwrite_size ),
  .dataslot_requestwrite_ack  ( dataslot_requestwrite_ack  ),
  .dataslot_requestwrite_ok   ( dataslot_requestwrite_ok   ),

  .dataslot_update            ( dataslot_update            ),
  .dataslot_update_id         ( dataslot_update_id         ),
  .dataslot_update_size       ( dataslot_update_size       ),
  
  .dataslot_allcomplete       ( dataslot_allcomplete       ),

  .rtc_epoch_seconds          ( rtc_epoch_seconds          ),
  .rtc_date_bcd               ( rtc_date_bcd               ),
  .rtc_time_bcd               ( rtc_time_bcd               ),
  .rtc_valid                  ( rtc_valid                  ),
  
  .savestate_supported        ( savestate_supported        ),
  .savestate_addr             ( savestate_addr             ),
  .savestate_size             ( savestate_size             ),
  .savestate_maxloadsize      ( savestate_maxloadsize      ),

  .savestate_start            ( savestate_start            ),
  .savestate_start_ack        ( savestate_start_ack        ),
  .savestate_start_busy       ( savestate_start_busy       ),
  .savestate_start_ok         ( savestate_start_ok         ),
  .savestate_start_err        ( savestate_start_err        ),

  .savestate_load             ( savestate_load             ),
  .savestate_load_ack         ( savestate_load_ack         ),
  .savestate_load_busy        ( savestate_load_busy        ),
  .savestate_load_ok          ( savestate_load_ok          ),
  .savestate_load_err         ( savestate_load_err         ),

  .osnotify_inmenu            ( osnotify_inmenu            ),
  .osnotify_adapter_play      ( osnotify_adapter_play      ),
  
  .target_dataslot_read       ( target_dataslot_read       ),
  .target_dataslot_write      ( target_dataslot_write      ),
  .target_dataslot_getfile    ( target_dataslot_getfile    ),
  .target_dataslot_openfile   ( target_dataslot_openfile   ),
  
  .target_dataslot_ack        ( target_dataslot_ack        ),
  .target_dataslot_done       ( target_dataslot_done       ),
  .target_dataslot_err        ( target_dataslot_err        ),

  .target_dataslot_id         ( target_dataslot_id         ),
  .target_dataslot_slotoffset ( target_dataslot_slotoffset ),
  .target_dataslot_bridgeaddr ( target_dataslot_bridgeaddr ),
  .target_dataslot_length     ( target_dataslot_length     ),

  .target_buffer_param_struct ( target_buffer_param_struct ),
  .target_buffer_resp_struct  ( target_buffer_resp_struct  ),
  
  .datatable_addr             ( datatable_addr             ),
  .datatable_wren             ( datatable_wren             ),
  .datatable_data             ( datatable_data             ),
  .datatable_q                ( datatable_q                ),

  .bw_en                      ( bw_en                      )

);

//! ------------------------------------------------------------------------
//! Reset Handler (Thanks boogerman!)
//! ------------------------------------------------------------------------
reg  [31:0] reset_counter;
reg         reset_timer;
reg         core_reset   = 0;

always_ff @(posedge clk_74a) begin
  if(reset_timer) begin
    reset_counter <= 32'd8000;
    core_reset    <= 0;
  end
  else begin
    if (reset_counter == 32'h0) begin
      core_reset <= 0;
    end
    else begin
      reset_counter <= reset_counter - 1;
      core_reset    <= 1;
    end
  end
end

// for bridge write data, we just broadcast it to all bus devices
// for bridge read data, we have to mux it
// add your own devices here
always_comb begin
  casex(bridge_addr)
    32'h2xxxxxxx: begin bridge_rd_data = save_rd_data;                end
`ifdef link2p
    32'h3xxxxxxx: begin bridge_rd_data = save2_rd_data;               end
`else
    32'h3xxxxxxx: begin bridge_rd_data = backup_rd_data;              end
`endif
    32'h4xxxxxxx: begin bridge_rd_data = save_state_bridge_read_data; end
    32'h5xxxxxxx: begin bridge_rd_data = mirror_rd_data;              end
    32'h6xxxxxxx: begin bridge_rd_data = mirror_struct_data;          end
    32'hF8xxxxxx: begin bridge_rd_data = cmd_bridge_rd_data;          end
    32'hF1000000: begin bridge_rd_data = int_bridge_read_data;        end
    32'hF2000000: begin bridge_rd_data = int_bridge_read_data;        end
    32'hF3000000: begin bridge_rd_data = int_bridge_read_data;        end
    default:      begin bridge_rd_data = 0;                           end
  endcase
end

reg [31:0] boot_settings = 32'h0;
reg [31:0] run_settings  = 32'h0;
// Fast Forward Speed in a register of its own, so the menu's values are 0, 1, 2 in menu order
reg  [1:0] ff_speed_set  = 2'd1; // 0 = 0.5x (slow motion), 1 = 2x, 2 = 3x
reg        mirror_load_req = 0; // menu "Load Last Memory", until mem_mirror is done with it
wire       mirror_finished, mirror_on_74;
wire       lr_both = cont1_key[8] & cont1_key[9];
reg        lr_prev = 0;
logic [31:0] int_bridge_read_data;

always_ff @(posedge clk_74a) begin
  reset_timer <= 0; //! Always default this to zero
  if (mirror_finished || !mirror_on_74) mirror_load_req <= 0;
  // L+R pressed together (outside the menu) does the same as the menu entry. The Pocket's own
  // quick load cannot help here: after a restart it has no Memory of a cartridge to send.
  lr_prev <= lr_both;
  if (lr_both && !lr_prev && !osnotify_inmenu) mirror_load_req <= 1;

  if(bridge_wr) begin
    case (bridge_addr)
      32'hF0000000: begin /*         RESET ONLY          */ reset_timer <= 1; end //! Reset Core Command
      32'hF1000000: begin boot_settings  <= bridge_wr_data; reset_timer <= 1; end //! System Settings
      32'hF2000000: begin run_settings   <= bridge_wr_data;                   end //! Runtime settings
      32'hF3000000: begin ff_speed_set   <= bridge_wr_data[1:0];              end //! Fast Forward Speed
      32'hF4000000: begin mirror_load_req <= 1;                               end //! Load Last Memory
    endcase
  end

  if(bridge_rd) begin
    case (bridge_addr)
      32'hF1000000: begin int_bridge_read_data  <= boot_settings;  end //! System Settings
      32'hF2000000: begin int_bridge_read_data  <= run_settings;   end //! Runtime settings
      32'hF3000000: begin int_bridge_read_data  <= {30'd0, ff_speed_set}; end
    endcase
  end
end

logic clk_sys, clk_ram, clk_ram_90, clk_vid, clk_vid_90;
logic pll_core_locked, pll_core_locked_s, reset_n_s, external_reset_s;
logic [31:0] cont1_key_s, cont2_key_s, cont3_key_s, cont4_key_s;
logic [31:0] boot_settings_s, run_settings_s;

synch_3               s01 (pll_core_locked, pll_core_locked_s,  clk_ram);
synch_3               s02 (reset_n,         reset_n_s,          clk_sys);
synch_3               s03 (core_reset,      external_reset_s,   clk_sys);
synch_3 #(.WIDTH(32)) s04 (cont1_key,       cont1_key_s,        clk_sys);
synch_3 #(.WIDTH(32)) s05 (cont2_key,       cont2_key_s,        clk_sys);
synch_3 #(.WIDTH(32)) s06 (cont3_key,       cont3_key_s,        clk_sys);
synch_3 #(.WIDTH(32)) s07 (cont4_key,       cont4_key_s,        clk_sys);
synch_3 #(.WIDTH(32)) s08 (boot_settings,   boot_settings_s,    clk_sys);
synch_3 #(.WIDTH(32)) s09 (run_settings,    run_settings_s,     clk_sys);
logic [1:0] ff_speed_set_s;
synch_3 #(.WIDTH(2))  s09b (ff_speed_set,   ff_speed_set_s,     clk_sys);
synch_3               s10 (osnotify_adapter_play, cart_physical_mode, clk_sys);
logic inmenu_s;
synch_3               s11 (osnotify_inmenu,       inmenu_s,           clk_sys);
logic ioctl_download_s;

// physical cartridge, see the section further down
logic        dump_start, dump_active, dump_done;
logic        cart_dumped = 0, cart_dump_seen = 0;
logic        dump_wr, bm_busy, bm_rd_n, bm_wr_n, bm_phi, bm_dout_en, replay_start;
logic [24:0] dump_addr;
logic [15:0] dump_dout, bm_a;
logic [7:0]  bm_dout;
logic [8:0]  dump_bank;
logic [9:0]  dump_banks;
logic [7:0]  dump_frac;
logic        bm_cs_n, bm_ram_wr;
logic [15:0] bm_ram_waddr, bm_ram_wdata;
logic [17:0] cart_ram_bytes;
logic [87:0] cart_title;
logic [15:0] cart_checksum;
logic        backup_req = 0, backup_finished, backup_finished_s;
logic [7:0]  sh_en, sh_bank, sh_mode;   // last values the game wrote to the RAM related registers
logic [23:0] ss_cartbus;
logic [63:0] ss_cartbus_dout;
logic [23:0] cart_save_cnt;
logic [26:0] cart_hold_cnt = 0;
logic        dl_wr;
logic [24:0] dl_addr;
logic [15:0] dl_dout;
synch_3               s12 (ioctl_download,        ioctl_download_s,   clk_sys);

logic sgb_en, rumble_en, originalcolors, ff_snd_en, ff_en, sgb_border_en, gba_en, audio_no_pops;
logic [1:0] ff_speed;
logic ff_toggle, cart_protect, rewind_en, cart_backup_en, cart_direct_en;
logic cart_direct = 0;   // this Play Cartridge session runs on the live bus, latched at its start
logic [1:0] tint;

always_comb begin
  // These settings trigger a reset
  sgb_en         = boot_settings_s[0];
  gba_en         = 1'b0; // fixed off: original GBC behaviour (games that see a GBA brighten their colours)

  // These settings don't
  // Fixed since the menu was trimmed to match GBA Plus: rumble on, Fast Forward available
  // and silent, Rewind on, the cartridge's save copied to the SD card, audio as upstream.
  rumble_en      = 1'b1;
  originalcolors = ~run_settings_s[1];  // menu: Color Correction (Off = the game's own colours)
  ff_snd_en      = 1'b0;
  ff_en          = 1'b1;
  sgb_border_en  = run_settings_s[4];
  tint           = run_settings_s[6:5];
  audio_no_pops  = 1'b1; // switching a channel's DAC does not pop (budude2 issue 60; on in arzacore and groucho too)
  // speedcontrol: 00 = 2x, 01 = 3x, 1x = 0.5x (slow motion)
  ff_speed       = (ff_speed_set_s == 2'd0) ? 2'b10 : (ff_speed_set_s == 2'd2) ? 2'b01 : 2'b00;
  ff_toggle      = run_settings_s[10];  // 0 = Hold, 1 = Toggle
  cart_direct_en = run_settings_s[14];  // physical cartridge: live bus, no ROM copy
  rewind_en      = 1'b1;
  cart_backup_en = 1'b1;
  cart_protect   = run_settings_s[11];  // physical cartridge: no writes to its save RAM
`ifdef link2p
  sgb_en         = 0;
  rewind_en      = 0;
  cart_backup_en = 0;                   // 0x3xxxxxxx belongs to the second save file here
  pip_en         = run_settings_s[16];  // small picture of the other Game Boy
`endif
end

mf_pllbase mp1
(
  .refclk   ( clk_74a         ),
  .rst      ( 0               ),
  
  .outclk_0 ( clk_ram         ),
  .outclk_1 ( clk_sys         ),
  .outclk_2 ( clk_vid         ),
  .outclk_3 ( clk_vid_90      ),
  
  .locked   ( pll_core_locked )
);

data_loader #(
  .ADDRESS_MASK_UPPER_4   ( 4'h1  ),
  .OUTPUT_WORD_SIZE       ( 2     ),
  .WRITE_MEM_CLOCK_DELAY  ( 20    )
) data_loader (
  .clk_74a              ( clk_74a               ),
  .clk_memory           ( clk_sys               ),

  .bridge_wr            ( bridge_wr             ),
  .bridge_endian_little ( bridge_endian_little  ),
  .bridge_addr          ( bridge_addr           ),
  .bridge_wr_data       ( bridge_wr_data        ),

  .write_en             ( dl_wr                 ),
  .write_addr           ( dl_addr               ),
  .write_data           ( dl_dout               )
);

logic bk_wr, bk_rd, bk_rtc_wr, loading_done;
logic [16:0] bk_addr;
logic [15:0] bk_data, bk_q;
logic [31:0] save_rd_data, loaded_save_size;
logic [9:0]  dt1_addr;
logic        dt1_wren;
logic [31:0] dt1_data;
`ifdef link2p
// two save slots take turns at the one port of the data table
logic [9:0]  dt2_addr;
logic        dt2_wren;
logic [31:0] dt2_data;
logic [31:0] save2_rd_data;
reg dt_sel;
always_ff @(posedge clk_74a) dt_sel <= ~dt_sel;
assign datatable_addr = dt_sel ? dt2_addr : dt1_addr;
assign datatable_wren = dt_sel ? dt2_wren : dt1_wren;
assign datatable_data = dt_sel ? dt2_data : dt1_data;
`else
assign datatable_addr = dt1_addr;
assign datatable_wren = dt1_wren;
assign datatable_data = dt1_data;
`endif

save_handler save_handler
(
  .clk_74a              ( clk_74a                         ),
  .clk_sys              ( clk_sys                         ),
  .reset                ( reset                           ),
  .external_reset_s     ( external_reset_s & loading_done ),
  .pll_core_locked      ( pll_core_locked                 ),

  .bridge_rd            ( bridge_rd                       ),
  .bridge_wr            ( bridge_wr                       ),
  .bridge_endian_little ( bridge_endian_little            ),
  .bridge_addr          ( bridge_addr                     ),
  .bridge_wr_data       ( bridge_wr_data                  ),
  .bridge_rd_data       ( save_rd_data                    ),

  .datatable_addr       ( dt1_addr                        ),
  .datatable_wren       ( dt1_wren                        ),
  .datatable_data       ( dt1_data                        ),
  .datatable_q          ( datatable_q                     ),

  .bk_wr                ( bk_wr                           ),
  .bk_rtc_wr            ( bk_rtc_wr                       ),
  .bk_addr              ( bk_addr                         ),
  .bk_data              ( bk_data                         ),
  .bk_q                 ( bk_q                            ),

  .cart_has_save        ( cart_has_save & ~cart_physical_mode ), // the cartridge keeps its own save
  .raw_mode             ( cart_physical_mode              ),
  .cart_download        ( cart_download                   ),
  .ram_mask_file        ( ram_mask_file                   ),
  .RTC_timestampOut     ( RTC_timestampOut                ),
  .RTC_savedtimeOut     ( RTC_savedtimeOut                ),
  .RTC_inuse            ( RTC_inuse                       ),
  .RTC_valid            ( rtc_valid                       ),
  .loaded_save_size     ( loaded_save_size                ),
  .loading_done         ( loading_done                    )
);

  logic ss_save, ss_load;
  logic [63:0] SaveStateExt_Din, SaveStateExt_Dout;
  logic [9:0]  SaveStateExt_Adr;
  logic        SaveStateExt_wren, SaveStateExt_rst, SaveStateExt_load;
  
  logic [19:0] Savestate_CRAMAddr;   
  logic        Savestate_CRAMRWrEn;
  logic [7:0]  Savestate_CRAMWriteData, Savestate_CRAMReadData;

  logic [63:0] ss_din, ss_dout;
  logic [25:0] ss_addr;
  logic ss_rnw, ss_req, ss_ack;
  logic [7:0] ss_be;

  logic [31:0] save_state_bridge_read_data;

  logic apf_ss_save, apf_ss_load, apf_ss_req, apf_ss_ack, apf_ss_busy, apf_ss_active, apf_ss_done;
  logic mirror_ready, mirror_written, mirror_rd_en, mirror_load_sent_s;
  logic [18:0] mirror_bytes, mirror_rd_addr;
  logic [15:0] mirror_rd_q;
`ifdef link2p
  wire mirror_on = 1'b0;   // no Memories in the link variant, and PSRAM chip 0 holds the second ROM
`else
  wire mirror_on = cart_physical_mode & cart_dumped & ~cart_direct & ~backup_req;
`endif
  logic mm_open, mm_write, mm_read, cb_open, cb_write;
  logic [15:0] mm_id, cb_id;
  logic [31:0] mm_baddr, cb_baddr, mm_len, cb_len;
  logic [63:0] apf_ss_dout;
  logic rewinding;

  logic        rw_chip, rw_bank, rw_write, rw_read;
  logic [21:0] rw_addr;
  logic [15:0] rw_wdata, rw_rdata0, rw_rdata1;
  logic        rw_busy0, rw_busy1, rw_ravail0, rw_ravail1;

  save_state_controller save_state_controller
  (
    .clk_74a                      ( clk_74a                     ),
    .clk_sys                      ( clk_sys                     ),

    // APF
    .bridge_wr                    ( bridge_wr                   ),
    .bridge_rd                    ( bridge_rd                   ),
    .bridge_endian_little         ( bridge_endian_little        ),
    .bridge_addr                  ( bridge_addr                 ),
    .bridge_wr_data               ( bridge_wr_data              ),
    .save_state_bridge_read_data  ( save_state_bridge_read_data ),

    // APF Save States
    .savestate_load               ( savestate_load              ),
    .savestate_load_ack_s         ( savestate_load_ack          ),
    .savestate_load_busy_s        ( savestate_load_busy         ),
    .savestate_load_ok_s          ( savestate_load_ok           ),
    .savestate_load_err_s         ( savestate_load_err          ),

    .savestate_start              ( savestate_start             ),
    .savestate_start_ack_s        ( savestate_start_ack         ),
    .savestate_start_busy_s       ( savestate_start_busy        ),
    .savestate_start_ok_s         ( savestate_start_ok          ),
    .savestate_start_err_s        ( savestate_start_err         ),

    // Save States Manager
    .ss_save                      ( apf_ss_save                 ),
    .ss_load                      ( apf_ss_load                 ),

    .ss_din                       ( ss_din                      ),
    .ss_dout                      ( apf_ss_dout                 ),
    .ss_addr                      ( ss_addr                     ),
    .ss_rnw                       ( ss_rnw                      ),
    .ss_req                       ( apf_ss_req                  ),
    .ss_be                        ( ss_be                       ),
    .ss_ack                       ( apf_ss_ack                  ),

    .ss_busy                      ( apf_ss_busy                 ),
    .local_load_done              ( mirror_load_sent_s          ),
    .active                       ( apf_ss_active               ),
    .load_data_done               ( apf_ss_done                 )
  );

  ///////////////////////////// Rewind /////////////////////////////////
  // Snapshots of the savestate stream go to the two PSRAM chips, see rewind_ctrl.sv.

  wire rewind_button = cont1_key_s[6]; // X, as in GBA Plus

  rewind_ctrl rewind_ctrl
  (
    .clk        ( clk_sys                           ),
    .reset      ( reset | ~loading_done             ),

    .enable     ( rewind_en & ~cart_direct          ),
    .button     ( rewind_button                     ),
    .hold_off   ( inmenu_s | cart_save_busy         ),
    .vsync      ( lcd_vsync                         ),

    .rewinding  ( rewinding                         ),

    .gb_save    ( ss_save                           ),
    .gb_load    ( ss_load                           ),
    .gb_busy    ( sleep_savestate                   ),
    .gb_req     ( ss_req                            ),
    .gb_din     ( ss_din                            ),
    .gb_dout    ( ss_dout                           ),
    .gb_ack     ( ss_ack                            ),

    .apf_save   ( apf_ss_save                       ),
    .apf_load   ( apf_ss_load                       ),
    .apf_active ( apf_ss_active                     ),
    .apf_done   ( apf_ss_done                       ),
    .clear      ( ~reset_n_s                        ),

    .mirror_en      ( mirror_on                     ),
    .mirror_ready   ( mirror_ready                  ),
    .mirror_bytes   ( mirror_bytes                  ),
    .mirror_written ( mirror_written                ),
    .rd_en          ( mirror_rd_en                  ),
    .rd_addr        ( mirror_rd_addr                ),
    .rd_data        ( mirror_rd_q                   ),
    .apf_save_hold ( cart_save_hold                 ),
    .apf_busy   ( apf_ss_busy                       ),
    .apf_req    ( apf_ss_req                        ),
    .apf_dout   ( apf_ss_dout                       ),
    .apf_ack    ( apf_ss_ack                        ),

    .ps_chip    ( rw_chip                           ),
    .ps_bank    ( rw_bank                           ),
    .ps_addr    ( rw_addr                           ),
    .ps_write   ( rw_write                          ),
    .ps_read    ( rw_read                           ),
    .ps_wdata   ( rw_wdata                          ),
    .ps_busy    ( rw_chip ? rw_busy1   : rw_busy0   ),
    .ps_ravail  ( rw_chip ? rw_ravail1 : rw_ravail0 ),
    .ps_rdata   ( rw_chip ? rw_rdata1  : rw_rdata0  )
  );

`ifndef link2p
  psram #(
    .CLOCK_SPEED ( 33.55443 )
  ) rewind_ram0 (
    .clk             ( clk_sys              ),
    .bank_sel        ( rw_bank              ),
    .addr            ( rw_addr              ),
    .write_en        ( rw_write & ~rw_chip  ),
    .data_in         ( rw_wdata             ),
    .write_high_byte ( 1'b1                 ),
    .write_low_byte  ( 1'b1                 ),
    .read_en         ( rw_read & ~rw_chip   ),
    .read_avail      ( rw_ravail0           ),
    .data_out        ( rw_rdata0            ),
    .busy            ( rw_busy0             ),

    .cram_a          ( cram0_a              ),
    .cram_dq         ( cram0_dq             ),
    .cram_wait       ( cram0_wait           ),
    .cram_clk        ( cram0_clk            ),
    .cram_adv_n      ( cram0_adv_n          ),
    .cram_cre        ( cram0_cre            ),
    .cram_ce0_n      ( cram0_ce0_n          ),
    .cram_ce1_n      ( cram0_ce1_n          ),
    .cram_oe_n       ( cram0_oe_n           ),
    .cram_we_n       ( cram0_we_n           ),
    .cram_ub_n       ( cram0_ub_n           ),
    .cram_lb_n       ( cram0_lb_n           )
  );

  psram #(
    .CLOCK_SPEED ( 33.55443 )
  ) rewind_ram1 (
    .clk             ( clk_sys              ),
    .bank_sel        ( rw_bank              ),
    .addr            ( rw_addr              ),
    .write_en        ( rw_write & rw_chip   ),
    .data_in         ( rw_wdata             ),
    .write_high_byte ( 1'b1                 ),
    .write_low_byte  ( 1'b1                 ),
    .read_en         ( rw_read & rw_chip    ),
    .read_avail      ( rw_ravail1           ),
    .data_out        ( rw_rdata1            ),
    .busy            ( rw_busy1             ),

    .cram_a          ( cram1_a              ),
    .cram_dq         ( cram1_dq             ),
    .cram_wait       ( cram1_wait           ),
    .cram_clk        ( cram1_clk            ),
    .cram_adv_n      ( cram1_adv_n          ),
    .cram_cre        ( cram1_cre            ),
    .cram_ce0_n      ( cram1_ce0_n          ),
    .cram_ce1_n      ( cram1_ce1_n          ),
    .cram_oe_n       ( cram1_oe_n           ),
    .cram_we_n       ( cram1_we_n           ),
    .cram_ub_n       ( cram1_ub_n           ),
    .cram_lb_n       ( cram1_lb_n           )
  );
`else
  // no Rewind in the link variant: PSRAM chip 0 holds the ROM of the second Game Boy
  assign {rw_busy0, rw_busy1, rw_ravail0, rw_ravail1} = 4'd0;
  assign rw_rdata0 = 16'd0;
  assign rw_rdata1 = 16'd0;
  assign cram1_a      = 6'd0;
  assign cram1_dq     = {16{1'bZ}};
  assign cram1_clk    = 1'b0;
  assign cram1_adv_n  = 1'b1;
  assign cram1_cre    = 1'b0;
  assign cram1_ce0_n  = 1'b1;
  assign cram1_ce1_n  = 1'b1;
  assign cram1_oe_n   = 1'b1;
  assign cram1_we_n   = 1'b1;
  assign cram1_ub_n   = 1'b1;
  assign cram1_lb_n   = 1'b1;
`endif

  wire [31:0] cart_ram_size_bytes;

  always_comb begin
    case (cart_ram_size)
            0: begin cart_ram_size_bytes  =    512; end // for MBC2
            1: begin cart_ram_size_bytes  =   2048; end // 2   KByte
            2: begin cart_ram_size_bytes  =   8192; end // 8   KByte
            3: begin cart_ram_size_bytes  =  32768; end // 32  KByte
      default: begin cart_ram_size_bytes  = 131072; end // 128 KByte 
    endcase
  end

//////// Start GB/GBC Stuff ////////

reg ioctl_download = 0;

always_ff @(posedge clk_74a) begin
  if      (dataslot_requestwrite) ioctl_download <= 1;
  else if (dataslot_allcomplete)  ioctl_download <= 0;
end

logic [14:0] cart_addr;
logic [22:0] mbc_addr;
logic cart_a15, cart_rd, cart_wr, cart_oe, cart_wait_n, nCS;
logic [7:0] cart_di, cart_do;
logic ioctl_wr, dn_write, cart_ready, cram_rd, cram_wr;
logic [24:0] ioctl_addr;
logic [15:0] ioctl_dout;
logic boot_download, cart_download, palette_download, sgb_border_download, cgb_boot_download, dmg_boot_download, sgb_boot_download;
logic cart_physical_mode, rumble_cart_wr, rumble_cart_rumble;
logic cart_oe_backend;
logic [7:0] cart_do_backend;
`ifdef link2p
logic        cart2_download;
logic        view2 = 0;          // 0: the Pocket shows and plays the first Game Boy, 1: the second
logic [15:0] GB2_AUDIO_L, GB2_AUDIO_R;
logic        lcd2_clkena, lcd2_on, lcd2_vsync;
logic [14:0] lcd2_data;
logic [1:0]  lcd2_data_gb, lcd2_mode;
logic        loading_done2;
logic        pip_en, rom2_pending, DMA2_on;
`endif

always_comb begin
  cart_download       = 0;
`ifdef link2p
  cart2_download      = 0;
`endif
  sgb_border_download = 0;
  palette_download    = 0;
  cgb_boot_download   = 0;
  dmg_boot_download   = 0;
  sgb_boot_download   = 0;

  if(ioctl_download) begin
    case (dataslot_requestwrite_id)
      1: begin cart_download        = 1'b1; end
      2: begin sgb_border_download  = 1'b1; end
      3: begin palette_download     = 1'b1; end
      4: begin cgb_boot_download    = 1'b1; end
      5: begin dmg_boot_download    = 1'b1; end
      6: begin sgb_boot_download    = 1'b1; end
`ifdef link2p
      7: begin cart2_download       = 1'b1; end
`endif
    endcase
  end

  // the dump of a physical cartridge looks like a ROM file download to the core
  if (dump_active) cart_download = 1'b1;

  boot_download  = cgb_boot_download | dmg_boot_download | sgb_boot_download;
end

reg isGBC = `isgbc;

// ROM data comes from a file (data_loader) or from the cartridge dump (cart_bus)
assign ioctl_wr   = dump_active ? dump_wr   : dl_wr;
assign ioctl_addr = dump_active ? dump_addr : dl_addr;
assign ioctl_dout = dump_active ? dump_dout : dl_dout;

//////////////////////////// Physical cartridge ////////////////////////////
// The ROM is copied from the cartridge into SDRAM before the game starts (cart_bus), so the
// game runs through the emulated mapper like a ROM file: Memories, Rewind and Fast Forward
// work. The cartridge's RAM (and RTC) stays live: reads of A000-BFFF come from the cartridge,
// writes to A000-BFFF and to the mapper registers (0000-7FFF) go to the emulated mapper and
// to the cartridge, which keeps its RAM enable and RAM bank in step.


//
// "Cartridge Mode: Direct" (cart_direct) is the original way instead: nothing is copied, every
// access goes to the cartridge and the emulated mapper stays out of it. Needed for cartridges
// that keep their save in flash memory (many reproduction cartridges): their games read the
// save from ROM addresses the header does not cover and program the flash through ROM writes
// with status reads, which a ROM copy cannot follow.
wire backend_cart_rd = ~cart_direct & cart_rd;
wire backend_cart_wr = ~cart_direct & cart_wr;
wire cart_is_cram    = ~nCS & ~cart_addr[14];           // A000-BFFF
wire cart_is_reg_wr  = cart_wr & ~cart_a15;             // write to 0000-7FFF
wire cart_live_sel   = cart_direct ? (cart_rd | cart_wr)
                                   : ((cart_rd & cart_is_cram) | (cart_wr & (cart_is_cram | cart_is_reg_wr)));
wire cart_cram_live  = cart_physical_mode & cart_rd & (cart_is_cram | cart_direct);
// "Protect Cartridge Save": a write to the cartridge's RAM area (A000-BFFF) never reaches the
// cartridge. Mapper registers (0000-7FFF) stay writable, the game could not bank switch otherwise.
wire cart_wr_blocked = cart_protect & cart_wr & ~nCS & ~cart_addr[14];
wire cart_access = cart_physical_mode & cart_live_sel & ~cart_wr_blocked & ~bm_busy;
wire cart_read_access = cart_access & ~cart_wr;
wire cart_write_access = cart_access & cart_wr;
// PHI on the cartridge pin. The original core let it run free: one period per machine cycle,
// but with no fixed place in the cycle, and every pause of the CPU moved it. A reproduction
// cartridge (MBC3 clone with flash and RAM) was measured with a test program that moved the
// falling edge through the cycle: its RAM and its registers work with PHI falling 18 to 6 clocks
// (through the end of the cycle) after T2 begins, in double speed 10 to 2, and fail in between,
// first writes, then registers, then reads. So PHI is tied to the CPU: it falls in the middle
// of T1, which is the middle of that window, and rises in the middle of T3.
//
// The place in the cycle is counted in T states (phi_tq, 0 = T2) and clocks within one (phi_sub),
// not in clocks alone: whatever holds the CPU (a Rewind snapshot, HDMA, the start of Fast
// Forward) holds PHI with it, and the cycle after the pause looks like any other.
wire        bus_sync, cpu_tick;
wire        ff_on;
logic [1:0] phi_tq = 0;
logic [2:0] phi_sub = 0;
wire  [2:0] phi_tlast = speed ? 3'd3 : 3'd7;
wire  [2:0] phi_half  = speed ? 3'd2 : 3'd4;
always_ff @(posedge clk_sys) begin
  if (bus_sync)                  begin phi_tq <= 2'd0;          phi_sub <= 3'd1; end
  else if (cpu_tick)             begin phi_tq <= phi_tq + 2'd1; phi_sub <= 3'd0; end
  else if (phi_sub != phi_tlast) phi_sub <= phi_sub + 3'd1;
end
wire cart_phi_cpu = ~(((phi_tq == 2'd3) & (phi_sub >= phi_half)) | (phi_tq == 2'd0)
                      | ((phi_tq == 2'd1) & (phi_sub < phi_half)));

// Fast Forward. The CPU's T states are two clocks long then, far too short for a cartridge, so
// speedcontrol stops the CPU for 28 clocks when an access to the cartridge begins. In that time
// the cartridge gets one bus cycle of the measured shape, made here: PHI low after 4 clocks,
// /RD or /WR low after 8, /WR high after 16, PHI high after 20, data taken and /RD high after
// 24. The CPU finds the data in ffc_q when it goes on. ff_mode only changes between accesses.
logic       ff_mode = 0, acc_d = 0, ffc_run = 0, ffc_valid = 0, ffc_phi = 1, ffc_stb = 0;
logic [4:0] ffc = 0;
logic [7:0] ffc_q;
always_ff @(posedge clk_sys) begin
  acc_d <= cart_access;
  if (!cart_access) begin
    ff_mode   <= ff_on;
    ffc_run   <= 0;
    ffc_valid <= 0;
    ffc_phi   <= 1;
    ffc_stb   <= 0;
  end else if (ff_mode && !acc_d) begin
    ffc_run <= 1;
    ffc     <= 5'd1;
  end else if (ffc_run) begin
    ffc <= ffc + 5'd1;
    if (ffc == 5'd3)  ffc_phi <= 0;
    if (ffc == 5'd7)  ffc_stb <= 1;
    if (ffc == 5'd15 && cart_wr) ffc_stb <= 0;
    if (ffc == 5'd19) ffc_phi <= 1;
    if (ffc == 5'd23) begin
      ffc_stb   <= 0;
      ffc_run   <= 0;
      ffc_q     <= cart_tran_bank1;
      ffc_valid <= ~cart_wr;
    end
  end
end
wire cart_phi_pin = ff_mode ? ffc_phi : cart_phi_cpu;
wire cart_stb     = ff_mode ? ffc_stb : 1'b1;      // the access's strobe is on the pins

`ifdef link2p
localparam CRAM_AW = 14;  // 32 KiB of cartridge RAM per Game Boy, the block RAM does not hold more
`else
localparam CRAM_AW = 16;
`endif
wire  [1:0] sdram_ds     =  cart_download ? 2'b11 : {mbc_addr[0], ~mbc_addr[0]};
wire [15:0] sdram_do;
wire [15:0] sdram_di     =  cart_download ? ioctl_dout : 16'd0;
wire [23:0] sdram_addr   =  cart_download ? ioctl_addr[24:1] : {2'b00, mbc_addr[22:1]};
wire sdram_oe            = ~cart_download & cart_rd & ~cram_rd;
wire sdram_we            =  cart_download & dn_write;
wire sdram_refresh_force;
wire sdram_autorefresh   = !ff_on;

assign dram_cke = 1;

sdram sdram (
 // interface to the MT48LC16M16 chip
 .sd_data        ( dram_dq                ),
 .sd_addr        ( dram_a                 ),
 .sd_dqm         ( dram_dqm               ),
 .sd_cs          (                        ),
 .sd_ba          ( dram_ba                ),
 .sd_we          ( dram_we_n              ),
 .sd_ras         ( dram_ras_n             ),
 .sd_cas         ( dram_cas_n             ),
 .sd_clk         ( dram_clk               ),

  // system interface
 .clk            ( clk_ram                ),
 .sync           ( ce_cpu2x               ),
 .init           ( ~pll_core_locked_s     ),

 // cpu interface
 .din            ( sdram_di               ),
 .addr           ( sdram_addr             ),
 .ds             ( sdram_ds               ),
 .we             ( sdram_we               ),
 .oe             ( sdram_oe               ),
 .autorefresh    ( sdram_autorefresh      ),
 .refresh        ( sdram_refresh_force    ),
 .dout           ( sdram_do               )
);

wire [7:0] rom_do = (mbc_addr[0]) ? sdram_do[15:8] : sdram_do[7:0];
wire [7:0] ram_mask_file, cart_ram_size;
wire isGBC_game, isSGB_game;
wire cart_has_save;
wire [31:0] RTC_timestampOut;
wire [47:0] RTC_savedtimeOut;
wire rumbling;
wire RTC_inuse;

assign cart_wait_n = 1'b1;
assign cart_do = cart_cram_live ? (ffc_valid ? ffc_q : cart_tran_bank1) : cart_do_backend;
assign cart_oe = cart_cram_live ? 1'b1            : cart_direct ? 1'b0 : cart_oe_backend;

assign cart_tran_bank3     = bm_busy     ? bm_a[7:0]
                           : cart_access ? cart_addr[7:0] : {6'hzz, rumble_cart_rumble, 1'bz};
assign cart_tran_bank3_dir = 1'b1;

assign cart_tran_bank2     = !cart_physical_mode ? 8'hzz
                           : bm_busy             ? bm_a[15:8] : {cart_a15, cart_addr[14:8]};
assign cart_tran_bank2_dir = cart_physical_mode;

wire cart_data_drive       = bm_busy ? bm_dout_en : cart_write_access;
assign cart_tran_bank1     = !cart_data_drive ? 8'hzz : bm_busy ? bm_dout : cart_di;
assign cart_tran_bank1_dir = cart_data_drive;

// {PHI, /WR, /RD, /CS}
assign cart_tran_bank0     = !cart_physical_mode ? {1'bz, rumble_cart_wr, 2'hz}
                           : bm_busy             ? {bm_phi, bm_wr_n, bm_rd_n, bm_cs_n}
                           : {cart_phi_pin,
                              cart_access ? ~(cart_wr & cart_stb) : rumble_cart_wr,
                              cart_access ? ~(~cart_wr & cart_stb) : 1'b1,
                              cart_access ? nCS : 1'b1};
assign cart_tran_bank0_dir = 1'b1;

cart_bus cart_bus
(
  .clk          ( clk_sys         ),

  .dump_start   ( dump_start      ),
  .dump_active  ( dump_active     ),
  .dump_done    ( dump_done       ),
  .dump_bank    ( dump_bank       ),
  .dump_banks   ( dump_banks      ),
  .dump_frac    ( dump_frac       ),

  .copy_ram     ( cart_backup_en  ),
  .ram_wr       ( bm_ram_wr       ),
  .ram_waddr    ( bm_ram_waddr    ),
  .ram_wdata    ( bm_ram_wdata    ),
  .ram_bytes    ( cart_ram_bytes  ),
  .title        ( cart_title      ),
  .checksum     ( cart_checksum   ),

  .replay_start ( replay_start    ),
  .replay_en    ( sh_en           ),
  .replay_bank  ( sh_bank         ),
  .replay_mode  ( sh_mode         ),
  .busy         ( bm_busy         ),

  .bus_a        ( bm_a            ),
  .bus_rd_n     ( bm_rd_n         ),
  .bus_wr_n     ( bm_wr_n         ),
  .bus_phi      ( bm_phi          ),
  .bus_cs_n     ( bm_cs_n         ),
  .bus_dout     ( bm_dout         ),
  .bus_dout_en  ( bm_dout_en      ),
  .bus_din      ( cart_tran_bank1 ),

  .ioctl_wr     ( dump_wr         ),
  .ioctl_addr   ( dump_addr       ),
  .ioctl_dout   ( dump_dout       )
);

// SD backup: the copy of the cartridge's RAM sits in the emulated mapper's RAM (written through
// its save file port below); the Pocket then reads it at 0x2xxxxxxx into a file of its own.
// The game starts when that is done.
localparam BACKUP_PREFIX = `isgbc ? "/Saves/gbc/florianalber.GBCPlus/" : "/Saves/gb/florianalber.GBPlus/";

logic backup_req_74;
synch_3 s13 (backup_req,      backup_req_74,     clk_74a);
synch_3 s14 (backup_finished, backup_finished_s, clk_sys);

cart_backup #(.PREFIX(BACKUP_PREFIX), .TIMEOUT_BITS(29)) cart_backup
(
  .clk            ( clk_74a                    ),

  .start          ( backup_req_74              ),
  .title          ( cart_title                 ),
  .checksum       ( cart_checksum              ),
  .ring           ( rtc_epoch_seconds[18:16]   ),
  .bytes          ( cart_ram_bytes             ),
  .finished       ( backup_finished            ),
  .failed         (                            ),

  .bridge_addr    ( bridge_addr                ),
  .bridge_rd      ( bridge_rd                  ),
  .bridge_rd_data ( backup_rd_data             ),

  .cmd_open       ( cb_open                    ),
  .cmd_write      ( cb_write                   ),
  .cmd_done       ( target_dataslot_done       ),
  .cmd_err        ( target_dataslot_err        ),
  .cmd_id         ( cb_id                      ),
  .cmd_bridgeaddr ( cb_baddr                   ),
  .cmd_length     ( cb_len                     )
);

// Memories made during Play Cartridge (copy mode): the Pocket forgets them when the core is
// closed, so the last one made from the menu also goes into a file of the core's own, and the
// menu entry "Load Last Memory" brings it back. See mem_mirror.sv and rewind_ctrl.sv.
localparam MIRROR_PATH0 = `isgbc ? "/Saves/gbc/common/" : "/Saves/gb/common/";

logic mirror_ready_74, mirror_load_sent, mirror_sent_t = 0, mirror_sent_s1 = 0;
logic [18:0] mirror_bytes_74, mirror_size_74;
synch_3 s20 (mirror_ready,    mirror_ready_74,  clk_74a);
synch_3 s21 (mirror_on,       mirror_on_74,     clk_74a);
synch_3 s22 (mirror_finished, mirror_written,   clk_sys);
synch_3 #(.WIDTH(19)) s23 (mirror_bytes,              mirror_bytes_74, clk_74a);  // stable while ready
synch_3 #(.WIDTH(19)) s24 (savestate_size[18:0],      mirror_size_74,  clk_74a);  // stable while playing
assign backup_sel = backup_req_74;

always_ff @(posedge clk_74a) if (mirror_load_sent) mirror_sent_t <= ~mirror_sent_t;
logic mirror_sent_ts;
synch_3 s25 (mirror_sent_t, mirror_sent_ts, clk_sys);
always_ff @(posedge clk_sys) mirror_sent_s1 <= mirror_sent_ts;
assign mirror_load_sent_s = mirror_sent_ts ^ mirror_sent_s1;

mem_mirror #(.PATH0(MIRROR_PATH0), .PATH1(BACKUP_PREFIX)) mem_mirror
(
  .clk            ( clk_74a                    ),

  .save           ( mirror_ready_74 & ~backup_req_74 ),
  .save_bytes     ( mirror_bytes_74            ),
  .load           ( mirror_load_req & ~backup_req_74 ),
  .load_bytes     ( mirror_size_74             ),
  .title          ( cart_title                 ),
  .checksum       ( cart_checksum              ),
  .finished       ( mirror_finished            ),
  .failed         (                            ),
  .load_sent      ( mirror_load_sent           ),
  .diag           (                            ),

  .bridge_addr    ( bridge_addr                ),
  .bridge_rd      ( bridge_rd                  ),
  .bridge_rd_data ( mirror_struct_data         ),

  .cmd_open       ( mm_open                    ),
  .cmd_write      ( mm_write                   ),
  .cmd_read       ( mm_read                    ),
  .cmd_done       ( target_dataslot_done       ),
  .cmd_err        ( target_dataslot_err        ),
  .cmd_id         ( mm_id                      ),
  .cmd_bridgeaddr ( mm_baddr                   ),
  .cmd_length     ( mm_len                     )
);

assign target_dataslot_openfile   = backup_sel ? cb_open  : mm_open;
assign target_dataslot_write      = backup_sel ? cb_write : mm_write;
assign target_dataslot_read       = backup_sel ? 1'b0     : mm_read;
assign target_dataslot_id         = backup_sel ? cb_id    : mm_id;
assign target_dataslot_bridgeaddr = backup_sel ? cb_baddr : mm_baddr;
assign target_dataslot_length     = backup_sel ? cb_len   : mm_len;

// the copy in PSRAM, read by the Pocket at 0x5xxxxxxx
data_unloader #(
  .ADDRESS_MASK_UPPER_4 ( 4'h5 ),
  .ADDRESS_SIZE         ( 19   ),
  .READ_MEM_CLOCK_DELAY ( 24   ),
  .INPUT_WORD_SIZE      ( 2    )
) mirror_unloader (
  .clk_74a              ( clk_74a              ),
  .clk_memory           ( clk_sys              ),
  .bridge_rd            ( bridge_rd            ),
  .bridge_endian_little ( bridge_endian_little ),
  .bridge_addr          ( bridge_addr          ),
  .bridge_rd_data       ( mirror_rd_data       ),
  .read_en              ( mirror_rd_en         ),
  .read_addr            ( mirror_rd_addr       ),
  .read_data            ( mirror_rd_q          )
);

// The RAM related mapper registers as the game last wrote them. They are part of the savestate;
// after a load (and after a reset, where they are zero) they are written to the cartridge again.
eReg_SavestateV #(0, 39, 23, 0, 64'h0000000000000000) iREG_SAVESTATE_CartBus (clk_sys, SaveStateExt_Din, SaveStateExt_Adr, SaveStateExt_wren, SaveStateExt_rst, ss_cartbus_dout, {sh_mode, sh_bank, sh_en}, ss_cartbus);

wire cart_small_ram = (ram_mask_file == 8'h01); // MBC2 and MBC7: registers decode A8

always_ff @(posedge clk_sys) begin : cart_dump_ctrl
  reg reset_1, load_1, dump_active_1;

  dump_start   <= 0;
  replay_start <= 0;
  reset_1      <= reset;
  load_1       <= SaveStateExt_load;
  dump_active_1 <= dump_active;

  // one dump per "Play Cartridge", once the BIOS files are in
  if (!cart_physical_mode) begin
    cart_dump_seen <= 0;
    cart_dumped    <= 0;
    cart_direct    <= 0;
    backup_req     <= 0;
  end else if (!cart_dump_seen) begin
    if (pll_core_locked_s && reset_n_s && !ioctl_download_s) begin
      cart_dump_seen <= 1;
      cart_direct    <= cart_direct_en;
      cart_dumped    <= cart_direct_en;   // nothing to copy
      dump_start     <= ~cart_direct_en;
    end
  end else if (dump_active_1 && !dump_active) begin
    cart_dumped <= 1;
    backup_req  <= (cart_ram_bytes != 0);
  end else if (backup_finished_s) begin
    backup_req  <= 0;
  end

  if (reset) begin
    {sh_mode, sh_bank, sh_en} <= 24'd0;
  end else if (SaveStateExt_load) begin
    {sh_mode, sh_bank, sh_en} <= ss_cartbus;
  end else if (cart_is_reg_wr) begin
    case (cart_addr[14:13])
      2'b00: if (!cart_small_ram || !cart_addr[8]) sh_en <= cart_di;
      2'b01: if ( cart_small_ram && !cart_addr[8]) sh_en <= cart_di;
      2'b10: sh_bank <= cart_di;
      2'b11: sh_mode <= cart_di;
    endcase
  end

  if (cart_physical_mode && cart_dumped && !cart_direct && ((reset_1 && !reset) || load_1)) replay_start <= 1;

  // a Memory or Sleep save waits for the same window, but for two seconds at most
  if (!cart_save_busy)        cart_hold_cnt <= 0;
  else if (!cart_hold_cnt[26]) cart_hold_cnt <= cart_hold_cnt + 1'd1;

  // about half a second after the game last wrote to the cartridge's RAM: Rewind waits
  if (cart_physical_mode && cart_write_access && cart_is_cram) cart_save_cnt <= '1;
  else if (cart_save_cnt != 0) cart_save_cnt <= cart_save_cnt - 1'd1;
end

wire cart_save_busy = (cart_save_cnt != 0);
wire cart_save_hold = cart_physical_mode & cart_save_busy & ~cart_hold_cnt[26];

assign cart_tran_pin30       = 1'b0;
assign cart_tran_pin30_dir   = 1'b0;
assign cart_pin30_pwroff_reset = 1'b1;

assign cart_tran_pin31       = 1'bz;
assign cart_tran_pin31_dir   = 1'b0;

rumbler rumbler_module
(
  .clk          ( clk_sys             ),
  .reset        ( reset               ),
  .rumble_en    ( rumble_en           ),
  .rumbling     ( rumbling            ),
  .cart_wr      ( rumble_cart_wr      ),
  .cart_rumble  ( rumble_cart_rumble  )
);

reg ce_32k; // 32768Hz clock for RTC
reg [9:0] ce_32k_div;
always_ff @(posedge clk_sys) begin
  ce_32k_div  <=  ce_32k_div + 1'b1;
  ce_32k      <= !ce_32k_div;
end

logic [32:0] rtc_data_s;

sync_fifo #(
  .WIDTH ( 33 )
) RTC_FIFO(
  .clk_write  ( clk_74a                         ),
  .clk_read   ( clk_sys                         ),

  .write_en   ( rtc_valid                       ),
  .data       ( {rtc_valid, rtc_epoch_seconds}  ),
  .data_s     ( rtc_data_s                      ),
  .write_en_s (                                 )
);

cart_top #(.CRAM_AW(CRAM_AW)) cart
(
  .reset                      ( reset                   ),

  .clk_sys                    ( clk_sys                 ),
  .ce_cpu                     ( ce_cpu                  ),
  .ce_cpu2x                   ( ce_cpu2x                ),
  .speed                      ( speed                   ),
  .megaduck                   ( 0                       ),
  .mapper_sel                 ( 0                       ),

  .cart_addr                  ( cart_addr               ),
  .cart_a15                   ( cart_a15                ),
  .cart_rd                    ( backend_cart_rd         ),
  .cart_wr                    ( backend_cart_wr         ),
  .cart_do                    ( cart_do_backend         ),
  .cart_di                    ( cart_di                 ),
  .cart_oe                    ( cart_oe_backend         ),

  .nCS                        ( nCS                     ),

  .mbc_addr                   ( mbc_addr                ),

  .dn_write                   ( dn_write                ),
  .cart_ready                 ( cart_ready              ),

  .cram_rd                    ( cram_rd                 ),
  .cram_wr                    ( cram_wr                 ),

  .cart_download              ( cart_download           ),

  .ram_mask_file              ( ram_mask_file           ),
  .ram_size                   ( cart_ram_size           ),
  .has_save                   ( cart_has_save           ),

  .isGBC_game                 ( isGBC_game              ),
  .isSGB_game                 ( isSGB_game              ),

  .ioctl_wr                   ( ioctl_wr                ),
  .ioctl_addr                 ( ioctl_addr              ),
  .ioctl_dout                 ( ioctl_dout              ),

  .bk_wr                      ( dump_active ? bm_ram_wr            : bk_wr   ),
  .bk_rtc_wr                  ( bk_rtc_wr               ),
  .bk_addr                    ( dump_active ? {1'b0, bm_ram_waddr} : bk_addr ),
  .bk_data                    ( dump_active ? bm_ram_wdata         : bk_data ),
  .bk_q                       ( bk_q                    ),
  .img_size                   ( loaded_save_size        ),

  .rom_di                     ( rom_do                  ),

  .joystick_analog_0          ( 0                       ),

  .ce_32k                     ( ce_32k                  ),
  .RTC_time                   ( rtc_data_s              ),
  .RTC_timestampOut           ( RTC_timestampOut        ),
  .RTC_savedtimeOut           ( RTC_savedtimeOut        ),
  .RTC_inuse                  ( RTC_inuse               ),

  .SaveStateExt_Din           ( SaveStateExt_Din        ),
  .SaveStateExt_Adr           ( SaveStateExt_Adr        ),
  .SaveStateExt_wren          ( SaveStateExt_wren       ),
  .SaveStateExt_rst           ( SaveStateExt_rst        ),
  .SaveStateExt_Dout          ( SaveStateExt_Dout       ),
  .savestate_load             ( SaveStateExt_load       ),
  .sleep_savestate            ( sleep_savestate         ),

  .Savestate_CRAMAddr         ( Savestate_CRAMAddr      ),
  .Savestate_CRAMRWrEn        ( Savestate_CRAMRWrEn     ),
  .Savestate_CRAMWriteData    ( Savestate_CRAMWriteData ),
  .Savestate_CRAMReadData     ( Savestate_CRAMReadData  ),
  
  .rumbling                   ( rumbling                )
);

reg [127:0] palette = 128'h828214517356305A5F1A3B4900000000;

always_ff @(posedge clk_sys) begin
  if (palette_download & ioctl_wr) begin
    palette[127:0] <= {palette[111:0], ioctl_dout[7:0], ioctl_dout[15:8]};
  end
end

wire lcd_clkena;
wire [14:0] lcd_data;
wire [1:0] lcd_mode;
wire [1:0] lcd_data_gb;
wire lcd_on;
wire lcd_vsync;

wire DMA_on;

`ifdef link2p
wire reset = (~reset_n_s | (external_reset_s & loading_done) | cart_download | cart2_download | boot_download | (cart_physical_mode & ~cart_dumped));
`else
wire reset = (~reset_n_s | (external_reset_s & loading_done) | cart_download | boot_download | (cart_physical_mode & (~cart_dumped | backup_req)));
`endif
wire speed;

wire [15:0] GB_AUDIO_L;
wire [15:0] GB_AUDIO_R;

wire sc_int_clock_out, ser_clk_out, ser_clk_in;

wire ser_data_out;
`ifdef link2p
// the two Game Boys are wired to each other, the link port of the Pocket is not used
wire sc2_int_clock_out, ser2_clk_out, ser2_data_out;
wire ser_data_in = ser2_data_out;
assign port_tran_so = 1'bZ;
always_comb begin
  port_tran_so_dir  = 1'b0;
  port_tran_si_dir  = 1'b0;
  port_tran_sck_dir = 1'b0;
  port_tran_sck     = 1'bZ;
  ser_clk_in        = ser2_clk_out;
end
`else
wire ser_data_in = port_tran_si;
assign port_tran_so = ser_data_out;
always_comb begin
  port_tran_so_dir  = 1'b1;
  port_tran_si_dir  = 1'b0;
  ser_clk_in        = port_tran_sck;
  port_tran_sck_dir = sc_int_clock_out;

  if (sc_int_clock_out) begin
    port_tran_sck = ser_clk_out;
  end else begin
    port_tran_sck = 1'bZ;
  end                   
end
`endif

// Boot ROM: it runs as before (header check, and on the GBC the colour palette for a
// Game Boy game), but as fast as the core can go, silent and behind a black picture.
// The game appears about 0.5 s after the start instead of after the logo.
wire boot_rom_on;
reg  boot_fast = 0;
always_ff @(posedge clk_sys) boot_fast <= boot_rom_on & loading_done & ~reset;

// the gameboy itself
gb gb
(
  .reset                  ( reset | ~loading_done   ),
  
  .clk_sys                ( clk_sys                 ),
  .ce                     ( ce_cpu                  ),   // the whole gameboy runs on 4mhnz
  .ce_2x                  ( ce_cpu2x                ),   // ~8MHz in dualspeed mode (GBC)
  
  .isGBC                  ( isGBC                   ),
  .real_cgb_boot          ( 1                       ),  
  .isSGB                  ( sgb_en & ~isGBC         ),
  .megaduck               ( 0                       ),

  .joy_p54                ( joy_p54                 ),
`ifdef link2p
  .joy_din                ( joy1_din                ),
`else
  .joy_din                ( joy_do_sgb              ),
`endif

  // interface to the "external" game cartridge
  .ext_bus_addr           ( cart_addr               ),
  .ext_bus_a15            ( cart_a15                ),
  .cart_rd                ( cart_rd                 ),
  .cart_wr                ( cart_wr                 ),
  .cart_do                ( cart_do                 ),
  .cart_di                ( cart_di                 ),
  .cart_oe                ( cart_oe                 ),
  .cart_wait_n            ( cart_wait_n             ),

  .nCS                    ( nCS                     ),
  .bus_sync               ( bus_sync                ),
  .cpu_tick               ( cpu_tick                ),

  .boot_gba_en            ( gba_en                  ),
  .fast_boot_en           ( 0                       ),
  .boot_rom_on            ( boot_rom_on             ),

  .cgb_boot_download      ( cgb_boot_download       ),
  .dmg_boot_download      ( dmg_boot_download       ),
  .sgb_boot_download      ( sgb_boot_download       ),
  .ioctl_wr               ( ioctl_wr                ),
  .ioctl_addr             ( ioctl_addr              ),
  .ioctl_dout             ( ioctl_dout              ),

  // audio
  .audio_l                ( GB_AUDIO_L              ),
  .audio_r                ( GB_AUDIO_R              ),
  .audio_no_pops          ( audio_no_pops           ),
  
  // interface to the lcd
  .lcd_clkena             ( lcd_clkena              ),
  .lcd_data               ( lcd_data                ),
  .lcd_data_gb            ( lcd_data_gb             ),
  .lcd_mode               ( lcd_mode                ),
  .lcd_on                 ( lcd_on                  ),
  .lcd_vsync              ( lcd_vsync               ),
  
  .speed                  ( speed                   ),
  .DMA_on                 ( DMA_on                  ),
  
  // serial port
  .sc_int_clock2          ( sc_int_clock_out        ),
  .serial_clk_in          ( ser_clk_in              ),
  .serial_data_in         ( ser_data_in             ),
  .serial_clk_out         ( ser_clk_out             ),
  .serial_data_out        ( ser_data_out            ),
  
  // savestates
  .cart_ram_size          ( cart_ram_size           ),
  .save_state             ( ss_save                 ),
  .load_state             ( ss_load                 ),
  .sleep_savestate        ( sleep_savestate         ),

  .SaveStateExt_Din       ( SaveStateExt_Din        ),
  .SaveStateExt_Adr       ( SaveStateExt_Adr        ),
  .SaveStateExt_wren      ( SaveStateExt_wren       ),
  .SaveStateExt_rst       ( SaveStateExt_rst        ),
  .SaveStateExt_Dout      ( SaveStateExt_Dout | ss_cartbus_dout ),
  .SaveStateExt_load      ( SaveStateExt_load       ),
  
  .Savestate_CRAMAddr     ( Savestate_CRAMAddr      ),
  .Savestate_CRAMRWrEn    ( Savestate_CRAMRWrEn     ),
  .Savestate_CRAMWriteData( Savestate_CRAMWriteData ),
  .Savestate_CRAMReadData ( Savestate_CRAMReadData  ),
  
  .SAVE_out_Din           ( ss_din                  ), // data read from savestate
  .SAVE_out_Dout          ( ss_dout                 ), // data written to savestate
  .SAVE_out_Adr           ( ss_addr                 ), // all addresses are DWORD addresses!
  .SAVE_out_rnw           ( ss_rnw                  ), // read = 1, write = 0
  .SAVE_out_ena           ( ss_req                  ), // one cycle high for each action
  .SAVE_out_be            ( ss_be                   ),            
  .SAVE_out_done          ( ss_ack                  )  // should be one cycle high when write is done or read value is valid
);

// Sound

wire [15:0] audio_l, audio_r;

`ifdef link2p
assign audio_l = ((fast_forward && ~ff_snd_en) || boot_fast) ? 16'd0 : view2 ? GB2_AUDIO_L : GB_AUDIO_L;
assign audio_r = ((fast_forward && ~ff_snd_en) || boot_fast) ? 16'd0 : view2 ? GB2_AUDIO_R : GB_AUDIO_R;
`else
assign audio_l = ((fast_forward && ~ff_snd_en) || boot_fast) ? 16'd0 : GB_AUDIO_L;
assign audio_r = ((fast_forward && ~ff_snd_en) || boot_fast) ? 16'd0 : GB_AUDIO_R;
`endif

audio_mixer #(
  .DW     ( 16  ),
  .STEREO ( 1   )
) audio_mixer (
  .clk_74b      ( clk_74b     ),
  .clk_audio    ( clk_sys     ),

  .vol_att      ( 0           ),
  .mix          ( 0           ),

  .is_signed    ( 1           ),
  .core_l       ( audio_l     ),
  .core_r       ( audio_r     ),

  .audio_mclk   ( audio_mclk  ),
  .audio_lrck   ( audio_lrck  ),
  .audio_dac    ( audio_dac   )
);

// the lcd to vga converter
wire ce_pix;
wire [8:0] h_cnt, v_cnt;
wire h_end;

// The Game Boy does not run at 1x: the output does not follow its frame starts (see lcd.v)
wire video_unsynced;

`ifdef link2p
// the other Game Boy, scaled down for the small picture in the corner
wire        pip_wr;
wire [12:0] pip_waddr;
wire [14:0] pip_wdata;

link_pip link_pip
(
  .clk        ( clk_sys                              ),
  .ce         ( ce_cpu                               ),
  .lcd_on     ( view2 ? lcd_on     : lcd2_on         ),
  .lcd_clkena ( view2 ? lcd_clkena : lcd2_clkena     ),
  .lcd_mode   ( view2 ? lcd_mode   : lcd2_mode       ),
  .lcd_data   ( view2 ? lcd_data   : lcd2_data       ),
  .wr         ( pip_wr                               ),
  .waddr      ( pip_waddr                            ),
  .wdata      ( pip_wdata                            )
);

lcd #(.PIP(1)) lcd
(
  .pip_en         ( pip_en                  ),
  .pip_wr         ( pip_wr                  ),
  .pip_waddr      ( pip_waddr               ),
  .pip_wdata      ( pip_wdata               ),
`else
lcd lcd
(
  .pip_en         ( 1'b0                    ),
  .pip_wr         ( 1'b0                    ),
  .pip_waddr      ( 13'd0                   ),
  .pip_wdata      ( 15'd0                   ),
`endif
  // serial interface
  .clk_sys        ( clk_sys                 ),
  .ce             ( ce_cpu                  ),

  .lcd_clkena     ( sgb_lcd_clkena          ),
  .data           ( sgb_lcd_data            ),
  .mode           ( sgb_lcd_mode            ),  // used to detect begin of new lines and frames
  .on             ( sgb_lcd_on              ),
  .lcd_vs         ( sgb_lcd_vsync           ),
  .shadow         ( 0                       ),

  .isGBC          ( isGBC                   ),

  .tint           ( |tint & ~bw_en          ),
  .inv            ( 0                       ),
  .originalcolors ( originalcolors          ),
  .analog_wide    ( 0                       ),

  // Palettes
  .pal1           ( palette[127:104]        ),
  .pal2           ( palette[103:80]         ),
  .pal3           ( palette[79:56]          ),
  .pal4           ( palette[55:32]          ),

  .sgb_border_pix ( sgb_border_pix          ),
  .sgb_pal_en     ( sgb_pal_en              ),
  .sgb_en         ( sgb_border_en & sgb_en  ),
  .sgb_freeze     ( sgb_lcd_freeze          ),
  .unsynced       ( video_unsynced          ),

  .clk_vid        ( clk_ram                 ),
  .hs             ( video_hs_gb             ),
  .vs             ( video_vs_gb             ),
  .hbl            ( h_blank                 ),
  .vbl            ( v_blank                 ),
  .r              ( video_rgb_gb[23:16]     ),
  .g              ( video_rgb_gb[15:8]      ),
  .b              ( video_rgb_gb[7:0]       ),
  .ce_pix         ( ce_pix                  ),
  .h_cnt          ( h_cnt                   ),
  .v_cnt          ( v_cnt                   ),
  .h_end          ( h_end                   )
);

wire [1:0] joy_p54;
wire [3:0] joy_do_sgb;
wire [14:0] sgb_lcd_data;
wire [15:0] sgb_border_pix;
wire sgb_lcd_clkena, sgb_lcd_on, sgb_lcd_vsync, sgb_lcd_freeze;
wire [1:0] sgb_lcd_mode;
wire sgb_pal_en;

wire [7:0] joystick_0 = {cont1_key_s[15], cont1_key_s[14], cont1_key_s[5], cont1_key_s[4], cont1_key_s[0], cont1_key_s[1], cont1_key_s[2], cont1_key_s[3]};
wire [7:0] joystick_1 = {cont2_key_s[15], cont2_key_s[14], cont2_key_s[5], cont2_key_s[4], cont2_key_s[0], cont2_key_s[1], cont2_key_s[2], cont2_key_s[3]};
wire [7:0] joystick_2 = {cont3_key_s[15], cont3_key_s[14], cont3_key_s[5], cont3_key_s[4], cont3_key_s[0], cont3_key_s[1], cont3_key_s[2], cont3_key_s[3]};
wire [7:0] joystick_3 = {cont4_key_s[15], cont4_key_s[14], cont4_key_s[5], cont4_key_s[4], cont4_key_s[0], cont4_key_s[1], cont4_key_s[2], cont4_key_s[3]};

sgb sgb (
  .reset              ( reset | ~loading_done         ),
  .clk_sys            ( clk_sys                       ),
  .ce                 ( ce_cpu                        ),

  .clk_vid            ( clk_ram                       ),
  .ce_pix             ( ce_pix                        ),

  .joystick_0         ( joystick_0                    ),
  .joystick_1         ( joystick_1                    ),
  .joystick_2         ( joystick_2                    ),
  .joystick_3         ( joystick_3                    ),
  .joy_p54            ( joy_p54                       ),
  .joy_do             ( joy_do_sgb                    ),

  .sgb_en             ( sgb_en & isSGB_game & ~isGBC  ),
  .tint               ( tint[1] & ~bw_en              ),
  .isGBC_game         ( isGBC & isGBC_game            ),

`ifdef link2p
  // one picture: the LCD stream of the Game Boy that is on screen
  .lcd_on             ( view2 ? lcd2_on      : lcd_on      ),
  .lcd_clkena         ( view2 ? lcd2_clkena  : lcd_clkena  ),
  .lcd_data           ( view2 ? lcd2_data    : lcd_data    ),
  .lcd_data_gb        ( view2 ? lcd2_data_gb : lcd_data_gb ),
  .lcd_mode           ( view2 ? lcd2_mode    : lcd_mode    ),
  .lcd_vsync          ( view2 ? lcd2_vsync   : lcd_vsync   ),
`else
  .lcd_on             ( lcd_on                        ),
  .lcd_clkena         ( lcd_clkena                    ),
  .lcd_data           ( lcd_data                      ),
  .lcd_data_gb        ( lcd_data_gb                   ),
  .lcd_mode           ( lcd_mode                      ),
  .lcd_vsync          ( lcd_vsync                     ),
`endif

  .h_cnt              ( h_cnt                         ),
  .v_cnt              ( v_cnt                         ),
  .h_end              ( h_end                         ),

  .border_download    ( sgb_border_download           ),
  .ioctl_wr           ( ioctl_wr                      ),
  .ioctl_addr         ( ioctl_addr                    ),
  .ioctl_dout         ( ioctl_dout                    ),

  .sgb_border_pix     ( sgb_border_pix                ),
  .sgb_pal_en         ( sgb_pal_en                    ),
  .sgb_lcd_data       ( sgb_lcd_data                  ),
  .sgb_lcd_on         ( sgb_lcd_on                    ),
  .sgb_lcd_freeze     ( sgb_lcd_freeze                ),
  .sgb_lcd_clkena     ( sgb_lcd_clkena                ),
  .sgb_lcd_mode       ( sgb_lcd_mode                  ),
  .sgb_lcd_vsync      ( sgb_lcd_vsync                 )
);

`ifdef link2p
//////////////////////////// Link variant: the second Game Boy ////////////////////////////

// Left trigger: the other Game Boy comes on screen. The Pocket's buttons (controller 1) go to
// the Game Boy on screen, a second controller on the Dock plays the other one.
always_ff @(posedge clk_sys) begin : view_switch
  reg trig_1;
  trig_1 <= cont1_key_s[8];
  if (cont1_key_s[8] & ~trig_1) view2 <= ~view2;
end

wire [1:0] joy2_p54;
wire [7:0] pad_gb1 = view2 ? joystick_1 : joystick_0;   // {start, select, B, A, up, down, left, right}
wire [7:0] pad_gb2 = view2 ? joystick_0 : joystick_1;
wire [3:0] joy1_din = (~{pad_gb1[2], pad_gb1[3], pad_gb1[1], pad_gb1[0]} | {4{joy_p54[0]}})
                    & (~{pad_gb1[7], pad_gb1[6], pad_gb1[5], pad_gb1[4]} | {4{joy_p54[1]}});
wire [3:0] joy2_din = (~{pad_gb2[2], pad_gb2[3], pad_gb2[1], pad_gb2[0]} | {4{joy2_p54[0]}})
                    & (~{pad_gb2[7], pad_gb2[6], pad_gb2[5], pad_gb2[4]} | {4{joy2_p54[1]}});

wire [14:0] cart2_addr;
wire [22:0] mbc2_addr;
wire cart2_a15, cart2_rd, cart2_wr, cart2_oe, nCS2, speed2;
wire [7:0] cart2_di, cart2_do, cart2_ram_size, rom2_do, ram2_mask_file;
wire cart2_has_save, RTC2_inuse;
wire [31:0] RTC2_timestampOut;
wire [47:0] RTC2_savedtimeOut;
wire bk2_wr, bk2_rtc_wr;
wire [16:0] bk2_addr;
wire [15:0] bk2_data, bk2_q;

gb gb2
(
  .reset                  ( reset | ~loading_done2  ),
  .clk_sys                ( clk_sys                 ),
  .ce                     ( ce_cpu                  ),
  .ce_2x                  ( ce_cpu2x                ),
  .isGBC                  ( isGBC                   ),
  .real_cgb_boot          ( 1                       ),
  .isSGB                  ( 0                       ),
  .megaduck               ( 0                       ),
  .joy_p54                ( joy2_p54                ),
  .joy_din                ( joy2_din                ),
  .ext_bus_addr           ( cart2_addr              ),
  .ext_bus_a15            ( cart2_a15               ),
  .cart_rd                ( cart2_rd                ),
  .cart_wr                ( cart2_wr                ),
  .cart_do                ( cart2_do                ),
  .cart_di                ( cart2_di                ),
  .cart_oe                ( cart2_oe                ),
  .cart_wait_n            ( 1'b1                    ),
  .nCS                    ( nCS2                    ),
  .boot_gba_en            ( gba_en                  ),
  .fast_boot_en           ( 0                       ),
  .cgb_boot_download      ( cgb_boot_download       ),
  .dmg_boot_download      ( dmg_boot_download       ),
  .sgb_boot_download      ( sgb_boot_download       ),
  .ioctl_wr               ( ioctl_wr                ),
  .ioctl_addr             ( ioctl_addr              ),
  .ioctl_dout             ( ioctl_dout              ),
  .audio_l                ( GB2_AUDIO_L             ),
  .audio_r                ( GB2_AUDIO_R             ),
  .audio_no_pops          ( audio_no_pops           ),
  .lcd_clkena             ( lcd2_clkena             ),
  .lcd_data               ( lcd2_data               ),
  .lcd_data_gb            ( lcd2_data_gb            ),
  .lcd_mode               ( lcd2_mode               ),
  .lcd_on                 ( lcd2_on                 ),
  .lcd_vsync              ( lcd2_vsync              ),
  .speed                  ( speed2                  ),
  .DMA_on                 ( DMA2_on                 ),
  // the link cable: each side hears the other's clock and data
  .sc_int_clock2          ( sc2_int_clock_out       ),
  .serial_clk_in          ( ser_clk_out             ),
  .serial_data_in         ( ser_data_out            ),
  .serial_clk_out         ( ser2_clk_out            ),
  .serial_data_out        ( ser2_data_out           ),
  // no savestates
  .cart_ram_size          ( cart2_ram_size          ),
  .save_state             ( 1'b0                    ),
  .load_state             ( 1'b0                    ),
  .sleep_savestate        (                         ),
  .SaveStateExt_Din       (                         ),
  .SaveStateExt_Adr       (                         ),
  .SaveStateExt_wren      (                         ),
  .SaveStateExt_rst       (                         ),
  .SaveStateExt_Dout      ( 64'd0                   ),
  .SaveStateExt_load      (                         ),
  .Savestate_CRAMAddr     (                         ),
  .Savestate_CRAMRWrEn    (                         ),
  .Savestate_CRAMWriteData(                         ),
  .Savestate_CRAMReadData ( 8'd0                    ),
  .SAVE_out_Din           (                         ),
  .SAVE_out_Dout          ( 64'd0                   ),
  .SAVE_out_Adr           (                         ),
  .SAVE_out_rnw           (                         ),
  .SAVE_out_ena           (                         ),
  .SAVE_out_be            (                         ),
  .SAVE_out_done          ( 1'b0                    )
);

cart_top #(.CRAM_AW(CRAM_AW)) cart2
(
  .reset                      ( reset                   ),
  .clk_sys                    ( clk_sys                 ),
  .ce_cpu                     ( ce_cpu                  ),
  .ce_cpu2x                   ( ce_cpu2x                ),
  .speed                      ( speed2                  ),
  .megaduck                   ( 0                       ),
  .mapper_sel                 ( 0                       ),
  .cart_addr                  ( cart2_addr              ),
  .cart_a15                   ( cart2_a15               ),
  .cart_rd                    ( cart2_rd                ),
  .cart_wr                    ( cart2_wr                ),
  .cart_do                    ( cart2_do                ),
  .cart_di                    ( cart2_di                ),
  .cart_oe                    ( cart2_oe                ),
  .nCS                        ( nCS2                    ),
  .mbc_addr                   ( mbc2_addr               ),
  .dn_write                   (                         ),
  .cart_ready                 (                         ),
  .cram_rd                    (                         ),
  .cram_wr                    (                         ),
  .cart_download              ( cart2_download          ),
  .ram_mask_file              ( ram2_mask_file          ),
  .ram_size                   ( cart2_ram_size          ),
  .has_save                   ( cart2_has_save          ),
  .isGBC_game                 (                         ),
  .isSGB_game                 (                         ),
  .ioctl_wr                   ( ioctl_wr                ),
  .ioctl_addr                 ( ioctl_addr              ),
  .ioctl_dout                 ( ioctl_dout              ),
  .bk_wr                      ( bk2_wr                  ),
  .bk_rtc_wr                  ( bk2_rtc_wr              ),
  .bk_addr                    ( bk2_addr                ),
  .bk_data                    ( bk2_data                ),
  .bk_q                       ( bk2_q                   ),
  .img_size                   ( 64'd0                   ),
  .rom_di                     ( rom2_do                 ),
  .joystick_analog_0          ( 0                       ),
  .ce_32k                     ( ce_32k                  ),
  .RTC_time                   ( rtc_data_s              ),
  .RTC_timestampOut           ( RTC2_timestampOut       ),
  .RTC_savedtimeOut           ( RTC2_savedtimeOut       ),
  .RTC_inuse                  ( RTC2_inuse              ),
  .SaveStateExt_Din           ( 64'd0                   ),
  .SaveStateExt_Adr           ( 10'd0                   ),
  .SaveStateExt_wren          ( 1'b0                    ),
  .SaveStateExt_rst           ( 1'b0                    ),
  .SaveStateExt_Dout          (                         ),
  .savestate_load             ( 1'b0                    ),
  .sleep_savestate            ( 1'b0                    ),
  .Savestate_CRAMAddr         ( 20'd0                   ),
  .Savestate_CRAMRWrEn        ( 1'b0                    ),
  .Savestate_CRAMWriteData    ( 8'd0                    ),
  .Savestate_CRAMReadData     (                         ),
  .rumbling                   (                         )
);

link_rom rom2
(
  .clk          ( clk_sys         ),
  .download     ( cart2_download  ),
  .ioctl_wr     ( ioctl_wr        ),
  .ioctl_addr   ( ioctl_addr      ),
  .ioctl_dout   ( ioctl_dout      ),
  .addr         ( mbc2_addr       ),
  .dout         ( rom2_do         ),
  .pending      ( rom2_pending    ),

  .cram_a       ( cram0_a         ),
  .cram_dq      ( cram0_dq        ),
  .cram_wait    ( cram0_wait      ),
  .cram_clk     ( cram0_clk       ),
  .cram_adv_n   ( cram0_adv_n     ),
  .cram_cre     ( cram0_cre       ),
  .cram_ce0_n   ( cram0_ce0_n     ),
  .cram_ce1_n   ( cram0_ce1_n     ),
  .cram_oe_n    ( cram0_oe_n      ),
  .cram_we_n    ( cram0_we_n      ),
  .cram_ub_n    ( cram0_ub_n      ),
  .cram_lb_n    ( cram0_lb_n      )
);

// second save file: bridge address 0x3xxxxxxx, fourth slot in data.json
save_handler #(
  .ADDR_MASK  ( 4'h3 ),
  .SLOT_INDEX ( 3    )
) save_handler2
(
  .clk_74a              ( clk_74a                          ),
  .clk_sys              ( clk_sys                          ),
  .reset                ( reset                            ),
  .external_reset_s     ( external_reset_s & loading_done2 ),
  .pll_core_locked      ( pll_core_locked                  ),

  .bridge_rd            ( bridge_rd                        ),
  .bridge_wr            ( bridge_wr                        ),
  .bridge_endian_little ( bridge_endian_little             ),
  .bridge_addr          ( bridge_addr                      ),
  .bridge_wr_data       ( bridge_wr_data                   ),
  .bridge_rd_data       ( save2_rd_data                    ),

  .datatable_addr       ( dt2_addr                         ),
  .datatable_wren       ( dt2_wren                         ),
  .datatable_data       ( dt2_data                         ),
  .datatable_q          ( datatable_q                      ),

  .bk_wr                ( bk2_wr                           ),
  .bk_rtc_wr            ( bk2_rtc_wr                       ),
  .bk_addr              ( bk2_addr                         ),
  .bk_data              ( bk2_data                         ),
  .bk_q                 ( bk2_q                            ),

  .cart_has_save        ( cart2_has_save                   ),
  .cart_download        ( cart2_download                   ),
  .ram_mask_file        ( ram2_mask_file                   ),
  .RTC_timestampOut     ( RTC2_timestampOut                ),
  .RTC_savedtimeOut     ( RTC2_savedtimeOut                ),
  .RTC_inuse            ( RTC2_inuse                       ),
  .raw_mode             ( 1'b0                             ),
  .RTC_valid            ( rtc_valid                        ),
  .loaded_save_size     (                                  ),
  .loading_done         ( loading_done2                    )
);
`endif

// Video
wire h_blank;
wire v_blank;
wire video_hs_gb;
wire video_vs_gb;
wire [23:0] video_rgb_gb;

reg video_de_reg;
reg video_hs_reg;
reg video_vs_reg;
reg [23:0] video_rgb_reg;

reg hs_prev;
reg [2:0] hs_delay;
reg vs_prev;
reg de_prev;

wire de = ~(h_blank || v_blank);

// Pictures the core draws itself (screen_overlay.sv): the loading screen while a physical
// cartridge is copied and its save written to the SD card, and the Fast Forward / rewind icon.
logic [2:0] ind_state;
always_ff @(posedge clk_sys)
  ind_state <= rewinding    ? 3'd4 :
               ~fast_forward ? 3'd0 :
               ff_speed_set_s == 2'd0 ? 3'd3 : ff_speed_set_s == 2'd2 ? 3'd2 : 3'd1;

wire boot_v;
synch_3 s18 (boot_fast, boot_v, clk_vid);

wire load_on_v, save_phase_v;
synch_3 s15 (cart_physical_mode & (~cart_dumped | backup_req), load_on_v, clk_vid);
synch_3 s17 (cart_physical_mode & cart_dumped & backup_req, save_phase_v, clk_vid);

wire        ovl_px, ovl_dim;
wire [23:0] ovl_rgb;
screen_overlay #(
  .TITLE_N  ( 11 ),
  .GBA      ( 0 ),
  .CRED_N   ( 25 ),
  .CREDIT   ( `isgbc ? "GBC-PLUS BY FLORIAN ALBER" : "GB-PLUS BY FLORIAN ALBER " ),
  .CRED_LEN ( `isgbc ? 25 : 24 )
) screen_overlay
(
  .clk        ( clk_vid       ),
  .ce         ( 1'b1          ),
  .de         ( video_de_reg  ),
  .vs         ( video_vs_reg  ),
  .load_on    ( load_on_v     ),
  .save_phase ( save_phase_v  ),
  .load_err   ( 2'd0          ),
  .progress   ( dump_frac     ),
  .title      ( cart_title    ),
  .state      ( ind_state     ),
  .ovl_px     ( ovl_px        ),
  .ovl_rgb    ( ovl_rgb       ),
  .ovl_dim    ( ovl_dim       )
);

always_ff @(posedge clk_vid) begin
  video_hs_reg  <= 0;
  video_de_reg  <= 0;
  video_rgb_reg <= 24'h0;

  if (de) begin
    video_de_reg  <= 1;

    video_rgb_reg <= video_rgb_gb;
  end else if (de_prev && ~de) begin
    video_rgb_reg <= 24'h0;
  end

  if (hs_delay > 0) begin
    hs_delay <= hs_delay - 3'h1;
  end

  if (hs_delay == 1) begin
    video_hs_reg <= 1;
  end

  if (~hs_prev && video_hs_gb) begin
    // HSync went high. Delay by 3 cycles to prevent overlapping with VSync
    hs_delay <= 7;
  end

  // Set VSync to be high for a single cycle on the rising edge of the VSync coming out of the core
  video_vs_reg  <= ~vs_prev && video_vs_gb;
  hs_prev       <= video_hs_gb;
  vs_prev       <= video_vs_gb;
  de_prev       <= de;
end

assign video_rgb_clock    = clk_vid;
assign video_rgb_clock_90 = clk_vid_90;
assign video_de           = video_de_reg;
assign video_hs           = video_hs_reg;
assign video_vs           = video_vs_reg;

wire [7:0] lum;
assign lum = (21 * video_rgb_reg[23:16] + 72 * video_rgb_reg[15:8] + 7 * video_rgb_reg[7:0]) / 100;

always_comb begin
  if(~video_de_reg) begin
    if(sgb_border_en & sgb_en) begin
      video_rgb[23:13] = 1;
      video_rgb[12:3]  = 0;
      video_rgb[2:0]   = 0;
    end else begin
      video_rgb[23:13] = 0;
      video_rgb[12:3]  = 0;
      video_rgb[2:0]   = 0;
    end
  end else begin
    if (load_on_v) begin
      video_rgb = ovl_px ? ovl_rgb : 24'h0;
    end else if (boot_v) begin
      video_rgb = 24'h0;                 // boot ROM: black instead of the sped-up logo
    end else begin
      video_rgb = bw_en ? {lum, lum, lum} : video_rgb_reg;
      if (ovl_dim)   // outline of the icon: 3/8 of the picture
        video_rgb = {2'b0, video_rgb[23:18], 2'b0, video_rgb[15:10], 2'b0, video_rgb[7:2]}
                  + {3'b0, video_rgb[23:19], 3'b0, video_rgb[15:11], 3'b0, video_rgb[7:3]};
      if (ovl_px)    // the icon itself
        video_rgb = ovl_rgb;
    end
  end
end

//////////////////////////////// CE ////////////////////////////////////

wire ce_cpu, ce_cpu2x;
wire cart_act     = cart_wr | cart_rd;
wire sleep_savestate;
reg paused;

always_ff @(posedge clk_sys) begin
  paused <= sleep_savestate | (bm_busy & ~dump_active);
end

speedcontrol speedcontrol
(
  .clk_sys     ( clk_sys              ),
  .pause       ( paused               ),
  .speedup     ( fast_forward | boot_fast ),
  .speedsel    ( boot_fast ? 2'b00 : ff_speed ),
  .nolimit     ( boot_fast            ),
  .cart_act    ( cart_act             ),
  .slow_act    ( cart_access          ),
`ifdef link2p
  // fast forward runs both Game Boys: it waits for the second one's ROM and stops for its HDMA too
  .hold        ( rom2_pending         ),
  .DMA_on      ( DMA_on | DMA2_on     ),
`else
  .DMA_on      ( DMA_on               ),
`endif
  .ce          ( ce_cpu               ),
  .ce_2x       ( ce_cpu2x             ),
  .refresh     ( sdram_refresh_force  ),
  .ff_on       ( ff_on                )
);

///////////////////////////// Fast Forward Mode /////////////////////////////////

// Hold: on while the button is down. Toggle: every press switches it. The same button and
// modes serve the 0.5x slow motion speed, as in GBA Plus.
wire ff_button = cont1_key_s[7]; // Y, as in GBA Plus

reg fast_forward;
reg ff_toggle_state = 0;

always_ff @(posedge clk_sys) begin : ffwd
  reg last_ffw;

  last_ffw <= ff_button;
  if (ff_button & ~last_ffw) ff_toggle_state <= ~ff_toggle_state;
  if (~ff_toggle | ioctl_download) ff_toggle_state <= 0;

  fast_forward <= ff_en & ~ioctl_download & (ff_toggle ? ff_toggle_state : ff_button);
end

assign video_unsynced = ff_on | fast_forward | rewinding; // fast forward, slow motion, rewind, boot ROM run

endmodule
