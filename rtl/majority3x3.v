// majority3x3.v
//
// 3x3 majority filter on a binary image: an output pixel is 1 when at least
// 5 of the 9 pixels in its 3x3 neighbourhood are 1. Pixels outside the image
// are copies of the nearest edge pixel.
//
// For any threshold t,  median3x3(img) >= t  <=>  majority3x3(img >= t),
// so threshold + this module gives exactly the result of Pillow's
// MedianFilter(3) followed by the same threshold, borders included, without
// sorting 8-bit values.
//
// Timing of the centred window
//   Output (x, y) needs input (x+1, y+1). It is produced when input pixel
//   (x+1, y+1) is accepted; the last pixel of each row is produced one cycle
//   later (state S_EDGE, input paused). After the last input row the module
//   generates a virtual row H (a copy of row H-1) by itself (state S_FLUSH),
//   so the full image comes out without waiting for the next frame.
//
// Storage: a 2*W-bit shift register holds the two previous rows
// (hist[W-1] = row above, hist[2*W-1] = two rows above, same column).
//
// Input tlast is ignored: frames are delimited by counting pixels.
// Output tlast marks the last pixel of each frame. W and H must be >= 2.

`timescale 1ns / 1ps
`default_nettype none

module majority3x3 #(
  parameter W = 128,
  parameter H = 128
) (
  input  wire clk,
  input  wire rst_n,

  input  wire s_axis_tdata,
  input  wire s_axis_tvalid,
  output wire s_axis_tready,
  input  wire s_axis_tlast,

  output reg  m_axis_tdata,
  output reg  m_axis_tvalid,
  input  wire m_axis_tready,
  output reg  m_axis_tlast
);

  localparam XW = $clog2(W);
  localparam YW = $clog2(H + 1);

  localparam [1:0] S_RUN   = 2'd0,   // accepting input pixels
                   S_EDGE  = 2'd1,   // emitting the last pixel of a row
                   S_FLUSH = 2'd2;   // generating the virtual row below the image

  reg [1:0]    state;
  reg [XW-1:0] col;      // column of the incoming (or virtual) pixel
  reg [YW-1:0] row;      // row of the incoming pixel; H while flushing

  reg [2*W-1:0] hist;    // last 2*W pixels, newest in bit 0
  reg [2:0]     win_l;   // {top, middle, bottom} of column col-2
  reg [2:0]     win_c;   // {top, middle, bottom} of column col-1

  wire out_free = !m_axis_tvalid || m_axis_tready;

  wire mid_bit = hist[W-1];                       // (col, row-1)
  wire top_bit = (row == 1) ? mid_bit             // top edge: replicate row 0
                            : hist[2*W-1];        // (col, row-2)
  wire in_bit  = (state == S_FLUSH) ? mid_bit     // bottom edge: replicate row H-1
                                    : s_axis_tdata;
  wire [2:0] win_new = {top_bit, mid_bit, in_bit};

  assign s_axis_tready = (state == S_RUN) && out_free;

  // One step = one input (or virtual) pixel in S_RUN / S_FLUSH,
  // or the end-of-row output in S_EDGE.
  wire step = (state == S_RUN) ? (s_axis_tvalid && out_free) : out_free;

  // Window used for the output of this step
  wire [2:0] left   = (state == S_EDGE) ? win_l
                    : (col == 1)        ? win_c      // left edge: replicate
                    :                     win_l;
  wire [2:0] centre = win_c;
  wire [2:0] right  = (state == S_EDGE) ? win_c      // right edge: replicate
                                        : win_new;

  wire [3:0] ones = left[0]   + left[1]   + left[2]
                  + centre[0] + centre[1] + centre[2]
                  + right[0]  + right[1]  + right[2];

  wire emit = (state == S_EDGE) || ((row != 0) && (col != 0));

  // Row history: plain shift register, no reset (maps to SRLs)
  always @(posedge clk) begin
    if (step && state != S_EDGE)
      hist <= {hist[2*W-2:0], in_bit};
  end

  always @(posedge clk) begin
    if (!rst_n) begin
      state         <= S_RUN;
      col           <= 0;
      row           <= 0;
      win_l         <= 3'd0;
      win_c         <= 3'd0;
      m_axis_tvalid <= 1'b0;
      m_axis_tdata  <= 1'b0;
      m_axis_tlast  <= 1'b0;
    end else begin
      if (m_axis_tready)
        m_axis_tvalid <= 1'b0;

      if (step) begin
        if (emit) begin
          m_axis_tvalid <= 1'b1;
          m_axis_tdata  <= (ones >= 4'd5);
          m_axis_tlast  <= (state == S_EDGE) && (row == H);
        end

        if (state == S_EDGE) begin
          if (row == H) begin              // virtual row done: frame complete
            state <= S_RUN;
            row   <= 0;
          end else if (row == H - 1) begin // last real row done: flush
            state <= S_FLUSH;
            row   <= H;
          end else begin
            state <= S_RUN;
            row   <= row + 1'b1;
          end
        end else begin
          win_l <= win_c;
          win_c <= win_new;
          if (col == W - 1) begin
            col <= 0;
            if (row == 0)
              row <= 1;                    // row 0 alone produces no output
            else
              state <= S_EDGE;
          end else begin
            col <= col + 1'b1;
          end
        end
      end
    end
  end

endmodule

`default_nettype wire
