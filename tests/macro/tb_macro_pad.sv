// The macro player as core_top.sv wires it: macro_player (bridge window 0x9xxxxxxx),
// macro_pad and game_frame. buttons.txt presses every button once.
`timescale 1ns/1ps
module tb;
  reg clk_74a = 0, clk_sys = 0;
  always #6.7 clk_74a = ~clk_74a;
  always #5   clk_sys = ~clk_sys;

  // clock enable: one clock in eight, stopped while "stop" is high (a savestate)
  reg [2:0] div = 0; reg ce = 0, stop = 0;
  always @(posedge clk_sys) begin div <= div + 1'd1; ce <= (div == 0) && !stop; end

  reg bridge_wr = 0; reg [31:0] bridge_addr = 0, bridge_wr_data = 0;
  reg trigger = 0, abort = 0, reset = 0;
  reg [7:0] pad = 0;
  wire frame, active; wire [9:0] keys; wire [7:0] joystick;

  // a short frame for the macro, the real one beside it
  game_frame #(.PERIOD(32)) short_frame (.clk(clk_sys), .ce(ce), .frame(frame));
  wire real_frame;
  game_frame real_one (.clk(clk_sys), .ce(ce), .frame(real_frame));

  macro_player #(.REGION(4'h9)) player (
    .clk_74a(clk_74a), .bridge_wr(bridge_wr), .bridge_endian_little(1'b0),
    .bridge_addr(bridge_addr), .bridge_wr_data(bridge_wr_data),
    .clk_sys(clk_sys), .reset(reset), .frame(frame), .trigger(trigger),
    .abort(abort), .active(active), .keys(keys));
  macro_pad macro_pad (.pad(pad), .active(active), .keys(keys), .joystick(joystick));

  integer errors = 0;
  task check(input cond, input [8*70-1:0] name);
    if (cond === 1'b1) $display("ok   %0s", name);
    else begin $display("FAIL %0s", name); errors = errors + 1; end
  endtask

  task load(input [31:0] base);
    integer i, n;
    reg [31:0] words [0:255];
    begin
      for (i = 0; i < 256; i = i + 1) words[i] = 32'hxxxxxxxx;
      $readmemh("buttons.hex", words);
      n = 0; while (n < 256 && words[n] !== 32'hxxxxxxxx) n = n + 1;
      for (i = 0; i < n; i = i + 1) begin
        @(posedge clk_74a); bridge_wr <= 1; bridge_addr <= base + 4*i;
        bridge_wr_data <= {words[i][7:0], words[i][15:8], words[i][23:16], words[i][31:24]};
        @(posedge clk_74a); bridge_wr <= 0;
      end
      repeat (20) @(posedge clk_sys);
    end
  endtask

  task press;   // Select + X
    begin trigger <= 1; repeat (40) @(posedge clk_sys); trigger <= 0; end
  endtask

  // the next press of the macro: which buttons the game gets, up to their release
  task next(output [7:0] seen);
    begin
      while (joystick === 8'd0 && active) begin @(posedge clk_sys); #1; end
      seen = joystick;
      while (joystick !== 8'd0) begin @(posedge clk_sys); #1; end
    end
  endtask

  //                         start   select  B       A       up      down    left    right
  localparam [7:0] START = 8'h80, SELECT = 8'h40, B = 8'h20, A = 8'h10, UP = 8'h08, DOWN = 8'h04,
                   LEFT = 8'h02, RIGHT = 8'h01;
  reg [7:0] seen;
  integer ces, n;
  time t0, t1;

  initial begin
    repeat (20) @(posedge clk_sys);
    pad = A | LEFT;
    @(posedge clk_sys); #1;
    check(joystick === (A | LEFT), "without a macro the game gets the pad");

    press;
    repeat (200) @(posedge clk_sys);
    check(!active, "without a file Select + X starts nothing");

    load(32'h5000_0000);
    press;
    repeat (200) @(posedge clk_sys);
    check(!active, "a file for another bridge window is not the macro");

    load(32'h9000_0000);
    press;
    @(posedge clk_sys); #1;
    wait (active);
    @(posedge clk_sys); #1;
    check(joystick === 8'd0 || joystick === A, "while the macro plays the pad is ignored");
    next(seen); check(seen === A,      "A");
    next(seen); check(seen === B,      "B");
    next(seen); check(seen === SELECT, "E is Select");
    next(seen); check(seen === START,  "S is Start");
    next(seen); check(seen === RIGHT,  "> is right");
    next(seen); check(seen === LEFT,   "< is left");
    next(seen); check(seen === UP,     "^ is up");
    next(seen); check(seen === DOWN,   "V is down");
    next(seen); check(seen === (A | B | SELECT | START), "A + B + Start + Select, the soft reset");

    // the held A: 20 frames of game time, which stand still with the core
    while (joystick === 8'd0 && active) begin @(posedge clk_sys); #1; end
    t0 = $time;
    stop = 1; repeat (4000) @(posedge clk_sys);
    check(joystick === A && active, "a stopped core stops the macro's time");
    stop = 0;
    while (joystick === A) begin @(posedge clk_sys); #1; end
    t1 = $time - t0 - 40000;
    // 20 frames of 32 clock enables of 8 clocks of 10 ns; the first frame is a part of one
    check(t1 > 19 * 2560 && t1 <= 20 * 2560, "a held button stays down for its frames");
    wait (!active);
    @(posedge clk_sys); #1;
    check(joystick === (A | LEFT), "after the macro the game gets the pad again");

    // Select + X again and rewind stop it
    press; wait (active); repeat (100) @(posedge clk_sys);
    press; repeat (4) @(posedge clk_sys);
    check(!active && joystick === (A | LEFT), "Select + X again stops the macro");
    press; wait (active); repeat (100) @(posedge clk_sys);
    abort <= 1; @(posedge clk_sys); abort <= 0; repeat (2) @(posedge clk_sys);
    check(!active, "rewind stops the macro");
    press; wait (active); repeat (100) @(posedge clk_sys);
    reset <= 1; @(posedge clk_sys); reset <= 0; repeat (2) @(posedge clk_sys);
    check(!active, "a reset of the core stops the macro");

    // a frame of game time
    @(negedge real_frame);
    ces = 0;
    while (!real_frame) begin @(posedge clk_sys); #1; if (ce) ces = ces + 1; end
    check(ces == 70224, "a frame of game time is 70224 clock enables");

    if (errors == 0) $display("PASS"); else $display("FAIL %0d errors", errors);
    $finish;
  end
endmodule
