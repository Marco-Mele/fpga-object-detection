// rgb_to_gray.v
//
// Converts one 24-bit RGB pixel per transfer to an 8-bit luma value with the
// same integer formula used by Pillow's Image.convert("L"):
//
//   L = (19595*R + 38470*G + 7471*B + 32768) >> 16
//
// The three weights add up to 65536, so a grey input pixel (R = G = B = v)
// comes out unchanged.
//
// Stream format
//   s_axis_tdata[23:16] = R, [15:8] = G, [7:0] = B
//   tlast is passed through unchanged.
//
// Two pipeline stages (products, then sum) so that the multipliers and the
// adder are not in one clock cycle. Both stages move together when the
// output register is free; full throughput.

`timescale 1ns / 1ps
`default_nettype none

module rgb_to_gray (
  input  wire        clk,
  input  wire        rst_n,

  input  wire [23:0] s_axis_tdata,
  input  wire        s_axis_tvalid,
  output wire        s_axis_tready,
  input  wire        s_axis_tlast,

  output reg  [7:0]  m_axis_tdata,
  output reg         m_axis_tvalid,
  input  wire        m_axis_tready,
  output reg         m_axis_tlast
);

  wire [7:0] red   = s_axis_tdata[23:16];
  wire [7:0] green = s_axis_tdata[15:8];
  wire [7:0] blue  = s_axis_tdata[7:0];

  // Stage 1: weighted channels
  reg        p_valid;
  reg        p_last;
  reg [22:0] p_red;      // 19595 * 255 < 2^23
  reg [23:0] p_green;    // 38470 * 255 < 2^24
  reg [20:0] p_blue;     //  7471 * 255 < 2^21

  // Stage 2: sum, rounding and >> 16.
  // Maximum value: 65536 * 255 + 32768 = 16 744 448 < 2^24.
  wire [23:0] luma_sum = p_red + p_green + p_blue + 24'd32768;

  wire advance = !m_axis_tvalid || m_axis_tready;
  assign s_axis_tready = advance;

  always @(posedge clk) begin
    if (!rst_n) begin
      p_valid       <= 1'b0;
      p_last        <= 1'b0;
      p_red         <= 23'd0;
      p_green       <= 24'd0;
      p_blue        <= 21'd0;
      m_axis_tvalid <= 1'b0;
      m_axis_tdata  <= 8'd0;
      m_axis_tlast  <= 1'b0;
    end else if (advance) begin
      p_valid       <= s_axis_tvalid;
      p_last        <= s_axis_tlast;
      p_red         <= 23'd19595 * red;
      p_green       <= 24'd38470 * green;
      p_blue        <= 21'd7471  * blue;
      m_axis_tvalid <= p_valid;
      m_axis_tdata  <= luma_sum[23:16];
      m_axis_tlast  <= p_last;
    end
  end

endmodule

`default_nettype wire
