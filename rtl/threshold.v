// threshold.v
//
// Turns an 8-bit grey pixel into one bit:  out = (pixel >= threshold).
//
// The threshold is sampled at the first pixel of every frame, so changing it
// while a frame is being processed never mixes two thresholds in one image.
// A frame ends with the pixel that carries tlast; the first pixel after reset
// starts a frame.
//
// One register stage, full throughput.

`timescale 1ns / 1ps
`default_nettype none

module threshold (
  input  wire       clk,
  input  wire       rst_n,

  input  wire [7:0] threshold_in,

  input  wire [7:0] s_axis_tdata,
  input  wire       s_axis_tvalid,
  output wire       s_axis_tready,
  input  wire       s_axis_tlast,

  output reg        m_axis_tdata,
  output reg        m_axis_tvalid,
  input  wire       m_axis_tready,
  output reg        m_axis_tlast
);

  reg       first_pixel;     // next accepted pixel starts a frame
  reg [7:0] threshold_q;

  wire [7:0] level = first_pixel ? threshold_in : threshold_q;

  assign s_axis_tready = !m_axis_tvalid || m_axis_tready;

  wire accept = s_axis_tvalid && s_axis_tready;

  always @(posedge clk) begin
    if (!rst_n) begin
      first_pixel   <= 1'b1;
      threshold_q   <= 8'd128;
      m_axis_tvalid <= 1'b0;
      m_axis_tdata  <= 1'b0;
      m_axis_tlast  <= 1'b0;
    end else begin
      if (s_axis_tready)
        m_axis_tvalid <= s_axis_tvalid;

      if (accept) begin
        if (first_pixel)
          threshold_q <= threshold_in;
        first_pixel  <= s_axis_tlast;
        m_axis_tdata <= (s_axis_tdata >= level);
        m_axis_tlast <= s_axis_tlast;
      end
    end
  end

endmodule

`default_nettype wire
