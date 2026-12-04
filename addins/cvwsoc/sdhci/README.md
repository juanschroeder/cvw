# CVWSoC SDHCI integration

The controller runs entirely on the AXI clock, `aclk`. `SD_CLK` is a registered
output to the card; command and DAT engines use registered edge notifications.
The wrapper uses `ClkPreDiv=4`, giving a maximum SDCLK of 25 MHz at AXI100 MHz.

PIO buffer backpressure freezes the synchronous divider's output and phase.
Registered notifications still deliver edges already generated, keeping the
block-size/buffer-readiness path out of command/response enables. See the
[peripheral explanation](../../sdhci/README.md#sd-clock-control) and its directed
tests for details.

The obsolete `InsertRegClkBuf` and `CutDataRegPath` options are removed without
changing the software register map. There is no divided internal clock hierarchy
to constrain. Supported Vivado SoC builds use
`fpga/constraints/constraints-cvwsoc-timing.tcl` for the actual AXI clock and
existing pad budgets.
