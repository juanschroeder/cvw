// GateMate TX clocking, matching ULX5M-GS reference SoCCRG:
// independent 125 MHz ECONOMY PLL, LOCK_REQ=0, 90-degree forwarded TXC.
module fpgaEthClockUlx5m (
  (* clkbuf_inhibit = 1 *) input logic clk25,
  input logic system_clk, resetn, system_ready,
  output logic tx125, tx125_90, ready
);
  logic locked, stable_locked;
  CC_PLL #(.REF_CLK("25.0"), .OUT_CLK("125.0"), .PERF_MD("ECONOMY"),
    .LOW_JITTER(1), .LOCK_REQ(0)) pll (
    .CLK_REF(clk25), .USR_CLK_REF(), .CLK_FEEDBACK(1'b0),
    .USR_LOCKED_STDY_RST(~(resetn & system_ready)), .USR_PLL_LOCKED_STDY(),
    .USR_PLL_LOCKED(locked), .CLK0(tx125), .CLK90(tx125_90),
    .CLK180(), .CLK270(), .CLK_REF_OUT());
  gatemate_sticky_lock #(.STABLE_CYCLES(25000)) qualify (
    .clk_i(clk25), .rst_ni(resetn & system_ready), .raw_locked_i(locked),
    .locked_o(stable_locked));
  fpga_reset_sync release_tx (
    .clk_i(system_clk), .arst_ni(resetn & system_ready & stable_locked), .rst_ni(ready));
endmodule
