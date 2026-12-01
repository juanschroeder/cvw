`timescale 1ns/1ps
module gatemate_diagnostics_tb;
  logic clk25 = 0, system_clk = 0, run_sys = 1;
  logic pll_locked = 0, cpu_rst_n = 0;
  wire [3:0] led;
  fpgaDiagnosticsUlx5m dut (.clk25, .system_clk, .pll_locked, .cpu_rst_n, .led);
  always #20 clk25 = ~clk25;
  always #100 if (run_sys) system_clk = ~system_clk;
  task automatic expect_led(input logic [3:0] expected);
    if (led !== expected) $fatal(1, "LEDs %b expected %b at %t", led, expected, $time);
  endtask
  initial begin
    #1;
    if ($bits(dut.reference_heartbeat.counter) != 25 || $bits(dut.sys_count) != 22)
      $fatal(1, "unexpected counter widths");
    expect_led(4'b0000); // Exact working heartbeat starts low/OFF; others OFF.
    #499000000;
    expect_led(4'b0000);
    #1000000;
    expect_led(4'b1000); // System blink works even without lock / released reset.
    pll_locked = 1;
    #1; expect_led(4'b1010);
    cpu_rst_n = 1;
    #1; expect_led(4'b1110);
    pll_locked = 0;
    #1; expect_led(4'b1100);
    cpu_rst_n = 0;
    #1; expect_led(4'b1000); // CPU reset cannot restart the reference counter.
    #171088640;
    expect_led(4'b1001); // Reference bit 24 rises after 2^24 oscillator edges.
    #328911360;
    expect_led(4'b0001); // System counter completes its one-second period.
    run_sys = 0;
    #500000000;
    expect_led(4'b0000); // Exact working reference keeps running without sys clock.
    run_sys = 1;
    #500001000;
    expect_led(4'b1000); // System counter resumes at the actual 5 MHz rate.
    $display("PASS: exact working heartbeat, active-high lock/reset, independent 25/5 MHz counters and stopped system clock");
    $finish;
  end
  initial begin
    #2100000000;
    $fatal(1, "diagnostic simulation timeout");
  end
endmodule
