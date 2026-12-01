// Simulation-only functional models. These are excluded from synthesis; genuine
// CC_* declarations come from the installed Yosys GateMate library.
`timescale 1ns/1ps
module CC_USR_RSTN(output wire USR_RSTN);
  // Testbenches may drive configuration_ready to emulate a configuration reset.
  logic configuration_ready = 0;
  initial #200 configuration_ready = 1;
  assign USR_RSTN = configuration_ready;
endmodule

module CC_PLL #(
  parameter string REF_CLK="25.0", OUT_CLK="25.0", PERF_MD="LOWPOWER",
  parameter LOW_JITTER=1, LOCK_REQ=1, CI_FILTER_CONST=2, CP_FILTER_CONST=4,
  CLK180_DOUB=0, CLK270_DOUB=0
)(input CLK_REF, USR_CLK_REF, CLK_FEEDBACK, USR_LOCKED_STDY_RST,
  output wire USR_PLL_LOCKED_STDY, USR_PLL_LOCKED, CLK0,
  output wire CLK90, CLK180, CLK270, CLK_REF_OUT);
  real half_period;
  logic startup_complete = 0, force_unlock = 0, free_clock = 0, lock_lost = 0;
  initial begin
    half_period = 500.0 / OUT_CLK.atoreal();
    if (half_period <= 0) $fatal(1,"invalid simulated PLL frequency");
    forever begin #(half_period); free_clock=~free_clock; end
  end
  initial begin repeat (32) @(posedge CLK_REF); startup_complete = 1; end
  assign USR_PLL_LOCKED = startup_complete & ~force_unlock;
  // Hardware STDY latches loss until explicitly re-armed. Unlike the software
  // StickyLock, it does NOT ignore subsequent raw-lock losses.
  always @(negedge USR_PLL_LOCKED or posedge USR_LOCKED_STDY_RST)
    if (USR_LOCKED_STDY_RST) lock_lost = 0;
    else if (startup_complete) lock_lost = 1;
  assign USR_PLL_LOCKED_STDY = USR_PLL_LOCKED & ~lock_lost;
  assign CLK0 = (LOCK_REQ && !USR_PLL_LOCKED) ? 1'b0 : free_clock;
  // Model the genuine quarter-cycle phase for RGMII forwarded-clock tests.
  assign #(250.0 / OUT_CLK.atoreal()) CLK90=CLK0;
  assign CLK180=~CLK0;
  assign CLK270=~CLK0;
  assign CLK_REF_OUT=CLK_REF;
endmodule
