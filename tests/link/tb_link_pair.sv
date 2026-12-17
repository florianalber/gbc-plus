// Two serial ports (link.v) wired to each other the way core_top does it in the link variant:
// clock and data of each side go to the other. One side starts with the internal clock
// (master), the other waits with the external clock (slave). Both bytes have to swap and both
// sides have to raise the serial interrupt, in both directions.
`timescale 1ns/1ps

// stand-in for the savestate register (VHDL in the core): just the reset value
module eReg_SavestateV #(parameter index = 0, Adr = 0, upper = 0, lower = 0, parameter [63:0] def = 0) (
  input clk, input [63:0] BUS_Din, input [9:0] BUS_Adr, input BUS_wren, input BUS_rst,
  output [63:0] BUS_Dout, input [upper:lower] Din, output [upper:lower] Dout);
  assign BUS_Dout = 0;
  assign Dout = def[upper:lower];
endmodule

module tb;
  reg clk = 0, ce = 0, rst = 1;
  always #14.9 clk = ~clk;
  reg [2:0] div = 0;
  always @(negedge clk) begin div <= div + 1'd1; ce <= (div == 0); end   // 4 MHz enable

  reg        sel_sc [0:1], sel_sb [0:1], wr_n [0:1];
  reg  [7:0] din [0:1];
  wire [7:0] sb [0:1];
  wire       clk_out [0:1], data_out [0:1], irq [0:1], start [0:1];
  reg        irq_seen [0:1];

  genvar g;
  generate for (g = 0; g < 2; g = g + 1) begin : gb
    link port (
      .clk_sys(clk), .ce(ce), .rst(rst),
      .sel_sc(sel_sc[g]), .sel_sb(sel_sb[g]), .cpu_wr_n(wr_n[g]),
      .sc_start_in(din[g][7]), .sc_int_clock_in(din[g][0]), .sb_in(din[g]),
      .serial_clk_in(clk_out[1-g]), .serial_data_in(data_out[1-g]),
      .serial_clk_out(clk_out[g]), .serial_data_out(data_out[g]),
      .sb(sb[g]), .serial_irq(irq[g]), .sc_start(start[g]), .sc_int_clock(),
      .SaveStateBus_Din(64'd0), .SaveStateBus_Adr(10'd0), .SaveStateBus_wren(1'b0),
      .SaveStateBus_rst(1'b0), .SaveStateBus_Dout());
    always @(posedge clk) if (irq[g]) irq_seen[g] <= 1;
  end endgenerate

  // one CPU write to SB (reg = 0) or SC (reg = 1) of a Game Boy
  task cpu_write(input integer who, input integer r, input [7:0] v);
    begin
      @(posedge ce); @(posedge clk); #1;
      din[who] = v; sel_sb[who] = (r == 0); sel_sc[who] = (r == 1); wr_n[who] = 0;
      @(posedge ce); @(posedge clk); #1;
      wr_n[who] = 1; sel_sb[who] = 0; sel_sc[who] = 0;
    end
  endtask

  integer fails = 0, t;
  task exchange(input integer master, input [7:0] mb, input [7:0] sbyte);
    integer slave;
    begin
      slave = 1 - master;
      irq_seen[0] = 0; irq_seen[1] = 0;
      cpu_write(master, 0, mb);
      cpu_write(slave,  0, sbyte);
      cpu_write(slave,  1, 8'h80);   // slave: start, external clock
      cpu_write(master, 1, 8'h81);   // master: start, internal clock
      t = 0;
      while (!(irq_seen[0] && irq_seen[1]) && t < 400000) begin @(posedge clk); t = t + 1; end
      if (sb[master] === sbyte && sb[slave] === mb && irq_seen[0] && irq_seen[1] && !start[0] && !start[1])
        $display("ok    master %0d sent %h, got %h", master, mb, sbyte);
      else begin
        fails = fails + 1;
        $display("bad   master %0d: sb %h/%h (want %h/%h), irq %b%b, start %b%b", master, sb[master], sb[slave], sbyte, mb,
                 irq_seen[0], irq_seen[1], start[0], start[1]);
      end
    end
  endtask

  integer i;
  initial begin
    for (i = 0; i < 2; i = i + 1) begin sel_sc[i] = 0; sel_sb[i] = 0; wr_n[i] = 1; din[i] = 0; irq_seen[i] = 0; end
    repeat (20) @(posedge clk); rst = 0;
    exchange(0, 8'hA5, 8'h3C);
    exchange(1, 8'h01, 8'hFE);
    exchange(0, 8'h00, 8'hFF);
    exchange(1, 8'h60, 8'h61);
    exchange(0, 8'hD2, 8'h02);
    if (fails == 0) $display("PASS  link pair"); else $display("FAIL  link pair, %0d errors", fails);
    $finish;
  end
endmodule
