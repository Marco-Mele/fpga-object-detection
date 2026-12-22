// object_detector_axi.v
//
// object_detector with AXI4-Lite control registers, ready to be connected
// to an AXI DMA (MM2S -> s_axis, m_axis -> S2MM) and to a Zynq PS (control).
//
// Register map (32-bit, byte addresses)
//   0x00 CONTROL    W   bit 0: write 1 to reset the pipeline (self-clearing)
//   0x04 THRESHOLD  RW  [7:0]  grey threshold, default 128
//   0x08 SCALE      RW  [1:0]  input size = 128 << SCALE, default 3 (1024)
//   0x0C MIN_SIZE   RW  [7:0]  minimum box width, [15:8] minimum box height,
//                              default 5 x 5
//   0x10 STATUS     R   [0]  frame error (input tlast misplaced), sticky,
//                            write 1 to clear
//                       [1]  overflow in the last frame
//                       [31:16] objects found in the last frame
//   0x14 FRAMES     R   frames completed since reset
//   0x18 CYCLES     R   clock cycles of the last frame, from its first input
//                       pixel to its closing word (frames sent one at a time)
//   0x1C ID         R   0x4F424A44 ("OBJD")
//   0x20 VERSION    R   0x00000100 (0.1.0)
//   0x24 LABELS     R   provisional labels used in the last frame
//
// New configuration values take effect from the next frame.

`timescale 1ns / 1ps
`default_nettype none

module object_detector_axi #(
  parameter OUT_W = 128,
  parameter OUT_H = 128,
  parameter LW    = 10
) (
  // The attributes only tell Vivado's block design which interfaces use this
  // clock and reset; other tools ignore them.
  (* X_INTERFACE_INFO = "xilinx.com:signal:clock:1.0 aclk CLK" *)
  (* X_INTERFACE_PARAMETER = "ASSOCIATED_BUSIF s_axi_ctrl:s_axis:m_axis, ASSOCIATED_RESET aresetn" *)
  input  wire        aclk,
  (* X_INTERFACE_INFO = "xilinx.com:signal:reset:1.0 aresetn RST" *)
  (* X_INTERFACE_PARAMETER = "POLARITY ACTIVE_LOW" *)
  input  wire        aresetn,

  // AXI4-Lite slave (control)
  input  wire [5:0]  s_axi_ctrl_awaddr,
  input  wire        s_axi_ctrl_awvalid,
  output wire        s_axi_ctrl_awready,
  input  wire [31:0] s_axi_ctrl_wdata,
  input  wire [3:0]  s_axi_ctrl_wstrb,
  input  wire        s_axi_ctrl_wvalid,
  output wire        s_axi_ctrl_wready,
  output wire [1:0]  s_axi_ctrl_bresp,
  output reg         s_axi_ctrl_bvalid,
  input  wire        s_axi_ctrl_bready,
  input  wire [5:0]  s_axi_ctrl_araddr,
  input  wire        s_axi_ctrl_arvalid,
  output wire        s_axi_ctrl_arready,
  output reg  [31:0] s_axi_ctrl_rdata,
  output wire [1:0]  s_axi_ctrl_rresp,
  output reg         s_axi_ctrl_rvalid,
  input  wire        s_axi_ctrl_rready,

  // AXI4-Stream slave (pixels)
  input  wire [31:0] s_axis_tdata,
  input  wire        s_axis_tvalid,
  output wire        s_axis_tready,
  input  wire        s_axis_tlast,

  // AXI4-Stream master (results)
  output wire [63:0] m_axis_tdata,
  output wire [7:0]  m_axis_tkeep,
  output wire        m_axis_tvalid,
  input  wire        m_axis_tready,
  output wire        m_axis_tlast
);

  localparam [31:0] ID_VALUE      = 32'h4F424A44;
  localparam [31:0] VERSION_VALUE = 32'h00000100;

  // ---------------------------------------------------------------------
  // Registers
  // ---------------------------------------------------------------------
  reg        soft_reset;
  reg [7:0]  reg_threshold;
  reg [1:0]  reg_scale;
  reg [7:0]  reg_min_w, reg_min_h;
  reg        sticky_frame_error;
  reg        last_overflow;
  reg [15:0] last_count;
  reg [15:0] last_labels;
  reg [31:0] frame_counter;
  reg [31:0] last_cycles;
  reg [31:0] cycle_counter;
  reg        measuring;

  wire core_rst_n = aresetn && !soft_reset;

  // ---------------------------------------------------------------------
  // AXI4-Lite write channel: address and data are taken together
  // ---------------------------------------------------------------------
  wire wr_fire = s_axi_ctrl_awvalid && s_axi_ctrl_wvalid && !s_axi_ctrl_bvalid;
  assign s_axi_ctrl_awready = wr_fire;
  assign s_axi_ctrl_wready  = wr_fire;
  assign s_axi_ctrl_bresp   = 2'b00;

  wire [3:0] wr_word = s_axi_ctrl_awaddr[5:2];

  // ---------------------------------------------------------------------
  // AXI4-Lite read channel
  // ---------------------------------------------------------------------
  wire rd_fire = s_axi_ctrl_arvalid && !s_axi_ctrl_rvalid;
  assign s_axi_ctrl_arready = rd_fire;
  assign s_axi_ctrl_rresp   = 2'b00;

  reg [31:0] rd_value;
  always @(*) begin
    case (s_axi_ctrl_araddr[5:2])
      4'h0:    rd_value = 32'd0;
      4'h1:    rd_value = {24'd0, reg_threshold};
      4'h2:    rd_value = {30'd0, reg_scale};
      4'h3:    rd_value = {16'd0, reg_min_h, reg_min_w};
      4'h4:    rd_value = {last_count, 14'd0, last_overflow, sticky_frame_error};
      4'h5:    rd_value = frame_counter;
      4'h6:    rd_value = last_cycles;
      4'h7:    rd_value = ID_VALUE;
      4'h8:    rd_value = VERSION_VALUE;
      4'h9:    rd_value = {16'd0, last_labels};
      default: rd_value = 32'd0;
    endcase
  end

  // ---------------------------------------------------------------------
  // Core
  // ---------------------------------------------------------------------
  wire core_s_tready;
  wire frame_error;

  assign s_axis_tready = core_s_tready && core_rst_n;
  assign m_axis_tkeep  = 8'hFF;

  object_detector #(
    .OUT_W (OUT_W),
    .OUT_H (OUT_H),
    .LW    (LW)
  ) u_core (
    .clk           (aclk),
    .rst_n         (core_rst_n),
    .scale_log2    (reg_scale),
    .threshold_in  (reg_threshold),
    .min_width     (reg_min_w),
    .min_height    (reg_min_h),
    .s_axis_tdata  (s_axis_tdata),
    .s_axis_tvalid (s_axis_tvalid),
    .s_axis_tready (core_s_tready),
    .s_axis_tlast  (s_axis_tlast),
    .m_axis_tdata  (m_axis_tdata),
    .m_axis_tvalid (m_axis_tvalid),
    .m_axis_tready (m_axis_tready),
    .m_axis_tlast  (m_axis_tlast),
    .frame_error   (frame_error)
  );

  wire in_fire  = s_axis_tvalid && s_axis_tready;
  wire end_fire = m_axis_tvalid && m_axis_tready && m_axis_tlast;

  // ---------------------------------------------------------------------
  // Register updates
  // ---------------------------------------------------------------------
  always @(posedge aclk) begin
    if (!aresetn) begin
      soft_reset         <= 1'b0;
      reg_threshold      <= 8'd128;
      reg_scale          <= 2'd3;
      reg_min_w          <= 8'd5;
      reg_min_h          <= 8'd5;
      sticky_frame_error <= 1'b0;
      last_overflow      <= 1'b0;
      last_count         <= 16'd0;
      last_labels        <= 16'd0;
      frame_counter      <= 32'd0;
      last_cycles        <= 32'd0;
      cycle_counter      <= 32'd0;
      measuring          <= 1'b0;
      s_axi_ctrl_bvalid  <= 1'b0;
      s_axi_ctrl_rvalid  <= 1'b0;
      s_axi_ctrl_rdata   <= 32'd0;
    end else begin
      soft_reset <= 1'b0;

      // Write channel
      if (wr_fire) begin
        s_axi_ctrl_bvalid <= 1'b1;
        case (wr_word)
          4'h0: if (s_axi_ctrl_wstrb[0]) soft_reset <= s_axi_ctrl_wdata[0];
          4'h1: if (s_axi_ctrl_wstrb[0]) reg_threshold <= s_axi_ctrl_wdata[7:0];
          4'h2: if (s_axi_ctrl_wstrb[0]) reg_scale <= s_axi_ctrl_wdata[1:0];
          4'h3: begin
            if (s_axi_ctrl_wstrb[0]) reg_min_w <= s_axi_ctrl_wdata[7:0];
            if (s_axi_ctrl_wstrb[1]) reg_min_h <= s_axi_ctrl_wdata[15:8];
          end
          default: ;
        endcase
      end else if (s_axi_ctrl_bready) begin
        s_axi_ctrl_bvalid <= 1'b0;
      end

      // Read channel
      if (rd_fire) begin
        s_axi_ctrl_rvalid <= 1'b1;
        s_axi_ctrl_rdata  <= rd_value;
      end else if (s_axi_ctrl_rready) begin
        s_axi_ctrl_rvalid <= 1'b0;
      end

      // Sticky frame error (write 1 to clear; a new error wins)
      if (wr_fire && wr_word == 4'h4 && s_axi_ctrl_wstrb[0] && s_axi_ctrl_wdata[0])
        sticky_frame_error <= 1'b0;
      if (frame_error)
        sticky_frame_error <= 1'b1;

      // Results of the last frame, taken from the closing word
      if (end_fire) begin
        last_count    <= m_axis_tdata[15:0];
        last_labels   <= m_axis_tdata[47:32];
        last_overflow <= m_axis_tdata[55];
        frame_counter <= frame_counter + 1'b1;
      end

      // Cycle counter: first accepted pixel -> closing word
      if (measuring)
        cycle_counter <= cycle_counter + 1'b1;
      if (end_fire && measuring) begin
        measuring   <= 1'b0;
        last_cycles <= cycle_counter + 1'b1;
      end else if (in_fire && !measuring) begin
        measuring     <= 1'b1;
        cycle_counter <= 32'd1;
      end

      if (soft_reset) begin
        measuring     <= 1'b0;
        cycle_counter <= 32'd0;
      end
    end
  end

endmodule

`default_nettype wire
