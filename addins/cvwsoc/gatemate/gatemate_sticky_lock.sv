// SystemVerilog adaptation of Goran Mahovlic's BSD-2-Clause StickyLock:
// https://github.com/goran-mahovlic/ulx5m-litex-ai/blob/main/ulx5m-gs-linux-sbc/gateware/sticky_lock.py
// Matches two-stage synchronization, consecutive-lock qualification, and
// sticky output. Explicit asynchronous reset also clears the synchronizer.
// RTL equivalent of the reference StickyLock: qualify in the independent
// reference-clock domain, then hold until a deliberate configuration/button reset.
module gatemate_sticky_lock #(
  parameter int unsigned STABLE_CYCLES = 25000
)(
  input logic clk_i, rst_ni, raw_locked_i,
  output logic locked_o = 1'b0
);
  localparam int unsigned COUNT_BITS = $clog2(STABLE_CYCLES + 1);
  (* ASYNC_REG = "TRUE" *) logic [1:0] raw_sync = '0;
  logic [COUNT_BITS-1:0] count = '0;
  always_ff @(posedge clk_i or negedge rst_ni) begin
    if (!rst_ni) begin
      raw_sync <= '0;
      count <= '0;
      locked_o <= 1'b0;
    end else begin
      raw_sync <= {raw_sync[0], raw_locked_i};
      if (!locked_o) begin
        if (!raw_sync[1]) count <= '0;
        else if (count == COUNT_BITS'(STABLE_CYCLES - 1)) locked_o <= 1'b1;
        else count <= count + 1'b1;
      end
    end
  end
endmodule
