// Full-SoC diagnostics; both clocks remain independent of CPU execution/reset.
module fpgaDiagnosticsUlx5m #(
  parameter int unsigned SYS_HZ = 5000000
)(
  input logic clk25, system_clk, pll_locked, cpu_rst_n,
  output logic [3:0] led
);
  // Instantiate the exact hardware-proven standalone logic unchanged: a 25-bit
  // initialized free-running counter and direct bit-24 output (no inversion).
  // Only its heartbeat output reaches a pad here; the full CVWSoC stays present.
  wire [7:0] reference_leds;
  gatemate_blink reference_heartbeat (.clk25, .status_led(reference_leds));
  assign led[0] = reference_leds[7]; // IO_SB_A3, LiteX status_led[7].

  localparam int unsigned SYS_HALF = SYS_HZ / 2;
  localparam int unsigned SYS_BITS = $clog2(SYS_HALF);
  logic [SYS_BITS-1:0] sys_count = '0;
  logic sys_blink = 1'b0;
  always_ff @(posedge system_clk) begin
    if (sys_count == SYS_BITS'(SYS_HALF - 1)) begin
      sys_count <= '0;
      sys_blink <= ~sys_blink;
    end else sys_count <= sys_count + 1'b1;
  end

  // v005 LEDs are active-high (FPGA anode, cathode via resistor to GND).
  // PLL raw lock and CPU rst_ni are high
  // when locked / released. No new reset or lock gate is added to either counter.
  assign led[1] = pll_locked; // IO_SB_B3, LiteX status_led[6].
  assign led[2] = cpu_rst_n;  // IO_SB_A2, LiteX status_led[5].
  assign led[3] = sys_blink;  // IO_SB_B2, LiteX status_led[4].
endmodule
