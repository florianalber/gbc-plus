// ROM of the second Game Boy of the link variant, in one PSRAM chip.
//
// The download writes 16 bit words (like the SDRAM of the first Game Boy). After that the
// module follows the mapper address: each time the word address changes it reads that word,
// so the byte is there a few clocks later and stays until the address moves on.
// The CPU latches bus data three T states after it puts out the address (GBse.vhd, T3), which
// is 12 clk_sys in double speed mode; a read takes 5 (see tests/link).
module link_rom (
  input  wire        clk,          // clk_sys

  input  wire        download,     // the ROM file is coming in
  input  wire        ioctl_wr,
  input  wire [24:0] ioctl_addr,   // byte address
  input  wire [15:0] ioctl_dout,

  input  wire [22:0] addr,         // byte address from the mapper
  output wire [7:0]  dout,
  output wire        pending,      // the byte at addr is not there yet (fast forward waits for it)

  output wire [21:16] cram_a,
  inout  wire [15:0]  cram_dq,
  input  wire         cram_wait,
  output wire         cram_clk,
  output wire         cram_adv_n,
  output wire         cram_cre,
  output wire         cram_ce0_n,
  output wire         cram_ce1_n,
  output wire         cram_oe_n,
  output wire         cram_we_n,
  output wire         cram_ub_n,
  output wire         cram_lb_n
);

  reg         wr_pend = 0;
  reg  [21:0] wr_addr;
  reg  [15:0] wr_data;
  reg  [21:0] rd_addr;
  reg         rd_valid = 0;
  wire        busy;
  wire [15:0] q;

  wire [21:0] want  = addr[22:1];
  wire        write = wr_pend & ~busy;
  wire        read  = ~download & ~wr_pend & ~busy & (~rd_valid | (want != rd_addr));

  always @(posedge clk) begin
    if (ioctl_wr & download) begin
      wr_pend <= 1;
      wr_addr <= ioctl_addr[22:1];
      wr_data <= ioctl_dout;
    end else if (write) begin
      wr_pend <= 0;
    end

    if (download) begin
      rd_valid <= 0;
    end else if (read) begin
      rd_valid <= 1;
      rd_addr  <= want;
    end
  end

  assign dout    = addr[0] ? q[15:8] : q[7:0];
  assign pending = ~download & (busy | ~rd_valid | (want != rd_addr));

  psram #(
    .CLOCK_SPEED ( 33.55443 )
  ) ram (
    .clk             ( clk                      ),
    .bank_sel        ( 1'b0                     ),
    .addr            ( write ? wr_addr : want   ),
    .write_en        ( write                    ),
    .data_in         ( wr_data                  ),
    .write_high_byte ( 1'b1                     ),
    .write_low_byte  ( 1'b1                     ),
    .read_en         ( read                     ),
    .read_avail      (                          ),
    .data_out        ( q                        ),
    .busy            ( busy                     ),

    .cram_a          ( cram_a                   ),
    .cram_dq         ( cram_dq                  ),
    .cram_wait       ( cram_wait                ),
    .cram_clk        ( cram_clk                 ),
    .cram_adv_n      ( cram_adv_n               ),
    .cram_cre        ( cram_cre                 ),
    .cram_ce0_n      ( cram_ce0_n               ),
    .cram_ce1_n      ( cram_ce1_n               ),
    .cram_oe_n       ( cram_oe_n                ),
    .cram_we_n       ( cram_we_n                ),
    .cram_ub_n       ( cram_ub_n                ),
    .cram_lb_n       ( cram_lb_n                )
  );

endmodule
