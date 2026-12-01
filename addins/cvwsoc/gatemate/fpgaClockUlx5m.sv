// GateMate board clock/reset startup, following the reference SoCCRG/StickyLock.
// No reset is derived from PLL lock until AFTER lock is qualified in clk25.
module fpgaClockUlx5m (
  (* clkbuf_inhibit = 1 *) input logic clk25,
  input logic resetn,
  output logic system_clk, ready, pll_locked
);
  logic configuration_rst_n, ref_rst_n;
  logic pll_locked_stdy;
  CC_USR_RSTN configuration_reset (.USR_RSTN(configuration_rst_n));
  // BTN1 is active-low. This also stretches steady-status re-arm past 2 clk25
  // cycles. It is independent of PLL output clocks and all lock/status signals.
  fpga_reset_sync reference_reset (.clk_i(clk25),
    .arst_ni(configuration_rst_n & resetn), .rst_ni(ref_rst_n));

  begin : pll_clock
    CC_PLL #(.REF_CLK("25.0"), .OUT_CLK("20.000000"),
      .PERF_MD("ECONOMY"), .LOW_JITTER(1), .LOCK_REQ(0)) pll (
      .CLK_REF(clk25), .USR_CLK_REF(), .CLK_FEEDBACK(1'b0),
      .USR_LOCKED_STDY_RST(~ref_rst_n), .USR_PLL_LOCKED_STDY(pll_locked_stdy),
      .USR_PLL_LOCKED(pll_locked), .CLK0(system_clk), .CLK90(), .CLK180(),
      .CLK270(), .CLK_REF_OUT());
    // Documented working LiteX builds use LOCK_REQ=0, keeping the output clock
    // alive across raw-lock chatter. PLL ECONOMY is independent of SPEED timing.
    // Hardware STDY is a loss-history latch, NOT the software qualification flag.
    logic stable_locked;
    gatemate_sticky_lock #(.STABLE_CYCLES(25000)) lock_filter (
      .clk_i(clk25), .rst_ni(ref_rst_n), .raw_locked_i(pll_locked),
      .locked_o(stable_locked));
    assign ready = ref_rst_n & stable_locked;
  end
endmodule
