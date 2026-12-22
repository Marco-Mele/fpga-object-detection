// axis_sink.v  (simulation only)
//
// AXI4-Stream slave that writes every received word to a file as
// "<hex word> <tlast>" and can pause tready at random.
//
// Plusargs
//   +out=<file>        output file (required)
//   +frames=<n>        stop after n words with tlast (default 1)
//   +stall_out=<pct>   probability (0..100) that tready is low in a cycle
//   +seed=<n>          random seed (offset from the source's)
//   +tail=<cycles>     cycles to keep listening after the last frame, so
//                      that stray words are caught (default 2000)
//   +timeout=<cycles>  give up after this many cycles (default 200000000)
//
// Prints "FRAME_END <frame> <cycle>" at each tlast and "SIM_DONE" or
// "TIMEOUT" at the end.

`timescale 1ns / 1ps

module axis_sink #(
  parameter DW = 8
) (
  input  wire          clk,
  input  wire          rst_n,
  input  wire [DW-1:0] tdata,
  input  wire          tvalid,
  output reg           tready,
  input  wire          tlast,
  output reg  [31:0]   frames_seen
);

  reg [8*512-1:0] fname;
  integer fd, seed, stall_pct, frames, tail, timeout, cycle, done_cycle, words;

  initial begin
    if (!$value$plusargs("out=%s", fname)) begin
      $display("ERROR: missing +out=<file>");
      $finish;
    end
    fd = $fopen(fname, "w");
    if (fd == 0) begin
      $display("ERROR: cannot open output file %0s", fname);
      $finish;
    end
    if (!$value$plusargs("seed=%d", seed))           seed = 1;
    seed = seed + 7919;
    if (!$value$plusargs("stall_out=%d", stall_pct)) stall_pct = 0;
    if (!$value$plusargs("frames=%d", frames))       frames = 1;
    if (!$value$plusargs("tail=%d", tail))           tail = 2000;
    if (!$value$plusargs("timeout=%d", timeout))     timeout = 200000000;
    cycle       = 0;
    done_cycle  = -1;
    words       = 0;
    frames_seen = 0;
    tready      = 1'b0;
  end

  always @(posedge clk) begin
    cycle = cycle + 1;
    if (!rst_n) begin
      tready <= 1'b0;
    end else begin
      tready <= ((($random(seed) & 32'h7fffffff) % 100) >= stall_pct);
      if (tvalid && tready) begin
        $fwrite(fd, "%h %0d\n", tdata, tlast);
        words = words + 1;
        if (tlast) begin
          $display("FRAME_END %0d %0d", frames_seen, cycle);
          frames_seen <= frames_seen + 1;
          if (frames_seen + 1 == frames)
            done_cycle = cycle;
        end
      end
    end
    if (done_cycle >= 0 && cycle >= done_cycle + tail) begin
      $fclose(fd);
      $display("SIM_DONE words=%0d cycles=%0d", words, cycle);
      $finish;
    end
    if (cycle >= timeout) begin
      $fclose(fd);
      $display("TIMEOUT words=%0d frames=%0d", words, frames_seen);
      $finish;
    end
  end

endmodule
