// box_downscale.v
//
// Shrinks a grey image by an integer factor F = 1, 2, 4 or 8 by averaging
// every F x F block:
//
//   out = (sum of the F*F input pixels + F*F/2) / (F*F)
//
// This is the same rounding as Pillow's Image.reduce(F), so the reference
// model can use Pillow directly.
//
// The output is always OUT_W x OUT_H; the input is (OUT_W*F) x (OUT_H*F),
// sent in raster order. F is chosen at run time with scale_log2 (F = 2^scale_log2)
// and sampled at the first pixel of each frame. F = 1 passes the image through.
//
// Implementation
//   - hsum adds the F pixels of one block row inside the current block;
//   - acc_mem[ox] (OUT_W words of 14 bits, distributed RAM) adds the F block
//     rows of block column ox. The first block row overwrites instead of
//     adding, so the memory never needs clearing;
//   - after the last pixel of a block the rounded average is emitted.
//
// Input tlast is ignored: frames are delimited by counting pixels.
// Output tlast marks the last pixel of each output frame.

`timescale 1ns / 1ps
`default_nettype none

module box_downscale #(
  parameter OUT_W = 128,
  parameter OUT_H = 128
) (
  input  wire       clk,
  input  wire       rst_n,

  input  wire [1:0] scale_log2,

  input  wire [7:0] s_axis_tdata,
  input  wire       s_axis_tvalid,
  output wire       s_axis_tready,
  input  wire       s_axis_tlast,

  output reg  [7:0] m_axis_tdata,
  output reg        m_axis_tvalid,
  input  wire       m_axis_tready,
  output reg        m_axis_tlast
);

  localparam OXW = $clog2(OUT_W);       // output column index width
  localparam XW  = $clog2(OUT_W) + 4;   // input column counter (one spare bit)
  localparam YW  = $clog2(OUT_H) + 4;   // input row counter (one spare bit)

  // Input position inside the frame
  reg  [XW-1:0] x;
  reg  [YW-1:0] y;
  reg  [1:0]    scale_q;
  reg           at_frame_start;         // x == 0 && y == 0, kept in a register

  wire [1:0] scale    = at_frame_start ? scale_log2 : scale_q;

  wire [3:0]    block_mask = (4'd1 << scale) - 4'd1;           // F - 1
  wire [2:0]    sub_x      = x[2:0] & block_mask[2:0];
  wire [2:0]    sub_y      = y[2:0] & block_mask[2:0];
  wire [XW-1:0] x_last     = (OUT_W << scale) - 1;
  wire [YW-1:0] y_last     = (OUT_H << scale) - 1;
  wire [XW-1:0] block_col  = x >> scale;
  wire [OXW-1:0] ox        = block_col[OXW-1:0];

  wire last_col_in_block = (sub_x == block_mask[2:0]);
  wire last_row_in_block = (sub_y == block_mask[2:0]);
  wire row_end           = (x == x_last);
  wire frame_end         = row_end && (y == y_last);

  // Accumulators
  reg  [10:0] hsum;                      // up to 8 * 255 = 2040
  reg  [13:0] acc_mem [0:OUT_W-1];       // up to 64 * 255 = 16320

  wire [10:0] hsum_next   = (sub_x == 0) ? {3'd0, s_axis_tdata}
                                         : hsum + s_axis_tdata;
  wire [13:0] acc_prev    = (sub_y == 0) ? 14'd0 : acc_mem[ox];
  wire [13:0] block_sum   = acc_prev + hsum_next;
  wire [13:0] round_const = (scale == 2'd0) ? 14'd0
                                            : (14'd1 << (2 * scale - 1));
  wire [13:0] rounded     = block_sum + round_const;          // <= 16352
  wire [13:0] average     = rounded >> (2 * scale);

  wire accept = s_axis_tvalid && s_axis_tready;
  wire emit   = last_col_in_block && last_row_in_block;

  assign s_axis_tready = !m_axis_tvalid || m_axis_tready;

  // Block-column accumulator memory (no reset, maps to LUT RAM)
  always @(posedge clk) begin
    if (accept && last_col_in_block && !last_row_in_block)
      acc_mem[ox] <= block_sum;
  end

  always @(posedge clk) begin
    if (!rst_n) begin
      x              <= 0;
      y              <= 0;
      scale_q        <= 2'd0;
      at_frame_start <= 1'b1;
      hsum           <= 11'd0;
      m_axis_tvalid  <= 1'b0;
      m_axis_tdata   <= 8'd0;
      m_axis_tlast   <= 1'b0;
    end else begin
      if (m_axis_tready)
        m_axis_tvalid <= 1'b0;

      if (accept) begin
        if (at_frame_start)
          scale_q <= scale_log2;
        at_frame_start <= frame_end;

        hsum <= hsum_next;

        if (emit) begin
          m_axis_tvalid <= 1'b1;
          m_axis_tdata  <= average[7:0];
          m_axis_tlast  <= frame_end;
        end

        if (row_end) begin
          x <= 0;
          y <= (y == y_last) ? {YW{1'b0}} : y + 1'b1;
        end else begin
          x <= x + 1'b1;
        end
      end
    end
  end

endmodule

`default_nettype wire
