/*
 * Flexible 8-bit streaming MAC
 * SPDX-License-Identifier: Apache-2.0
 *
 * Weight-stationary multiply-accumulate unit. Up to nine 8-bit weights are
 * loaded once into a ring; unsigned 8-bit activations then stream in on
 * ui_in, one per clock, and are summed into a 24-bit accumulator. A 1x1, 2x2
 * or 3x3 window (1, 4 or 9 MACs) produces one dot product, and windows can
 * follow each other with no idle cycles.
 *
 * Protocol (inputs are registered once, so every command takes effect one
 * clock after it is driven; the delay is the same on all pins):
 *   load     mode=1, nine bytes on ui_in, first byte is the first weight used
 *   compute  mode=0, valid_in=1, one activation per clock
 *   latch    latch_and_clear on the clock after a window's last activation
 *            (it may share a clock with the next window's first activation)
 *   read     read_select = 0,1,2 selects result bits [7:0], [15:8], [23:16]
 */

`default_nettype none

module tt_um_flex_mac (
    input  wire [7:0] ui_in,    // weight (mode=1) or activation (mode=0)
    output wire [7:0] uo_out,   // result byte selected by read_select
    input  wire [7:0] uio_in,   // control, see decode below
    output wire [7:0] uio_out,
    output wire [7:0] uio_oe,
    input  wire       ena,
    input  wire       clk,
    input  wire       rst_n
);

  // Pad inputs arrive late (the TT SDC assumes 4 ns), which would leave too
  // little of the period for pad -> multiplier -> adder. Registering them
  // makes the critical path purely internal. No reset: they reload every clock.
  reg [7:0] data_q;
  reg [6:0] ctrl_q;

  always @(posedge clk) begin
    data_q <= ui_in;
    ctrl_q <= uio_in[6:0];
  end

  wire       mode            = ctrl_q[0];
  wire       valid_in        = ctrl_q[1];
  wire       latch_and_clear = ctrl_q[2];
  wire [1:0] window_size     = ctrl_q[4:3];  // 00 1x1, 01 2x2, 1x 3x3
  wire [1:0] read_select     = ctrl_q[6:5];

  // Two-flop synchronizer so every register sees one clean, synchronous reset.
  reg [1:0] rst_sync;
  always @(posedge clk) rst_sync <= {rst_sync[0], rst_n};
  wire rst = ~rst_sync[1];

  wire compute = ~mode & valid_in & ~rst;

  wire win1 = (window_size == 2'b00);
  wire win2 = (window_size == 2'b01);
  wire win3 = window_size[1];

  // Weight ring. The multiplier always reads weight_reg[0]; each MAC rotates
  // the ring so the next weight arrives there. The wrap-around feedback lands
  // on weight_reg[3] for 2x2 and weight_reg[8] for 3x3, and 1x1 never moves.
  // Weights have no reset: they are always loaded before use, and the product
  // mask below keeps stale values out of the sum.
  reg [7:0] weight_reg [0:8];

  wire en_lo = mode | (compute & ~win1);   // weight_reg[0..3]
  wire en_hi = mode | (compute &  win3);   // weight_reg[4..8]

  always @(posedge clk) begin
    if (en_lo) begin
      weight_reg[0] <= weight_reg[1];
      weight_reg[1] <= weight_reg[2];
      weight_reg[2] <= weight_reg[3];
      weight_reg[3] <= (~mode & win2) ? weight_reg[0] : weight_reg[4];
    end
    if (en_hi) begin
      weight_reg[4] <= weight_reg[5];
      weight_reg[5] <= weight_reg[6];
      weight_reg[6] <= weight_reg[7];
      weight_reg[7] <= weight_reg[8];
      weight_reg[8] <= mode ? data_q : weight_reg[0];
    end
  end

  // Masking the product rather than the activation keeps X out of simulation:
  // X * 0 is X, but X & 0 is 0 (weights are X until loaded).
  wire [15:0] product = (data_q * weight_reg[0]) & {16{compute}};

  // One adder covers hold, accumulate, latch and latch+MAC: a clear zeroes
  // the old sum, and an idle cycle adds zero. 24 bits leaves room for about
  // 28 full-scale 3x3 windows before wrapping.
  reg [23:0] accum_reg;
  reg [23:0] shadow_reg;

  wire clear = latch_and_clear | rst;

  always @(posedge clk) accum_reg <= (accum_reg & {24{~clear}}) + {8'd0, product};

  // Double buffer so the result can be read while the next window accumulates.
  // Reset also enables the copy, so the shadow clears via the accumulator
  // (reset must last at least two synchronized cycles).
  always @(posedge clk) begin
    if (latch_and_clear | rst)
      shadow_reg <= accum_reg;
  end

  // read_select = 3 repeats the top byte.
  assign uo_out = read_select[1] ? shadow_reg[23:16]
                : read_select[0] ? shadow_reg[15:8]
                :                  shadow_reg[7:0];

  assign uio_out = 8'd0;
  assign uio_oe  = 8'd0;

  wire _unused = &{ena, uio_in[7], 1'b0};

endmodule
