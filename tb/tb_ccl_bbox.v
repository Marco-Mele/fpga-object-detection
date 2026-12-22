// tb_ccl_bbox.v  (simulation only)
// Streams binary 128 x 128 images through ccl_bbox and writes the result
// words. +cfg=<file>: one line "min_width min_height" per frame. Without
// +cfg, +min_w / +min_h (default 5) are used for every frame.

`timescale 1ns / 1ps

module tb_ccl_bbox;

  reg clk = 1'b0;
  reg rst_n = 1'b0;
  always #5 clk = ~clk;

  wire        s_tdata, s_tvalid, s_tready, s_tlast;
  wire [63:0] m_tdata;
  wire        m_tvalid, m_tready, m_tlast;
  wire [31:0] frames_started, frames_seen;
  wire        src_finished;

  reg [8*512-1:0] cfg_name;
  integer cfg_fd, rc, v1, v2;
  reg [7:0] min_w, min_h;
  initial begin
    cfg_fd = 0;
    if (!$value$plusargs("min_w=%d", v1)) v1 = 5;
    if (!$value$plusargs("min_h=%d", v2)) v2 = 5;
    min_w = v1;
    min_h = v2;
    if ($value$plusargs("cfg=%s", cfg_name)) begin
      cfg_fd = $fopen(cfg_name, "r");
      rc = $fscanf(cfg_fd, "%d %d\n", v1, v2);
      if (rc == 2) begin min_w = v1; min_h = v2; end
    end
    repeat (4) @(posedge clk);
    rst_n <= 1'b1;
  end
  always @(posedge clk) begin
    if (s_tvalid && s_tready && s_tlast && cfg_fd != 0) begin
      rc = $fscanf(cfg_fd, "%d %d\n", v1, v2);
      if (rc == 2) begin min_w <= v1; min_h <= v2; end
    end
  end

  axis_source #(.DW(1)) src (
    .clk(clk), .rst_n(rst_n), .frames_allowed(32'hFFFF_FFFF),
    .tdata(s_tdata), .tvalid(s_tvalid), .tready(s_tready), .tlast(s_tlast),
    .frames_started(frames_started), .finished(src_finished)
  );

  ccl_bbox #(.W(128), .H(128), .LW(10)) dut (
    .clk(clk), .rst_n(rst_n), .min_width(min_w), .min_height(min_h),
    .s_axis_tdata(s_tdata), .s_axis_tvalid(s_tvalid),
    .s_axis_tready(s_tready), .s_axis_tlast(s_tlast),
    .m_axis_tdata(m_tdata), .m_axis_tvalid(m_tvalid),
    .m_axis_tready(m_tready), .m_axis_tlast(m_tlast)
  );

  axis_sink #(.DW(64)) snk (
    .clk(clk), .rst_n(rst_n),
    .tdata(m_tdata), .tvalid(m_tvalid), .tready(m_tready), .tlast(m_tlast),
    .frames_seen(frames_seen)
  );

endmodule
