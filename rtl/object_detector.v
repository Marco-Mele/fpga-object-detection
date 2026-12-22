// object_detector.v
//
// Complete detection pipeline, one module per step:
//
//   RGB pixels -> rgb_to_gray -> box_downscale -> threshold -> majority3x3
//              -> ccl_bbox -> object boxes + count
//
// Input : 32-bit words, one pixel each: [23:16] = R, [15:8] = G, [7:0] = B.
//         The image is (128 * F) x (128 * F) with F = 2^scale_log2,
//         i.e. 128, 256, 512 or 1024 pixels per side, in raster order.
// Output: 64-bit result words from ccl_bbox (see that file), closing word
//         with tlast.
//
// Configuration inputs are sampled once per frame by the stage that uses
// them. Input tlast is optional for the datapath; it is only checked:
// frame_error pulses for one cycle when tlast does not arrive exactly with
// the last pixel of a frame.

`timescale 1ns / 1ps
`default_nettype none

module object_detector #(
  parameter OUT_W = 128,      // size of the image seen by the labeller
  parameter OUT_H = 128,
  parameter LW    = 10        // label width of ccl_bbox
) (
  input  wire        clk,
  input  wire        rst_n,

  // Configuration
  input  wire [1:0]  scale_log2,    // input size = 128 << scale_log2
  input  wire [7:0]  threshold_in,  // pixel is an object pixel if grey >= threshold
  input  wire [7:0]  min_width,     // smallest box reported
  input  wire [7:0]  min_height,

  // Pixel input
  input  wire [31:0] s_axis_tdata,
  input  wire        s_axis_tvalid,
  output wire        s_axis_tready,
  input  wire        s_axis_tlast,

  // Result output
  output wire [63:0] m_axis_tdata,
  output wire        m_axis_tvalid,
  input  wire        m_axis_tready,
  output wire        m_axis_tlast,

  // Status
  output reg         frame_error
);

  // ---------------------------------------------------------------------
  // Input frame check
  // ---------------------------------------------------------------------
  localparam PW = $clog2(OUT_W * OUT_H) + 7;   // pixel counter, up to 64x

  reg  [PW-1:0] pix_count;
  reg  [1:0]    in_scale_q;
  wire          in_first   = (pix_count == 0);
  wire [1:0]    in_scale   = in_first ? scale_log2 : in_scale_q;
  wire [PW-1:0] in_last    = ((OUT_W * OUT_H) << (2 * in_scale)) - 1;
  wire          in_accept  = s_axis_tvalid && s_axis_tready;
  wire          in_is_last = (pix_count == in_last);

  always @(posedge clk) begin
    if (!rst_n) begin
      pix_count   <= 0;
      in_scale_q  <= 2'd0;
      frame_error <= 1'b0;
    end else begin
      frame_error <= in_accept && (s_axis_tlast != in_is_last);
      if (in_accept) begin
        if (in_first)
          in_scale_q <= scale_log2;
        pix_count <= in_is_last ? {PW{1'b0}} : pix_count + 1'b1;
      end
    end
  end

  // ---------------------------------------------------------------------
  // Pipeline
  // ---------------------------------------------------------------------
  wire [7:0] gray_tdata;
  wire       gray_tvalid, gray_tready, gray_tlast;

  wire [7:0] small_tdata;
  wire       small_tvalid, small_tready, small_tlast;

  wire       bin_tdata, bin_tvalid, bin_tready, bin_tlast;
  wire       clean_tdata, clean_tvalid, clean_tready, clean_tlast;

  rgb_to_gray u_gray (
    .clk           (clk),
    .rst_n         (rst_n),
    .s_axis_tdata  (s_axis_tdata[23:0]),
    .s_axis_tvalid (s_axis_tvalid),
    .s_axis_tready (s_axis_tready),
    .s_axis_tlast  (s_axis_tlast),
    .m_axis_tdata  (gray_tdata),
    .m_axis_tvalid (gray_tvalid),
    .m_axis_tready (gray_tready),
    .m_axis_tlast  (gray_tlast)
  );

  box_downscale #(
    .OUT_W (OUT_W),
    .OUT_H (OUT_H)
  ) u_downscale (
    .clk           (clk),
    .rst_n         (rst_n),
    .scale_log2    (scale_log2),
    .s_axis_tdata  (gray_tdata),
    .s_axis_tvalid (gray_tvalid),
    .s_axis_tready (gray_tready),
    .s_axis_tlast  (gray_tlast),
    .m_axis_tdata  (small_tdata),
    .m_axis_tvalid (small_tvalid),
    .m_axis_tready (small_tready),
    .m_axis_tlast  (small_tlast)
  );

  threshold u_threshold (
    .clk           (clk),
    .rst_n         (rst_n),
    .threshold_in  (threshold_in),
    .s_axis_tdata  (small_tdata),
    .s_axis_tvalid (small_tvalid),
    .s_axis_tready (small_tready),
    .s_axis_tlast  (small_tlast),
    .m_axis_tdata  (bin_tdata),
    .m_axis_tvalid (bin_tvalid),
    .m_axis_tready (bin_tready),
    .m_axis_tlast  (bin_tlast)
  );

  majority3x3 #(
    .W (OUT_W),
    .H (OUT_H)
  ) u_majority (
    .clk           (clk),
    .rst_n         (rst_n),
    .s_axis_tdata  (bin_tdata),
    .s_axis_tvalid (bin_tvalid),
    .s_axis_tready (bin_tready),
    .s_axis_tlast  (bin_tlast),
    .m_axis_tdata  (clean_tdata),
    .m_axis_tvalid (clean_tvalid),
    .m_axis_tready (clean_tready),
    .m_axis_tlast  (clean_tlast)
  );

  ccl_bbox #(
    .W  (OUT_W),
    .H  (OUT_H),
    .LW (LW)
  ) u_ccl (
    .clk           (clk),
    .rst_n         (rst_n),
    .min_width     (min_width),
    .min_height    (min_height),
    .s_axis_tdata  (clean_tdata),
    .s_axis_tvalid (clean_tvalid),
    .s_axis_tready (clean_tready),
    .s_axis_tlast  (clean_tlast),
    .m_axis_tdata  (m_axis_tdata),
    .m_axis_tvalid (m_axis_tvalid),
    .m_axis_tready (m_axis_tready),
    .m_axis_tlast  (m_axis_tlast)
  );

endmodule

`default_nettype wire
