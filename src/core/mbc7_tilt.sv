//
// mbc7_tilt.sv — Yoshi-style tilt samples to MBC7 accelerometer readings
//
// The EverDrive GBA PRO reports tilt like the Yoshi cartridge, about 228
// counts per g, but reads 3C0h when level (two carts, 3BEh-3C4h). MBC7 is centred on 81D0h with about 112 counts per
// g, so half the Yoshi swing is what the real Kirby cartridge gives ("100%").
// Directions match an EverDrive in the Pocket's slot (checked on hardware,
// December 2026); the menu can still flip, swap and scale them.
//
`default_nettype none

module mbc7_tilt #(
    parameter signed [12:0] LEVEL = 13'sd960   // 3C0h
) (
    input  wire        clk,
    input  wire        valid,        // a cart sample has arrived
    input  wire [11:0] tilt_x,
    input  wire [11:0] tilt_y,
    input  wire        inv_x,
    input  wire        inv_y,
    input  wire        swap,
    input  wire [8:0]  percent,      // sensitivity, 0 = 100%
    output reg  [15:0] accel_x = 16'h81D0,
    output reg  [15:0] accel_y = 16'h81D0
);

// 100% is half the Yoshi swing, so percent / 200 = percent * 41 / 8192
function automatic [15:0] accel(input signed [12:0] d, input inv, input signed [16:0] g);
    reg signed [29:0] p;
    begin
        p     = (d * g + 30'sd4096) >>> 13;
        accel = inv ? 16'h81D0 - p[15:0] : 16'h81D0 + p[15:0];
    end
endfunction

reg signed [12:0] dx = 0, dy = 0;
reg signed [16:0] g  = 17'sd4100;
reg               valid_r = 1'b0;

always @(posedge clk) begin
    // the settings and samples change slowly, so one stage is enough
    g       <= $signed({1'b0, percent == 0 ? 9'd100 : percent}) * 17'sd41;
    dx      <= $signed({1'b0, swap ? tilt_y : tilt_x}) - LEVEL;
    dy      <= $signed({1'b0, swap ? tilt_x : tilt_y}) - LEVEL;
    valid_r <= valid;
    accel_x <= valid_r ? accel(dx, inv_x, g) : 16'h81D0;
    accel_y <= valid_r ? accel(dy, inv_y, g) : 16'h81D0;
end

endmodule

`default_nettype wire
