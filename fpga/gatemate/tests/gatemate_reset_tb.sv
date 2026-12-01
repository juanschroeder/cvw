`timescale 1ns/1ps
module gatemate_reset_tb;
  reg clk = 0;
  reg arst_n = 1;
  wire rst_n;
  fpga_reset_sync dut (.clk_i(clk), .arst_ni(arst_n), .rst_ni(rst_n));
  always #20 clk = ~clk;
  task release_check;
    repeat (3) begin
      @(posedge clk); #1;
      if (rst_n !== 0) $fatal(1, "reset released early");
    end
    @(posedge clk); #1;
    if (rst_n !== 1) $fatal(1, "reset failed to release after four edges");
  endtask
  initial begin
    #1;
    if (rst_n !== 0) $fatal(1, "startup without external reset is unsafe");
    release_check();
    // Assert off-edge: reset must assert without waiting for a clock.
    #7 arst_n = 0;
    #1;
    if (rst_n !== 0) $fatal(1, "reset assertion is not asynchronous");
    #5 arst_n = 1;
    release_check();
    $display("PASS: startup, asynchronous assertion, synchronous release");
    $finish;
  end
endmodule
