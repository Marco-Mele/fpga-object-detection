// ccl_bbox.v
//
// Single-pass connected component labelling (8-connectivity) with bounding
// boxes, size filter and object count, all in hardware.
//
// Input : one bit per pixel, W x H, raster order (1 = object, 0 = background).
// Output: one 64-bit word per object, then one closing word with tlast.
//
//   object word   [63:56] = 8'h00
//                 [47:32] = object number (1, 2, 3, ...)
//                 [31:24] = xmin  [23:16] = xmax  [15:8] = ymin  [7:0] = ymax
//   closing word  [63:56] = 8'hFF
//                 [55]    = overflow (provisional labels ran out: result invalid)
//                 [47:32] = provisional labels used
//                 [15:0]  = number of objects
//
// The closing word is always sent, also for an empty image. Objects come out
// in raster order of their first (top-left-most) pixel. Objects whose box is
// narrower than min_width or shorter than min_height are skipped.
//
// Algorithm
//   1. Labelling (S_RUN). Every object pixel takes the label of a neighbour
//      (N, then NE, then W, then NW) or a new label. With 8-connectivity at
//      most one merge per pixel is needed: if N is set, W, NW and NE already
//      share its class. A merge is needed only when N is clear, NE is set and
//      W (or NW) is set with a different label.
//   2. Merge (S_FIND, S_LINK). The input stream is paused, both roots are
//      found by following parent pointers, and the larger root is pointed at
//      the smaller one (address and data registered in S_FIND). Hence
//      parent[i] <= i always holds.
//   3. Boxes. Every labelled pixel extends the box of its provisional label.
//      The read-modify-write happens one cycle later in the box update unit,
//      in parallel with the stream.
//   4. Resolve (S_MERGE_RD/S_MERGE_WR, two cycles per label). Labels are
//      visited from the highest to the lowest and each box is merged into
//      its parent's box. A parent always has a lower number, so every box has
//      collected its whole subtree before it is pushed up: the roots end up
//      with the full box of their object.
//   5. Output (S_SCAN_RD/S_SCAN_OUT, two cycles per label). Roots that pass
//      the size filter are sent, then the closing word (S_END).
//
// Timing: every memory read starts from a register. The north-east label is
// read from the line buffer one pixel in advance, and the read-modify-write
// of the boxes is a separate pipeline stage.
//
// Frames are delimited by counting W*H pixels; input tlast is ignored.
// Memories (line buffer, parent table, box table) have no reset and map to
// distributed RAM. 3 <= W <= 256 and H <= 256 (8-bit coordinates).

`timescale 1ns / 1ps
`default_nettype none

module ccl_bbox #(
  parameter W  = 128,
  parameter H  = 128,
  parameter LW = 10           // label width: up to 2^LW - 1 provisional labels
) (
  input  wire        clk,
  input  wire        rst_n,

  input  wire [7:0]  min_width,     // sampled at the first pixel of each frame
  input  wire [7:0]  min_height,

  input  wire        s_axis_tdata,
  input  wire        s_axis_tvalid,
  output wire        s_axis_tready,
  input  wire        s_axis_tlast,

  output reg  [63:0] m_axis_tdata,
  output reg         m_axis_tvalid,
  input  wire        m_axis_tready,
  output reg         m_axis_tlast
);

  localparam CW        = 8;                    // coordinate width
  localparam XW        = $clog2(W);
  localparam NLABELS   = 1 << LW;
  localparam [LW-1:0] MAX_LABEL = NLABELS - 1;

  localparam [3:0] S_RUN      = 4'd0,   // labelling the incoming pixels
                   S_FIND     = 4'd1,   // following parents to both roots (stream paused)
                   S_LINK     = 4'd2,   // pointing the larger root at the smaller
                   S_RESOLVE  = 4'd3,   // frame received: start resolving
                   S_MERGE_RD = 4'd4,   // read parent and box of label idx
                   S_MERGE_WR = 4'd5,   // box update unit merges it into the parent
                   S_SCAN_RD  = 4'd6,   // read parent and box of label idx
                   S_SCAN_OUT = 4'd7,   // send the box if idx is a root and big enough
                   S_END      = 4'd8;   // send the closing word

  // ---------------------------------------------------------------------
  // State
  // ---------------------------------------------------------------------
  reg [3:0]    state;

  reg [CW-1:0] x, y;                    // position of the next input pixel
  reg          first_col, last_col;     // flags of x and y, kept in registers
  reg          first_row, last_row;

  reg [LW-1:0] num_labels;              // labels 1..num_labels are in use
  reg [LW-1:0] next_label;              // num_labels + 1
  reg          labels_full;             // num_labels == MAX_LABEL
  reg          overflow;

  reg [LW-1:0] west;                    // label of (x-1, y)
  reg [LW-1:0] north_west;              // label of (x-1, y-1)
  reg [LW-1:0] north;                   // label of (x,   y-1)
  reg [LW-1:0] north_east;              // label of (x+1, y-1), read in advance
  reg [LW-1:0] row_first;               // label written at (0, y) = line_buf[0]

  reg [LW-1:0] root_a, root_b;          // classes being merged
  reg [LW-1:0] link_hi, link_lo;        // larger and smaller root, registered
  reg          link_we;                 // the roots differ: link them
  reg          merge_at_frame_end;      // the merge was caused by the last pixel

  reg [LW-1:0] idx;                     // label visited by resolve and scan
  reg          scan_root;               // parent[idx] == idx
  reg [31:0]   scan_box;                // bbox[idx]
  reg [15:0]   obj_count;
  reg [7:0]    min_w_q, min_h_q;

  // Box update unit: bbox[bu_addr] <= bu_init ? bu_value : bbox[bu_addr] U bu_value
  reg          bu_valid;
  reg          bu_init;
  reg [LW-1:0] bu_addr;
  reg [31:0]   bu_value;

  // Memories
  reg [LW-1:0] line_buf [0:W-1];        // labels of the previous row
  reg [LW-1:0] parent   [0:NLABELS-1];  // union-find parent table
  reg [31:0]   bbox     [0:NLABELS-1];  // {xmin, xmax, ymin, ymax}

  // ---------------------------------------------------------------------
  // Helpers
  // ---------------------------------------------------------------------
  function [31:0] box_union;
    input [31:0] p, q;
    begin
      box_union[31:24] = (p[31:24] < q[31:24]) ? p[31:24] : q[31:24]; // xmin
      box_union[23:16] = (p[23:16] > q[23:16]) ? p[23:16] : q[23:16]; // xmax
      box_union[15:8]  = (p[15:8]  < q[15:8])  ? p[15:8]  : q[15:8];  // ymin
      box_union[7:0]   = (p[7:0]   > q[7:0])   ? p[7:0]   : q[7:0];   // ymax
    end
  endfunction

  // ---------------------------------------------------------------------
  // Labelling decision for the incoming pixel (registers only)
  // ---------------------------------------------------------------------
  wire [LW-1:0] nb_n   = first_row               ? {LW{1'b0}} : north;
  wire [LW-1:0] nb_ne  = (first_row || last_col) ? {LW{1'b0}} : north_east;
  wire [LW-1:0] nb_nw  = (first_row || first_col) ? {LW{1'b0}} : north_west;
  wire [LW-1:0] nb_w   = first_col               ? {LW{1'b0}} : west;
  wire [LW-1:0] nb_wnw = (nb_w != 0) ? nb_w : nb_nw;  // W and NW are always in one class

  wire          fg         = s_axis_tdata;
  wire          need_new   = fg && (nb_n == 0) && (nb_ne == 0) && (nb_wnw == 0);
  wire          need_merge = fg && (nb_n == 0) && (nb_ne != 0) && (nb_wnw != 0)
                             && (nb_ne != nb_wnw);

  wire [LW-1:0] pixel_label = !fg          ? {LW{1'b0}} :
                              (nb_n  != 0)  ? nb_n       :
                              (nb_ne != 0)  ? nb_ne      :
                              (nb_wnw != 0) ? nb_wnw     :
                              labels_full  ? {LW{1'b0}} :   // overflow: pixel dropped
                                             next_label;

  assign s_axis_tready = (state == S_RUN);
  wire accept = s_axis_tvalid && s_axis_tready;

  // ---------------------------------------------------------------------
  // Line buffer: write the current label, read ahead for the next pixel.
  // For the next pixel (x+1, y) the north-east label is line_buf[x+2]; for
  // the first pixel of the next row the north and north-east labels are
  // line_buf[0] and line_buf[1], already rewritten with this row.
  // line_buf[0] is kept in row_first as well: a second read port at a
  // constant address would make synthesis build the buffer from flip-flops.
  // ---------------------------------------------------------------------
  wire [CW-1:0] x_plus_2   = x + 2'd2;
  wire [XW-1:0] ahead_addr = last_col ? 1 : x_plus_2[XW-1:0];
  wire [LW-1:0] lb_ahead   = line_buf[ahead_addr];

  always @(posedge clk) begin
    if (accept)
      line_buf[x[XW-1:0]] <= pixel_label;
  end

  // ---------------------------------------------------------------------
  // Parent table: three read ports, one write port
  // ---------------------------------------------------------------------
  wire [LW-1:0] par_a     = parent[root_a];
  wire [LW-1:0] par_b     = parent[root_b];
  wire [LW-1:0] par_i     = parent[idx];
  wire          a_is_root = (par_a == root_a);
  wire          b_is_root = (par_b == root_b);

  always @(posedge clk) begin
    if (accept && need_new && !labels_full)
      parent[next_label] <= next_label;
    else if (state == S_LINK && link_we)
      parent[link_hi] <= link_lo;
  end

  // ---------------------------------------------------------------------
  // Box table: two read ports, written only by the box update unit
  // ---------------------------------------------------------------------
  wire [31:0] bu_old = bbox[bu_addr];
  wire [31:0] box_i  = bbox[idx];

  always @(posedge clk) begin
    if (bu_valid)
      bbox[bu_addr] <= bu_init ? bu_value : box_union(bu_old, bu_value);
  end

  // ---------------------------------------------------------------------
  // Output scan
  // ---------------------------------------------------------------------
  wire        out_free = !m_axis_tvalid || m_axis_tready;
  wire [CW:0] box_w    = scan_box[23:16] - scan_box[31:24] + 1'b1;
  wire [CW:0] box_h    = scan_box[7:0]   - scan_box[15:8]  + 1'b1;
  wire        show     = scan_root && (box_w >= min_w_q) && (box_h >= min_h_q);

  // ---------------------------------------------------------------------
  // Control
  // ---------------------------------------------------------------------
  always @(posedge clk) begin
    if (!rst_n) begin
      state              <= S_RUN;
      x                  <= 0;
      y                  <= 0;
      first_col          <= 1'b1;
      last_col           <= 1'b0;
      first_row          <= 1'b1;
      last_row           <= 1'b0;
      num_labels         <= 0;
      next_label         <= 1;
      labels_full        <= 1'b0;
      overflow           <= 1'b0;
      west               <= 0;
      north_west         <= 0;
      north              <= 0;
      north_east         <= 0;
      row_first          <= 0;
      root_a             <= 0;
      root_b             <= 0;
      link_hi            <= 0;
      link_lo            <= 0;
      link_we            <= 1'b0;
      merge_at_frame_end <= 1'b0;
      idx                <= 0;
      scan_root          <= 1'b0;
      scan_box           <= 32'd0;
      obj_count          <= 16'd0;
      min_w_q            <= 8'd0;
      min_h_q            <= 8'd0;
      bu_valid           <= 1'b0;
      bu_init            <= 1'b0;
      bu_addr            <= 0;
      bu_value           <= 32'd0;
      m_axis_tvalid      <= 1'b0;
      m_axis_tdata       <= 64'd0;
      m_axis_tlast       <= 1'b0;
    end else begin
      if (m_axis_tready)
        m_axis_tvalid <= 1'b0;

      // Box update for the pixel accepted in this cycle (overridden below
      // while resolving)
      bu_valid <= accept && (pixel_label != 0);
      bu_init  <= need_new;
      bu_addr  <= pixel_label;
      bu_value <= {x, x, y, y};

      case (state)
        S_RUN: begin
          if (accept) begin
            if (first_col && first_row) begin    // size filter of this frame
              min_w_q <= min_width;
              min_h_q <= min_height;
            end

            west <= pixel_label;
            if (first_col)
              row_first <= pixel_label;
            if (last_col) begin                  // next pixel starts a row
              north      <= row_first;
              north_west <= 0;
              north_east <= lb_ahead;
            end else begin
              north      <= nb_ne;
              north_west <= nb_n;
              north_east <= lb_ahead;
            end

            if (need_new) begin
              if (labels_full)
                overflow <= 1'b1;
              else begin
                num_labels  <= next_label;
                next_label  <= next_label + 1'b1;
                labels_full <= (next_label == MAX_LABEL);
              end
            end

            if (last_col) begin
              x         <= 0;
              first_col <= 1'b1;
              last_col  <= 1'b0;
              y         <= y + 1'b1;
              first_row <= 1'b0;
              last_row  <= (y + 1'b1 == H - 1);
            end else begin
              x         <= x + 1'b1;
              first_col <= 1'b0;
              last_col  <= (x + 1'b1 == W - 1);
            end

            root_a             <= nb_ne;
            root_b             <= nb_wnw;
            merge_at_frame_end <= last_col && last_row;

            if (need_merge)
              state <= S_FIND;
            else if (last_col && last_row)
              state <= S_RESOLVE;
          end
        end

        S_FIND: begin
          // Registered for S_LINK. In the last S_FIND cycle root_a and
          // root_b do not change, so these are the final roots.
          link_hi <= (root_a < root_b) ? root_b : root_a;
          link_lo <= (root_a < root_b) ? root_a : root_b;
          link_we <= (root_a != root_b);
          if (a_is_root && b_is_root)
            state <= S_LINK;
          else begin
            if (!a_is_root) root_a <= par_a;
            if (!b_is_root) root_b <= par_b;
          end
        end

        S_LINK: begin                            // link is written above
          state <= merge_at_frame_end ? S_RESOLVE : S_RUN;
        end

        S_RESOLVE: begin
          obj_count <= 16'd0;
          if (num_labels == 0)
            state <= S_END;
          else begin
            idx   <= num_labels;
            state <= S_MERGE_RD;
          end
        end

        S_MERGE_RD: begin
          bu_valid <= (par_i != idx);            // roots keep their box
          bu_init  <= 1'b0;
          bu_addr  <= par_i;
          bu_value <= box_i;
          state    <= S_MERGE_WR;
        end

        S_MERGE_WR: begin                        // box update unit is busy
          if (idx == 1)
            state <= S_SCAN_RD;                  // idx stays 1
          else begin
            idx   <= idx - 1'b1;
            state <= S_MERGE_RD;
          end
        end

        S_SCAN_RD: begin
          scan_root <= (par_i == idx);
          scan_box  <= box_i;
          state     <= S_SCAN_OUT;
        end

        S_SCAN_OUT: begin
          if (!show || out_free) begin
            if (show) begin
              m_axis_tvalid <= 1'b1;
              m_axis_tdata  <= {16'h0000, obj_count + 16'd1, scan_box};
              m_axis_tlast  <= 1'b0;
              obj_count     <= obj_count + 16'd1;
            end
            if (idx == num_labels)
              state <= S_END;
            else begin
              idx   <= idx + 1'b1;
              state <= S_SCAN_RD;
            end
          end
        end

        S_END: begin
          if (out_free) begin
            m_axis_tvalid <= 1'b1;
            m_axis_tdata  <= {8'hFF, overflow, 7'd0,
                              {(16 - LW){1'b0}}, num_labels,
                              16'h0000, obj_count};
            m_axis_tlast  <= 1'b1;
            state         <= S_RUN;
            x             <= 0;
            y             <= 0;
            first_col     <= 1'b1;
            last_col      <= 1'b0;
            first_row     <= 1'b1;
            last_row      <= 1'b0;
            num_labels    <= 0;
            next_label    <= 1;
            labels_full   <= 1'b0;
            overflow      <= 1'b0;
          end
        end

        default: state <= S_RUN;
      endcase
    end
  end

endmodule

`default_nettype wire
