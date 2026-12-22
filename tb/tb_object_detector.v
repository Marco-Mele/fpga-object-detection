// tb_object_detector.v  (simulation only)
//
// System testbench: object_detector_axi with its AXI4-Lite registers, an
// AXI4-Stream pixel source and a result sink.
//
// Plusargs (besides those of axis_source / axis_sink)
//   +frames=<n>       number of frames in the input file
//   +cfg=<file>       one line per frame: "threshold scale min_w min_h";
//                     without it +threshold, +scale, +min_w, +min_h are used
//                     (defaults 128, 3, 5, 5) for every frame
//   +sequential=1     send a frame only after the previous result arrived and
//                     the next configuration was written (how a DMA driver
//                     works); default 0 = frames back to back
//
// After every frame the testbench prints
//   REGS frame=<k> status=<hex> frames=<n> cycles=<n> labels=<n>
// and at the end
//   STATUS_AFTER_CLEAR <hex>

`timescale 1ns / 1ps

module tb_object_detector;

  reg clk = 1'b0;
  reg rst_n = 1'b0;
  always #5 clk = ~clk;

  localparam A_CONTROL = 6'h00, A_THRESHOLD = 6'h04, A_SCALE = 6'h08,
             A_MIN_SIZE = 6'h0C, A_STATUS = 6'h10, A_FRAMES = 6'h14,
             A_CYCLES = 6'h18, A_ID = 6'h1C, A_VERSION = 6'h20,
             A_LABELS = 6'h24;

  // AXI4-Lite master signals
  reg  [5:0]  awaddr = 0;
  reg         awvalid = 0;
  wire        awready;
  reg  [31:0] wdata = 0;
  reg  [3:0]  wstrb = 0;
  reg         wvalid = 0;
  wire        wready;
  wire [1:0]  bresp;
  wire        bvalid;
  reg         bready = 0;
  reg  [5:0]  araddr = 0;
  reg         arvalid = 0;
  wire        arready;
  wire [31:0] rdata;
  wire [1:0]  rresp;
  wire        rvalid;
  reg         rready = 0;

  // Streams
  wire [31:0] s_tdata;
  wire        s_tvalid, s_tready, s_tlast;
  wire [63:0] m_tdata;
  wire [7:0]  m_tkeep;
  wire        m_tvalid, m_tready, m_tlast;
  wire [31:0] frames_started, frames_seen;
  wire        src_finished;
  reg  [31:0] frames_allowed = 0;

  axis_source #(.DW(32)) src (
    .clk(clk), .rst_n(rst_n), .frames_allowed(frames_allowed),
    .tdata(s_tdata), .tvalid(s_tvalid), .tready(s_tready), .tlast(s_tlast),
    .frames_started(frames_started), .finished(src_finished)
  );

  object_detector_axi dut (
    .aclk(clk), .aresetn(rst_n),
    .s_axi_ctrl_awaddr(awaddr), .s_axi_ctrl_awvalid(awvalid),
    .s_axi_ctrl_awready(awready), .s_axi_ctrl_wdata(wdata),
    .s_axi_ctrl_wstrb(wstrb), .s_axi_ctrl_wvalid(wvalid),
    .s_axi_ctrl_wready(wready), .s_axi_ctrl_bresp(bresp),
    .s_axi_ctrl_bvalid(bvalid), .s_axi_ctrl_bready(bready),
    .s_axi_ctrl_araddr(araddr), .s_axi_ctrl_arvalid(arvalid),
    .s_axi_ctrl_arready(arready), .s_axi_ctrl_rdata(rdata),
    .s_axi_ctrl_rresp(rresp), .s_axi_ctrl_rvalid(rvalid),
    .s_axi_ctrl_rready(rready),
    .s_axis_tdata(s_tdata), .s_axis_tvalid(s_tvalid),
    .s_axis_tready(s_tready), .s_axis_tlast(s_tlast),
    .m_axis_tdata(m_tdata), .m_axis_tkeep(m_tkeep),
    .m_axis_tvalid(m_tvalid), .m_axis_tready(m_tready),
    .m_axis_tlast(m_tlast)
  );

  axis_sink #(.DW(64)) snk (
    .clk(clk), .rst_n(rst_n),
    .tdata(m_tdata), .tvalid(m_tvalid), .tready(m_tready), .tlast(m_tlast),
    .frames_seen(frames_seen)
  );

  // ---------------------------------------------------------------------
  // AXI4-Lite tasks: inputs change on the falling edge, handshakes happen
  // on the rising edge.
  // ---------------------------------------------------------------------
  task axi_write;
    input [5:0]  addr;
    input [31:0] data;
    begin
      @(negedge clk);
      awaddr  = addr;
      wdata   = data;
      wstrb   = 4'hF;
      awvalid = 1'b1;
      wvalid  = 1'b1;
      bready  = 1'b1;
      #1;
      while (!(awready && wready)) begin @(negedge clk); #1; end
      @(posedge clk);
      @(negedge clk);
      awvalid = 1'b0;
      wvalid  = 1'b0;
      #1;
      while (!bvalid) begin @(negedge clk); #1; end
      if (bresp != 2'b00) $display("ERROR: write response %b", bresp);
      @(posedge clk);
      @(negedge clk);
      bready = 1'b0;
    end
  endtask

  task axi_read;
    input  [5:0]  addr;
    output [31:0] data;
    begin
      @(negedge clk);
      araddr  = addr;
      arvalid = 1'b1;
      rready  = 1'b1;
      #1;
      while (!arready) begin @(negedge clk); #1; end
      @(posedge clk);
      @(negedge clk);
      arvalid = 1'b0;
      #1;
      while (!rvalid) begin @(negedge clk); #1; end
      data = rdata;
      if (rresp != 2'b00) $display("ERROR: read response %b", rresp);
      @(posedge clk);
      @(negedge clk);
      rready = 1'b0;
    end
  endtask

  // ---------------------------------------------------------------------
  // Configuration
  // ---------------------------------------------------------------------
  reg [8*512-1:0] cfg_name;
  integer cfg_fd, rc, n_frames, sequential, k;
  integer c_thr, c_scale, c_minw, c_minh;
  reg [31:0] value, status, frames_reg, cycles_reg, labels_reg;

  task next_config;
    begin
      if (cfg_fd != 0) begin
        rc = $fscanf(cfg_fd, "%d %d %d %d\n", c_thr, c_scale, c_minw, c_minh);
        if (rc != 4) begin
          c_thr = -1;               // no more lines: keep the registers
        end
      end
      if (c_thr >= 0) begin
        axi_write(A_THRESHOLD, c_thr);
        axi_write(A_SCALE, c_scale);
        axi_write(A_MIN_SIZE, (c_minh << 8) | c_minw);
      end
    end
  endtask

  initial begin
    if (!$value$plusargs("frames=%d", n_frames))     n_frames = 1;
    if (!$value$plusargs("sequential=%d", sequential)) sequential = 0;
    if (!$value$plusargs("threshold=%d", c_thr))     c_thr = 128;
    if (!$value$plusargs("scale=%d", c_scale))       c_scale = 3;
    if (!$value$plusargs("min_w=%d", c_minw))        c_minw = 5;
    if (!$value$plusargs("min_h=%d", c_minh))        c_minh = 5;
    cfg_fd = 0;
    if ($value$plusargs("cfg=%s", cfg_name))
      cfg_fd = $fopen(cfg_name, "r");

    // 20 cycles: longer than the 100 ns global set/reset of the Xilinx
    // primitives, so the post-implementation netlist starts like the RTL
    repeat (20) @(posedge clk);
    rst_n <= 1'b1;
    repeat (2) @(posedge clk);

    axi_read(A_ID, value);
    if (value !== 32'h4F424A44) $display("ERROR: ID register reads %h", value);
    axi_read(A_VERSION, value);
    $display("VERSION %h", value);

    next_config;

    if (!sequential)
      frames_allowed = 32'hFFFF_FFFF;

    for (k = 0; k < n_frames; k = k + 1) begin
      if (sequential)
        frames_allowed = k + 1;
      while (frames_seen < k + 1) @(posedge clk);
      axi_read(A_STATUS, status);
      axi_read(A_FRAMES, frames_reg);
      axi_read(A_CYCLES, cycles_reg);
      axi_read(A_LABELS, labels_reg);
      $display("REGS frame=%0d status=%h frames=%0d cycles=%0d labels=%0d",
               k, status, frames_reg, cycles_reg, labels_reg);
      if (sequential && k + 1 < n_frames)
        next_config;
    end

    axi_write(A_STATUS, 32'd1);           // clear the sticky frame error
    axi_read(A_STATUS, status);
    $display("STATUS_AFTER_CLEAR %h", status);
  end

endmodule
