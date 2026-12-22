// tb_majority3x3.v  (simulation only)
// Streams a binary image through majority3x3 (128 x 128).

`timescale 1ns / 1ps

module tb_majority3x3;

  reg clk = 1'b0;
  reg rst_n = 1'b0;
  always #5 clk = ~clk;
  initial begin
    repeat (4) @(posedge clk);
    rst_n <= 1'b1;
  end

  wire        s_tdata, s_tvalid, s_tready, s_tlast;
  wire        m_tdata, m_tvalid, m_tready, m_tlast;
  wire [31:0] frames_started, frames_seen;
  wire        src_finished;

  axis_source #(.DW(1)) src (
    .clk(clk), .rst_n(rst_n), .frames_allowed(32'hFFFF_FFFF),
    .tdata(s_tdata), .tvalid(s_tvalid), .tready(s_tready), .tlast(s_tlast),
    .frames_started(frames_started), .finished(src_finished)
  );

  majority3x3 #(.W(128), .H(128)) dut (
    .clk(clk), .rst_n(rst_n),
    .s_axis_tdata(s_tdata), .s_axis_tvalid(s_tvalid),
    .s_axis_tready(s_tready), .s_axis_tlast(s_tlast),
    .m_axis_tdata(m_tdata), .m_axis_tvalid(m_tvalid),
    .m_axis_tready(m_tready), .m_axis_tlast(m_tlast)
  );

  axis_sink #(.DW(1)) snk (
    .clk(clk), .rst_n(rst_n),
    .tdata(m_tdata), .tvalid(m_tvalid), .tready(m_tready), .tlast(m_tlast),
    .frames_seen(frames_seen)
  );

endmodule
