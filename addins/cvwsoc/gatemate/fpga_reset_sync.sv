// Portable startup/reset release. Assertion is asynchronous; release takes
// four reference-clock edges. FPGA register initialization also holds reset
// during configuration/startup when the external reset is already inactive.
module fpga_reset_sync (
  input logic clk_i, arst_ni,
  output logic rst_ni
);
  (* ASYNC_REG = "TRUE" *) logic [3:0] release_q = '0;
  always_ff @(posedge clk_i or negedge arst_ni)
    if (!arst_ni) release_q <= '0;
    else release_q <= {release_q[2:0], 1'b1};
  assign rst_ni = release_q[3];
endmodule
