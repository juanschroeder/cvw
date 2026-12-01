`timescale 1ns/1ps
`include "axi/typedef.svh"

// Drive the real CPU-side AXI fabric, CLINT and local AHB bridge with directed traffic.
module gatemate_clint_tb;
  import axi_pkg::*;

  typedef logic [31:0] word_t;
  typedef logic [1:0] id_t;
  typedef logic [3:0] strb_t;
  typedef logic user_t;
  `AXI_TYPEDEF_ALL(bus, word_t, id_t, word_t, strb_t, user_t)

  localparam word_t MSIP = 32'h02000000, CMP = 32'h02004000, TIME = 32'h0200bff8;
  bit clk25 = 0, resetn = 0;
  always #20 clk25 = ~clk25;
  bus_req_t req = '0;
  bus_resp_t resp;
  wire mtip, msip, meip;
  logic eth_irq = 0;

  // The simulation elaborator exposes these signals at the VexRiscv
  // AXI boundary so the same integrated CLINT can be driven with adversarial
  // AXI traffic. The normal regression uses the unmodified CPU connection.
  fpgaTopUlx5mSoC dut (
    .clk25, .resetn, .UARTSin(1'b1), .rgmii_clocks_rx(1'b0),
    .rgmii_rx_ctl(1'b0), .rgmii_rx_data(4'b0),
    .\cpu.wally_req (req), .\cpu.wally_resp (resp), .\cpu.mtip (mtip), .\cpu.msip (msip), .eth_irq(eth_irq), .meip(meip)
  );
  wire clk = dut.system_clk;

  localparam word_t SRAM_TEST = 32'h00020400;
  word_t expected_payload [16];
  bit check_payload, check_ahb;
  int ahb_reads;
  always @(posedge clk)
    if (check_ahb && dut.\ahb.HTRANS [1] && !dut.\ahb.HWRITE && dut.\ahb.HREADY ) begin
      if (ahb_reads < 16) begin
        if (dut.\ahb.HADDR != SRAM_TEST + 4*ahb_reads || dut.\ahb.HSIZE != 3'd2)
          $fatal(1, "wrong AHB address/size at burst beat %0d", ahb_reads);
      end else if (ahb_reads != 16 || dut.\ahb.HADDR != SRAM_TEST+5 || dut.\ahb.HSIZE != 3'd0)
        $fatal(1, "wrong AHB address/size for queued narrow read");
      ahb_reads++;
    end

  task automatic write_axi(word_t addr, id_t id, word_t data, strb_t mask,
                           int size, int len, bit w_first, bit lock, atop_t atop,
                           resp_t expected);
    int cycle = 0, beats = 0;
    bit aw_done = 0;
    @(negedge clk);
    req.aw = '{id:id, addr:addr, size:3'(size), len:8'(len), burst:BURST_INCR,
               cache:4'b1111, lock:lock, atop:atop, default:'0};
    // In either order, each channel holds VALID until its independent handshake.
    while (!aw_done || beats <= len) begin
      req.aw_valid = !aw_done && (cycle >= (w_first ? 4 : 0));
      req.w_valid = (beats <= len) && (cycle >= (w_first ? 0 : 4));
      req.w = '{data:data, strb:mask, last:beats == len, user:'0};
      @(posedge clk);
      if (req.aw_valid && resp.aw_ready) aw_done = 1;
      if (req.w_valid && resp.w_ready) beats++;
      if (resp.b_valid) $fatal(1, "B arrived before all W beats");
      cycle++;
      @(negedge clk);
    end
    req.aw_valid = 0;
    req.w_valid = 0;
    do @(posedge clk); while (!resp.b_valid);
    repeat (3) begin
      if (!resp.b_valid || resp.b.id != id || resp.b.resp != expected)
        $fatal(1, "wrong/unstable B for %h: %p", addr, resp.b);
      @(posedge clk);
    end
    @(negedge clk); req.b_ready = 1;
    @(posedge clk);
    @(negedge clk); req.b_ready = 0;
  endtask

  task automatic receive_r(id_t id, int len, resp_t expected, output word_t data);
    for (int beat = 0; beat <= len; beat++) begin
      do @(posedge clk); while (!resp.r_valid);
      data = resp.r.data;
      if (check_payload && data != expected_payload[beat])
        $fatal(1, "wrong local read data at beat %0d: %h", beat, data);
      repeat (2) begin
        if (!resp.r_valid || resp.r.id != id || resp.r.resp != expected ||
            resp.r.last != (beat == len) || resp.r.data != data)
          $fatal(1, "wrong/unstable R beat %0d/%0d: %p", beat, len, resp.r);
        @(posedge clk);
      end
      @(negedge clk); req.r_ready = 1;
      @(posedge clk);
      @(negedge clk); req.r_ready = 0;
    end
  endtask

  task automatic send_ar(word_t addr, id_t id, int size, int len, bit lock);
    @(negedge clk);
    req.ar = '{id:id, addr:addr, size:3'(size), len:8'(len), burst:BURST_INCR,
               cache:4'b1111, lock:lock, default:'0};
    req.ar_valid = 1;
    do @(posedge clk); while (!resp.ar_ready);
    @(negedge clk); req.ar_valid = 0;
  endtask

  task automatic read_axi(word_t addr, id_t id, int size, int len, bit lock,
                          resp_t expected, output word_t data);
    send_ar(addr, id, size, len, lock);
    receive_r(id, len, expected, data);
  endtask

  task automatic expect_word(word_t addr, id_t id, word_t expected);
    word_t got;
    read_axi(addr, id, 2, 0, 0, RESP_OKAY, got);
    if (got != expected) $fatal(1, "CLINT %h: expected %h got %h", addr, expected, got);
  endtask

  initial begin
    word_t first_time, second_time, discarded;
    repeat (4) @(negedge clk25);
    resetn = 1;
    wait (dut.rst_n);

    write_axi(MSIP, 2, 1, '1, 2, 0, 0, 0, '0, RESP_OKAY); // AW before W
    expect_word(MSIP, 3, 1);
    if (!msip) $fatal(1, "MSIP did not assert");
    write_axi(MSIP, 3, 0, 4'b0001, 0, 0, 1, 0, '0, RESP_OKAY); // W before AW
    expect_word(MSIP, 2, 0);
    if (msip) $fatal(1, "MSIP did not clear");

    read_axi(TIME, 2, 2, 0, 0, RESP_OKAY, first_time);
    read_axi(TIME, 3, 2, 0, 0, RESP_OKAY, second_time);
    if (second_time <= first_time) $fatal(1, "mtime did not advance");
    write_axi(CMP+4, 2, 0, '1, 2, 0, 1, 0, '0, RESP_OKAY);
    write_axi(CMP, 3, 1, '1, 2, 0, 0, 0, '0, RESP_OKAY);
    if (!mtip) $fatal(1, "MTIP did not assert");
    write_axi(CMP+4, 3, '1, '1, 2, 0, 0, 0, '0, RESP_OKAY);
    if (mtip) $fatal(1, "MTIP did not clear");

    // Narrow accesses retain the address's lane and the original WSTRB.
    write_axi(CMP+1, 2, 32'h0000ab00, 4'b0010, 0, 0, 1, 0, '0, RESP_OKAY);
    read_axi(CMP+2, 3, 1, 0, 0, RESP_OKAY, discarded);
    if (discarded != 32'h0000ab01) $fatal(1, "narrow access changed unaffected lanes");

    // I-bus refill (ID 0) and a synthetic write burst must drain all beats.
    read_axi(MSIP, 0, 2, 15, 0, RESP_SLVERR, discarded);
    write_axi(CMP, 2, '1, '1, 2, 3, 1, 0, '0, RESP_SLVERR);
    read_axi(CMP, 3, 2, 0, 1, RESP_SLVERR, discarded);
    write_axi(CMP, 3, '1, '1, 2, 0, 0, 1, '0, RESP_SLVERR);
    read_axi(CMP, 2, 3, 0, 0, RESP_SLVERR, discarded);
    write_axi(CMP, 3, '1, '1, 3, 0, 0, 0, '0, RESP_SLVERR);
    write_axi(CMP, 2, '1, '1, 2, 0, 1, 0, ATOP_ATOMICSWAP, RESP_SLVERR);
    receive_r(2, 0, RESP_SLVERR, discarded);
    expect_word(CMP, 2, 32'h0000ab01);
    expect_word(CMP+4, 3, '1);
    expect_word(MSIP, 2, 0);

    $display("PASS: CLINT AW/W ordering, B/R backpressure, IDs, strobes, mtime, MTIP and MSIP");
    $display("PASS: rejected 16-beat refill, write burst, exclusives, oversized transfers and ATOP");

    // The I-bus issues 16-beat reads. Follow one with a different ID and
    // size while holding its responses, so ordering and SIZE are observable.
    write_axi(SRAM_TEST, 2, 32'h11223344, '1, 2, 15, 1, 0, '0, RESP_OKAY);
    write_axi(SRAM_TEST+5, 3, 32'h0000aa00, 4'b0010, 0, 0, 0, 0, '0, RESP_OKAY);
    foreach (expected_payload[i]) expected_payload[i] = 32'h11223344;
    expected_payload[1] = 32'h1122aa44;
    check_payload = 1;
    check_ahb = 1;
    send_ar(SRAM_TEST, 0, 2, 15, 0);
    fork
      send_ar(SRAM_TEST+5, 2, 0, 0, 0);
      receive_r(0, 15, RESP_OKAY, discarded);
    join
    expected_payload[0] = 32'h1122aa44;
    receive_r(2, 0, RESP_OKAY, discarded);
    if (ahb_reads != 17) $fatal(1, "expected 17 AHB reads, observed %0d", ahb_reads);
    $display("PASS: local AHB bursts, AW/W ordering, strobes, queued ARs, ID/RLAST and backpressure");
    check_ahb = 0;
    check_payload = 0;
    write_axi(32'h0c00003c, 2, 1, '1, 2, 0, 0, 0, '0, RESP_OKAY);
    write_axi(32'h0c002000, 2, 32'h8000, '1, 2, 0, 1, 0, '0, RESP_OKAY);
    write_axi(32'h0c200000, 2, 0, '1, 2, 0, 0, 0, '0, RESP_OKAY);
    @(negedge clk); eth_irq = 1;
    repeat (12) @(negedge clk);
    if (!meip) $fatal(1, "Ethernet interrupt did not reach PLIC machine context");
    expect_word(32'h0c200004, 2, 15);
    eth_irq = 0;
    repeat (12) @(negedge clk);
    write_axi(32'h0c200004, 2, 15, '1, 2, 0, 1, 0, '0, RESP_OKAY);
    repeat (12) @(negedge clk);
    if (meip) $fatal(1, "PLIC interrupt did not clear after completion");
    $display("PASS: Ethernet IRQ route, PLIC priority/enable/claim/completion");
    $finish;
  end

  initial begin
    #2000000;
    $fatal(1, "CLINT protocol test timed out");
  end
endmodule
