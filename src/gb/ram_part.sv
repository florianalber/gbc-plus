// A dual port RAM with 2**AW addresses of which only the first 2**HAVE words are built.
//
// The Game Boy core comes from the Game Boy Color's source. It cannot reach the color model's
// larger work RAM, but a savestate has room for all of it, and that room stays so that Memories
// keep their format. Port B, the port of savestates and cheats, therefore takes every address:
// a word that is not built reads as 0, which is what it always held when it was built, and a
// write to it is dropped instead of landing on a word that exists.
// Port A, the Game Boy's side, must stay below 2**HAVE.
//
// The data of port B follows its address by one clock, as in dpram. With HAVE = AW this is dpram.
module ram_part #(
  parameter AW   = 15,
  parameter HAVE = 13
) (
  input           clock_a,
  input  [AW-1:0] address_a,
  input     [7:0] data_a,
  input           wren_a,
  output    [7:0] q_a,

  input           clock_b,
  input  [AW-1:0] address_b,
  input     [7:0] data_b,
  input           wren_b,
  output    [7:0] q_b
);

generate
  if (HAVE >= AW) begin : g_all
    dpram #(AW) ram (
      .clock_a   (clock_a),
      .address_a (address_a),
      .wren_a    (wren_a),
      .data_a    (data_a),
      .q_a       (q_a),

      .clock_b   (clock_b),
      .address_b (address_b),
      .wren_b    (wren_b),
      .data_b    (data_b),
      .q_b       (q_b)
    );
  end else begin : g_part
    wire       absent_b = |address_b[AW-1:HAVE];
    reg        absent_q = 1'b0;
    wire [7:0] ram_q_b;
    always @(posedge clock_b) absent_q <= absent_b;

    dpram #(HAVE) ram (
      .clock_a   (clock_a),
      .address_a (address_a[HAVE-1:0]),
      .wren_a    (wren_a),
      .data_a    (data_a),
      .q_a       (q_a),

      .clock_b   (clock_b),
      .address_b (address_b[HAVE-1:0]),
      .wren_b    (wren_b & ~absent_b),
      .data_b    (data_b),
      .q_b       (ram_q_b)
    );
    assign q_b = absent_q ? 8'd0 : ram_q_b;
  end
endgenerate

endmodule
