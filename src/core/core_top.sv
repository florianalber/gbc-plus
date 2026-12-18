`default_nettype none

`define isgbc 1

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

wire            savestate_supported   = 1;
wire    [31:0]  savestate_addr        = 32'h40000000;
wire    [31:0]  savestate_size        = 49968 + cart_ram_size_bytes; // 32768 + 16384 + 160 + 128 + 528 + cart_ram_size_bytes
wire    [31:0]  savestate_maxloadsize = savestate_size;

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

// driven by cart_backup (SD backup of a physical cartridge's save)
wire            target_dataslot_read = 1'b0;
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

wire    [31:0]  target_buffer_param_struct = 32'h30000000; // cart_backup's "open file" struct
wire    [31:0]  target_buffer_resp_struct  = 32'h30000000; // unused
wire    [31:0]  backup_rd_data;
    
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
    32'h3xxxxxxx: begin bridge_rd_data = backup_rd_data;              end
    32'h4xxxxxxx: begin bridge_rd_data = save_state_bridge_read_data; end
    32'hF8xxxxxx: begin bridge_rd_data = cmd_bridge_rd_data;          end
    32'hF1000000: begin bridge_rd_data = int_bridge_read_data;        end
    32'hF2000000: begin bridge_rd_data = int_bridge_read_data;        end
    default:      begin bridge_rd_data = 0;                           end
  endcase
end

reg [31:0] boot_settings = 32'h0;
reg [31:0] run_settings  = 32'h0;
logic [31:0] int_bridge_read_data;

always_ff @(posedge clk_74a) begin
  reset_timer <= 0; //! Always default this to zero

  if(bridge_wr) begin
    case (bridge_addr)
      32'hF0000000: begin /*         RESET ONLY          */ reset_timer <= 1; end //! Reset Core Command
      32'hF1000000: begin boot_settings  <= bridge_wr_data; reset_timer <= 1; end //! System Settings
      32'hF2000000: begin run_settings   <= bridge_wr_data;                   end //! Runtime settings
    endcase
  end

  if(bridge_rd) begin
    case (bridge_addr)
      32'hF1000000: begin int_bridge_read_data  <= boot_settings;  end //! System Settings
      32'hF2000000: begin int_bridge_read_data  <= run_settings;   end //! Runtime settings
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
synch_3               s10 (osnotify_adapter_play, cart_physical_mode, clk_sys);
logic inmenu_s;
synch_3               s11 (osnotify_inmenu,       inmenu_s,           clk_sys);
logic ioctl_download_s;

// physical cartridge, see the section further down
logic        dump_start, dump_active, dump_done;
logic        cart_dumped = 0, cart_dump_seen = 0;
logic        dump_wr, bm_busy, bm_rd_n, bm_wr_n, bm_dout_en, replay_start;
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
logic ff_latch_en, cart_protect, rewind_en, cart_backup_en, cart_direct_en;
logic cart_direct = 0;   // this Play Cartridge session runs on the live bus, latched at its start
// "Play Cartridge" with a file probe.gbc on the SD card (data slot 7): that program runs instead
// of the cartridge's game and looks at the cartridge through FF7F; its save RAM is written to
// the slot "Probe Result" (id 21) when the core is quit.
logic cart_probe = 0, probe_seen = 0, probe_dl_s, cart_probe_74;
synch_3 s16 (ioctl_download & osnotify_adapter_play & (dataslot_requestwrite_id == 16'd7), probe_dl_s, clk_sys);
synch_3 s17 (cart_probe, cart_probe_74, clk_74a);
logic [1:0] tint;

always_comb begin
  // These settings trigger a reset
  sgb_en         = boot_settings_s[0];
  gba_en         = boot_settings_s[1];

  // These settings don't
  rumble_en      = run_settings_s[0];
  originalcolors = run_settings_s[1];
  ff_snd_en      = run_settings_s[2];
  ff_en          = run_settings_s[3];
  sgb_border_en  = run_settings_s[4];
  tint           = run_settings_s[6:5];
  audio_no_pops  = run_settings_s[7];
  ff_speed       = run_settings_s[9:8]; // 0 = 2x, 1 = 3x, 2/3 = unpaced
  ff_latch_en    = run_settings_s[10];  // a short tap keeps fast forward on
  cart_direct_en = run_settings_s[14];  // physical cartridge: live bus, no ROM copy
  rewind_en      = run_settings_s[12];  // rewind on the left trigger
  cart_backup_en = run_settings_s[13];  // physical cartridge: copy its save to the SD card at start
  cart_protect   = run_settings_s[11];  // physical cartridge: no writes to its save RAM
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

save_handler #(.PROBE_INDEX(`isgbc ? 5 : 0)) save_handler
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

  .datatable_addr       ( datatable_addr                  ),
  .datatable_wren       ( datatable_wren                  ),
  .datatable_data       ( datatable_data                  ),
  .datatable_q          ( datatable_q                     ),

  .bk_wr                ( bk_wr                           ),
  .bk_rtc_wr            ( bk_rtc_wr                       ),
  .bk_addr              ( bk_addr                         ),
  .bk_data              ( bk_data                         ),
  .bk_q                 ( bk_q                            ),

  .cart_has_save        ( cart_has_save & (~cart_physical_mode | cart_probe) ), // the cartridge keeps its own save
  .raw_mode             ( cart_physical_mode & ~cart_probe ),
  .probe_result         ( cart_probe_74                   ),
  .load_block           ( dataslot_requestwrite_id == 16'd21 ),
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

  logic apf_ss_save, apf_ss_load, apf_ss_req, apf_ss_ack, apf_ss_busy, apf_ss_active;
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
    .active                       ( apf_ss_active               )
  );

  ///////////////////////////// Rewind /////////////////////////////////
  // Snapshots of the savestate stream go to the two PSRAM chips, see rewind_ctrl.sv.

  wire rewind_button = cont1_key_s[8]; // left trigger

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
logic cart_oe_backend, cart_phi, cart_speed_prev;
logic [7:0] cart_do_backend;
logic [5:0] cart_phi_counter;

always_comb begin
  cart_download       = 0;
  sgb_border_download = 0;
  palette_download    = 0;
  cgb_boot_download   = 0;
  dmg_boot_download   = 0;
  sgb_boot_download   = 0;

  if(ioctl_download) begin
    case (dataslot_requestwrite_id)
      1: begin cart_download        = 1'b1; end
      7: begin cart_download        = osnotify_adapter_play; end // the probe, only for "Play Cartridge"
      2: begin sgb_border_download  = 1'b1; end
      3: begin palette_download     = 1'b1; end
      4: begin cgb_boot_download    = 1'b1; end
      5: begin dmg_boot_download    = 1'b1; end
      6: begin sgb_boot_download    = 1'b1; end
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
//
// Probe (diagnostics, tests/probe): a test program started from a ROM file writes Ax to FF7F
// and from then on has the cartridge in the slot on its bus exactly like "Direct". With Bx the
// pins stay driven but every access goes to the program's own (emulated) cartridge again, where
// it keeps its results in the save RAM; any other value lets go of the pins. The low four bits
// choose the timing on the pins (cart_tv), so one run can compare them on a real cartridge:
//   bit 0  /WR falls one clock late, address, data and /CS are held two clocks after it
//   bit 1  A0-A7 follow the CPU all the time (else only during an access)
//   bit 2  /RD is low between accesses, as on a Game Boy (else high)
//   bit 3  /CS follows the address all the time (else only during an access)
// "Play Cartridge" uses the timing of cart_tv_play.
localparam [3:0] cart_tv_play = 4'b0000;   // the original core's timing
wire [7:0] probe_ctl, probe_opt, probe_phi;
wire       bus_sync;
// PHI. The original core lets it run free: one period per machine cycle, but with no fixed
// place in the cycle, and every pause of the CPU moves it. FF7D bit 7 (cart_phi_lock) ties it
// to the CPU instead: it falls bits 4:0 clocks after T2 begins and stays low for half a cycle.
// Measured on a reproduction cartridge (tests/probe, sweep of the phase): its RAM and its
// registers work with PHI falling 18 to 6 (around the end of the cycle) clocks after T2 begins,
// in double speed 10 to 2, and fail in between. "Play Cartridge" uses the middle of that.
localparam       cart_phi_lock_play  = 1'b1;
wire       [4:0] cart_phi_phase_play = speed ? 5'd14 : 5'd28;
// FF7E bit 0 (cart_regpins): every cartridge pin comes straight from a flip-flop, one clock later
// than otherwise. Without it /WR, /RD, /CS, the address and the data enable are outputs of logic
// whose inputs change together, so they can carry pulses of a nanosecond or so.
localparam cart_regpins_play = 1'b0;
wire       cart_phys    = cart_physical_mode & ~cart_probe; // a game runs from the cartridge
wire       probe_bus    = ~cart_phys & (probe_ctl[7:5] == 3'b101);
wire       probe_on     = probe_bus & ~probe_ctl[4];
wire [3:0] cart_tv      = probe_bus ? probe_ctl[3:0] : cart_tv_play;
wire       cart_regpins = probe_bus ? probe_opt[0]   : cart_regpins_play;
wire       cart_phi_lock  = probe_bus ? probe_phi[7]   : cart_phi_lock_play;
wire [4:0] cart_phi_phase = probe_bus ? probe_phi[4:0] : cart_phi_phase_play;
logic [5:0] phi_pos = 0;
wire  [5:0] phi_per = speed ? 6'd16 : 6'd32;
wire  [5:0] phi_ph  = speed ? {2'b00, cart_phi_phase[3:0]} : {1'b0, cart_phi_phase};
wire  [6:0] phi_rel = (phi_pos >= phi_ph) ? {1'b0, phi_pos} - phi_ph : {1'b0, phi_pos} + phi_per - phi_ph;
always_ff @(posedge clk_sys) begin
  if (bus_sync)                         phi_pos <= 6'd1;
  else if (phi_pos >= phi_per - 6'd1)   phi_pos <= 6'd0;
  else                                  phi_pos <= phi_pos + 6'd1;
end
wire cart_phi_locked = (phi_rel >= {1'b0, phi_per[5:1]});   // low for the first half from the phase on
wire cart_phi_pin    = cart_phi_lock ? cart_phi_locked : cart_phi;
wire       cart_bus_on  = cart_phys | probe_bus;           // the core drives the cartridge pins
wire       cart_dir_bus = cart_direct | probe_on;          // every access goes to the cartridge
wire backend_cart_rd = ~cart_dir_bus & cart_rd;
wire backend_cart_wr = ~cart_dir_bus & cart_wr;
wire cart_is_cram    = ~nCS & ~cart_addr[14];           // A000-BFFF
wire cart_is_reg_wr  = cart_wr & ~cart_a15;             // write to 0000-7FFF
wire cart_live_sel   = cart_dir_bus ? (cart_rd | cart_wr)
                     : cart_phys & ((cart_rd & cart_is_cram) | (cart_wr & (cart_is_cram | cart_is_reg_wr)));
wire cart_cram_live  = cart_rd & (cart_dir_bus | (cart_phys & cart_is_cram));
// "Protect Cartridge Save": a write to the cartridge's RAM area (A000-BFFF) never reaches the
// cartridge. Mapper registers (0000-7FFF) stay writable, the game could not bank switch otherwise.
wire cart_wr_blocked = cart_protect & cart_wr & ~nCS & ~cart_addr[14];
wire cart_access = cart_bus_on & cart_live_sel & ~(cart_wr_blocked & ~probe_on) & ~bm_busy;
wire cart_read_access = cart_access & ~cart_wr;
wire cart_write_access = cart_access & cart_wr;

// Timing of the game's own writes on the cartridge pins. The core's write strobe (cart_wr) starts
// and ends on the same clock edges as its address and data. A cartridge needs more: flash memory
// (reproduction cartridges) takes the address on the falling edge of /WR and the data on the
// rising edge. So
//  - the address pins follow the CPU all the time, not only during an access,
//  - /WR falls one clock after the strobe begins and rises with its end,
//  - address, data and /CS stay on the pins for two more clocks (cart_hold).
// The CPU leaves at least one T state (4 clocks in double speed mode) before the next access.
logic        cart_wr_seen = 0;
logic [1:0]  cart_hold_cnt2 = 0;
logic [15:0] cart_hold_a;
logic [7:0]  cart_hold_d;
logic        cart_hold_cs;
always_ff @(posedge clk_sys) begin
  cart_wr_seen <= cart_write_access;
  if (cart_write_access) begin
    cart_hold_cnt2 <= 2'd2;
    cart_hold_a    <= {cart_a15, cart_addr[14:0]};
    cart_hold_d    <= cart_di;
    cart_hold_cs   <= nCS;
  end else if (cart_hold_cnt2 != 0) begin
    cart_hold_cnt2 <= cart_hold_cnt2 - 1'd1;
  end
end
wire cart_wr_pulse = cart_write_access & (cart_wr_seen | ~cart_tv[0]);
wire cart_hold     = cart_bus_on & cart_tv[0] & ~cart_access & ~bm_busy & (cart_hold_cnt2 != 0);
wire [5:0] cart_phi_period_m1 = speed ? 6'd15 : 6'd31;
wire [5:0] cart_phi_high_m1 = speed ? 6'd11 : 6'd23;
wire cart_phi_fall = cart_bus_on && (cart_phi_counter == cart_phi_high_m1);
wire cart_phi_rise = cart_bus_on && (cart_phi_counter == cart_phi_period_m1);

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
assign cart_do = cart_cram_live ? cart_tran_bank1 : cart_do_backend;
assign cart_oe = cart_cram_live ? 1'b1            : cart_dir_bus ? 1'b0 : cart_oe_backend;

wire cart_data_drive = bm_busy ? bm_dout_en : (cart_write_access | cart_hold);
wire [7:0] cart_pin_d = bm_busy ? bm_dout : cart_hold ? cart_hold_d : cart_di;
wire [15:0] cart_pin_a = bm_busy   ? bm_a
                       : cart_hold ? cart_hold_a : {cart_a15, cart_addr[14:0]};
// {PHI, /WR, /RD, /CS}
wire [3:0] cart_pin_c = bm_busy ? {cart_phi, bm_wr_n, bm_rd_n, bm_cs_n}
                      : {cart_phi_pin,
                         cart_access ? ~cart_wr_pulse : cart_hold ? 1'b1 : rumble_cart_wr,
                         cart_access ? cart_wr : cart_hold ? 1'b1 : ~cart_tv[2],
                         cart_access ? nCS : cart_hold ? cart_hold_cs : cart_tv[3] ? nCS : 1'b1};

logic        cart_reg_on = 0, cart_reg_dd = 0;
logic [15:0] cart_reg_a;
logic [7:0]  cart_reg_d;
logic [3:0]  cart_reg_c = 4'b1111;
always_ff @(posedge clk_sys) begin
  cart_reg_on <= cart_bus_on & cart_regpins;
  cart_reg_dd <= cart_data_drive;
  cart_reg_a  <= cart_pin_a;
  cart_reg_d  <= cart_pin_d;
  cart_reg_c  <= cart_pin_c;
end
wire cart_reg = cart_reg_on & cart_bus_on & cart_regpins;

assign cart_tran_bank3     = cart_reg ? cart_reg_a[7:0]
                           : (bm_busy | cart_hold | (cart_bus_on & (cart_tv[1] | cart_access))) ? cart_pin_a[7:0]
                           : {6'hzz, rumble_cart_rumble, 1'bz};
assign cart_tran_bank3_dir = 1'b1;

assign cart_tran_bank2     = !cart_bus_on ? 8'hzz : cart_reg ? cart_reg_a[15:8] : cart_pin_a[15:8];
assign cart_tran_bank2_dir = cart_bus_on;

wire cart_dd               = cart_reg ? cart_reg_dd : cart_data_drive;
assign cart_tran_bank1     = !cart_dd ? 8'hzz : cart_reg ? cart_reg_d : cart_pin_d;
assign cart_tran_bank1_dir = cart_dd;

assign cart_tran_bank0     = !cart_bus_on ? {1'bz, rumble_cart_wr, 2'hz}
                           : cart_reg     ? cart_reg_c : cart_pin_c;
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
  .bridge_rd_data ( backup_rd_data             ),

  .cmd_open       ( target_dataslot_openfile   ),
  .cmd_write      ( target_dataslot_write      ),
  .cmd_done       ( target_dataslot_done       ),
  .cmd_err        ( target_dataslot_err        ),
  .cmd_id         ( target_dataslot_id         ),
  .cmd_bridgeaddr ( target_dataslot_bridgeaddr ),
  .cmd_length     ( target_dataslot_length     )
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
    cart_probe     <= 0;
    probe_seen     <= 0;
    backup_req     <= 0;
  end else if (!cart_dump_seen) begin
    if (pll_core_locked_s && reset_n_s && !ioctl_download_s) begin
      cart_dump_seen <= 1;
      cart_direct    <= cart_direct_en & ~probe_seen;
      cart_probe     <= probe_seen;
      cart_dumped    <= cart_direct_en | probe_seen;   // nothing to copy
      dump_start     <= ~(cart_direct_en | probe_seen);
    end
    if (probe_dl_s) probe_seen <= 1;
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

  if (cart_physical_mode && cart_dumped && !cart_direct && !cart_probe && ((reset_1 && !reset) || load_1)) replay_start <= 1;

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

cart_top cart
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

always_ff @(posedge clk_sys) begin
  if (reset || !cart_bus_on) begin
    cart_phi_counter <= 6'd0;
    cart_speed_prev  <= speed;
    cart_phi         <= 1'b1;
  end else begin
    cart_speed_prev <= speed;
    if (speed != cart_speed_prev) begin
      cart_phi_counter <= 6'd0;
      cart_phi         <= 1'b1;
    end else if (cart_phi_rise) begin
      cart_phi_counter <= 6'd0;
      cart_phi         <= 1'b1;
    end else begin
      cart_phi_counter <= cart_phi_counter + 6'd1;
      if (cart_phi_fall) begin
        cart_phi <= 1'b0;
      end
    end
  end
end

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

wire reset = (~reset_n_s | (external_reset_s & loading_done) | cart_download | boot_download | (cart_physical_mode & (~cart_dumped | backup_req)));
wire speed;

wire [15:0] GB_AUDIO_L;
wire [15:0] GB_AUDIO_R;

wire sc_int_clock_out, ser_clk_out, ser_clk_in;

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
  .joy_din                ( joy_do_sgb              ),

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
  .probe_ctl              ( probe_ctl               ),
  .probe_opt              ( probe_opt               ),
  .probe_phi              ( probe_phi               ),
  .bus_sync               ( bus_sync                ),

  .boot_gba_en            ( gba_en                  ),
  .fast_boot_en           ( 0                       ),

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
  .serial_data_in         ( port_tran_si            ),
  .serial_clk_out         ( ser_clk_out             ),
  .serial_data_out        ( port_tran_so            ),
  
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

assign audio_l = (fast_forward && ~ff_snd_en) ? 16'd0 : GB_AUDIO_L;
assign audio_r = (fast_forward && ~ff_snd_en) ? 16'd0 : GB_AUDIO_R;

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

lcd lcd
(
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

  .lcd_on             ( lcd_on                        ),
  .lcd_clkena         ( lcd_clkena                    ),
  .lcd_data           ( lcd_data                      ),
  .lcd_data_gb        ( lcd_data_gb                   ),
  .lcd_mode           ( lcd_mode                      ),
  .lcd_vsync          ( lcd_vsync                     ),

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

// physical cartridge: black picture with a progress bar until the game starts
wire load_on_v, load_bar_px;
synch_3 s15 (cart_physical_mode & (~cart_dumped | backup_req), load_on_v, clk_vid);

load_bar load_bar
(
  .clk  ( clk_vid       ),
  .de   ( video_de_reg  ),
  .vs   ( video_vs_reg  ),
  .frac ( dump_frac     ),
  .bar  ( load_bar_px   )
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
      video_rgb = load_bar_px ? 24'hFFFFFF : 24'h0;
    end else if (bw_en) begin
      video_rgb = {lum, lum, lum};
    end else begin
      video_rgb = video_rgb_reg;
    end
  end
end

//////////////////////////////// CE ////////////////////////////////////

wire ce_cpu, ce_cpu2x;
wire cart_act     = cart_wr | cart_rd;
wire fastforward  = ff_en && cont1_key_s[9] && !ioctl_download;
wire ff_on;
wire sleep_savestate;
reg paused;

always_ff @(posedge clk_sys) begin
  paused <= sleep_savestate | (bm_busy & ~dump_active);
end

speedcontrol speedcontrol
(
  .clk_sys     ( clk_sys              ),
  .pause       ( paused               ),
  .speedup     ( fast_forward         ),
  .speedsel    ( ff_speed             ),
  .cart_act    ( cart_act             ),
  .slow_act    ( cart_access          ),
  .DMA_on      ( DMA_on               ),
  .ce          ( ce_cpu               ),
  .ce_2x       ( ce_cpu2x             ),
  .refresh     ( sdram_refresh_force  ),
  .ff_on       ( ff_on                )
);

///////////////////////////// Fast Forward Latch /////////////////////////////////

reg fast_forward;
reg ff_latch;

always_ff @(posedge clk_sys) begin : ffwd
  reg last_ffw;
  reg ff_was_held;
  longint ff_count;

  last_ffw <= fastforward;

  if (fastforward)
    ff_count <= ff_count + 1;

  if (~last_ffw & fastforward) begin
    ff_latch <= 0;
    ff_count <= 0;
  end

  if ((last_ffw & ~fastforward)) begin // 32mhz clock, 0.2 seconds
    ff_was_held <= 0;

    if (ff_latch_en && ff_count < 4800000 && ~ff_was_held) begin
      ff_was_held <= 1;
      ff_latch    <= 1;
    end
  end

  if (~ff_latch_en) ff_latch <= 0;

  fast_forward <= (fastforward | ff_latch);
end

endmodule
