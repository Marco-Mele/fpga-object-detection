// axis_source.v  (simulation only)
//
// AXI4-Stream master that sends the words listed in a text file, one per
// line as "<hex word> <tlast>", with optional random pauses on tvalid.
//
// Plusargs
//   +in=<file>         input file (required)
//   +stall_in=<pct>    probability (0..100) of a pause before each word
//   +seed=<n>          random seed
//
// frames_allowed: frame k (counted from 0; a frame ends with a tlast word)
// starts only when k < frames_allowed, so a testbench can hold the stream
// between frames. frame_start pulses when the first word of a frame is put
// on the bus.
//
// Data and index advance together and only when !tvalid || tready, so every
// word is sent exactly once (the original testbench sent the first pixel
// twice).

`timescale 1ns / 1ps

module axis_source #(
  parameter DW = 8
) (
  input  wire          clk,
  input  wire          rst_n,
  input  wire [31:0]   frames_allowed,
  output reg  [DW-1:0] tdata,
  output reg           tvalid,
  input  wire          tready,
  output reg           tlast,
  output reg  [31:0]   frames_started,
  output reg           finished        // every word sent and accepted
);

  reg [8*512-1:0] fname;
  integer fd, rc, seed, stall_pct, last_flag;
  reg [DW-1:0] word;
  reg          at_eof;
  reg          in_frame;                // a frame has started and not ended

  initial begin
    if (!$value$plusargs("in=%s", fname)) begin
      $display("ERROR: missing +in=<file>");
      $finish;
    end
    fd = $fopen(fname, "r");
    if (fd == 0) begin
      $display("ERROR: cannot open input file %0s", fname);
      $finish;
    end
    if (!$value$plusargs("seed=%d", seed))          seed = 1;
    if (!$value$plusargs("stall_in=%d", stall_pct)) stall_pct = 0;
    at_eof         = 1'b0;
    in_frame       = 1'b0;
    tdata          = {DW{1'b0}};
    tvalid         = 1'b0;
    tlast          = 1'b0;
    frames_started = 0;
    finished       = 1'b0;
  end

  always @(posedge clk) begin
    if (!rst_n) begin
      tvalid <= 1'b0;
      tlast  <= 1'b0;
    end else if (!tvalid || tready) begin
      // The previous word (if any) has been taken: choose the next one.
      tvalid <= 1'b0;
      tlast  <= 1'b0;
      if (!at_eof && (in_frame || frames_started < frames_allowed)) begin
        if ((($random(seed) & 32'h7fffffff) % 100) >= stall_pct) begin
          rc = $fscanf(fd, "%h %d\n", word, last_flag);
          if (rc == 2) begin
            if (!in_frame)
              frames_started = frames_started + 1;
            in_frame = (last_flag == 0);
            tdata  <= word;
            tvalid <= 1'b1;
            tlast  <= (last_flag != 0);
          end else begin
            at_eof = 1'b1;
          end
        end
      end
      if (at_eof)
        finished <= 1'b1;
    end
  end

endmodule
