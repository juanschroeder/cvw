// Standalone ULX5M-GS v005 test. Matches target_soc.py's direct hb[24]
// heartbeat drive: the active-low LED starts ON, other seven LEDs stay OFF.
module gatemate_blink (
  input logic clk25,
  output wire [7:0] status_led
);
  logic [24:0] counter = '0;
  always_ff @(posedge clk25)
    counter <= counter + 25'd1;

  // 25 MHz / 2^25 = 0.745 Hz: 0.671 s ON, 0.671 s OFF.
  // Bit 24 is itself a configuration-initialized output register.
  assign status_led = {counter[24], 7'b1111111};
endmodule
