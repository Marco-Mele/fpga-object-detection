// tb_rgb_to_gray.v  (simulation only)
// Streams RGB words from +in through rgb_to_gray and writes the grey values
// to +out. See axis_source.v / axis_sink.v for the plusargs.

`timescale 1ns / 1ps

module tb_rgb_to_gray;

  reg clk = 1'b0;
  reg rst_n = 1'b0;
  always #5 clk = ~clk;
  initial begin
    repeat (4) @(posedge clk);
    rst_n <= 1'b1;
  end

  wire [23:0] s_tdata;
  wire        s_tvalid, s_tready, s_tlast;
  wire [7:0]  m_tdata;
  wire        m_tvalid, m_tready, m_tlast;
  wire [31:0] frames_started, frames_seen;
  wire        src_finished;

  axis_source #(.DW(24)) src (
    .clk(clk), .rst_n(rst_n), .frames_allowed(32'hFFFF_FFFF),
    .tdata(s_tdata), .tvalid(s_tvalid), .tready(s_tready), .tlast(s_tlast),
    .frames_started(frames_started), .finished(src_finished)
  );

  rgb_to_gray dut (
    .clk(clk), .rst_n(rst_n),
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
