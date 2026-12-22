// tb_box_downscale.v  (simulation only)
// Streams grey pixels through box_downscale.
// +cfg=<file>: one line per frame with scale_log2 (applied before the frame
// enters the module). Without +cfg, +scale=<n> is used for every frame.

`timescale 1ns / 1ps

module tb_box_downscale;

  reg clk = 1'b0;
  reg rst_n = 1'b0;
  always #5 clk = ~clk;

  wire [7:0]  s_tdata, m_tdata;
  wire        s_tvalid, s_tready, s_tlast;
  wire        m_tvalid, m_tready, m_tlast;
  wire [31:0] frames_started, frames_seen;
  wire        src_finished;

  // Per-frame configuration
  reg [8*512-1:0] cfg_name;
  integer cfg_fd, rc, value;
  reg [1:0] scale_log2;
  initial begin
    cfg_fd = 0;
    if (!$value$plusargs("scale=%d", value)) value = 0;
    scale_log2 = value;
    if ($value$plusargs("cfg=%s", cfg_name)) begin
      cfg_fd = $fopen(cfg_name, "r");
      rc = $fscanf(cfg_fd, "%d\n", value);
      if (rc == 1) scale_log2 = value;
    end
    repeat (4) @(posedge clk);
    rst_n <= 1'b1;
  end
  always @(posedge clk) begin
    if (s_tvalid && s_tready && s_tlast && cfg_fd != 0) begin
      rc = $fscanf(cfg_fd, "%d\n", value);
      if (rc == 1) scale_log2 <= value;
    end
  end

  axis_source #(.DW(8)) src (
    .clk(clk), .rst_n(rst_n), .frames_allowed(32'hFFFF_FFFF),
    .tdata(s_tdata), .tvalid(s_tvalid), .tready(s_tready), .tlast(s_tlast),
    .frames_started(frames_started), .finished(src_finished)
  );

  box_downscale #(.OUT_W(128), .OUT_H(128)) dut (
    .clk(clk), .rst_n(rst_n), .scale_log2(scale_log2),
    .s_axis_tdata(s_tdata), .s_axis_tvalid(s_tvalid),
    .s_axis_tready(s_tready), .s_axis_tlast(s_tlast),
    .m_axis_tdata(m_tdata), .m_axis_tvalid(m_tvalid),
    .m_axis_tready(m_tready), .m_axis_tlast(m_tlast)
  );

  axis_sink #(.DW(8)) snk (
    .clk(clk), .rst_n(rst_n),
    .tdata(m_tdata), .tvalid(m_tvalid), .tready(m_tready), .tlast(m_tlast),
    .frames_seen(frames_seen)
  );

endmodule
