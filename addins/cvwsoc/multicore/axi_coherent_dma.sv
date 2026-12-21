// SPDX-License-Identifier: Apache-2.0 WITH SHL-2.1
// Ordinary AXI DMA masters cannot snoop CPU caches. This bridge converts reads
// to ACE ReadOnce, allowing the CCU to supply dirty CPU data. For writes it
// acquires a line with ReadUnique, merges the enabled bytes in a transient
// buffer, then writes the line back. It does not keep a persistent DMA cache.
//
// Ownership must remain held until WriteBack completes, otherwise a CPU could
// observe or modify the line between acquisition and the DMA write. The CCU's
// explicit commit sideband retains that ownership independently of RACK/WACK.
// Exclusive accesses (including uncached LR/SC) and AXI ATOPs are rejected.
// Recovery from a persistent writeback error requires retrying the retained
// data or resetting the complete coherence domain, not only this bridge.
module axi_coherent_dma #(
  parameter int unsigned AddrWidth = 32,
  parameter int unsigned DataWidth = 64,
  parameter int unsigned IdWidth = 4,
  parameter int unsigned LineBytes = 16,
  parameter int unsigned WritebackRetries = 2,
  parameter type axi_req_t = logic,
  parameter type axi_resp_t = logic,
  parameter type ace_req_t = logic,
  parameter type ace_resp_t = logic
) (
  input logic clk_i,
  input logic rst_ni,
  input axi_req_t axi_i,
  output axi_resp_t axi_o,
  output ace_req_t ace_o,
  input ace_resp_t ace_i,
  output logic rack_o,
  output logic wack_o,
  output logic commit_o,
  // Persistent writeback failure holds ownership and data; retry_i retries the
  // retained full line. A local reset is NOT a safe way to recover dirty data.
  output logic fault_o,
  output logic busy_o,
  input logic retry_i
);
  axi_req_t queued_req, clean_req;
  axi_resp_t queued_rsp, clean_rsp;
  type (axi_i.w) queued_w;
  logic queued_valid, queued_ready;
  logic [8:0] buffered_w;
  logic push_w, pop_w;
  // Reuse cvwSoC's RAM-based stream FIFO: the pinned PULP FIFO resets its
  // payload array and measured at 19k FFs for a 256-beat write burst.
  axis_fifo #(
    .DEPTH       (256),
    .DATA_WIDTH  ($bits(axi_i.w)),
    .KEEP_ENABLE (0),
    .KEEP_WIDTH  (1),
    .LAST_ENABLE (0),
    .ID_ENABLE   (0),
    .DEST_ENABLE (0),
    .USER_ENABLE (0),
    .RAM_PIPELINE(1)
  ) w_fifo (
    .clk                (clk_i),
    .rst                (!rst_ni),
    .s_axis_tdata       (axi_i.w),
    .s_axis_tkeep       (1'b1),
    .s_axis_tvalid      (axi_i.w_valid && rst_ni),
    .s_axis_tready      (queued_ready),
    .s_axis_tlast       (1'b1),
    .s_axis_tid         (8'b0),
    .s_axis_tdest       (8'b0),
    .s_axis_tuser       (1'b0),
    .m_axis_tdata       (queued_w),
    .m_axis_tvalid      (queued_valid),
    .m_axis_tready      (queued_rsp.w_ready),
    .m_axis_tkeep       (),
    .m_axis_tlast       (),
    .m_axis_tid         (),
    .m_axis_tdest       (),
    .m_axis_tuser       (),
    .pause_req          (1'b0),
    .pause_ack          (),
    .status_depth       (),
    .status_depth_commit(),
    .status_overflow    (),
    .status_bad_frame   (),
    .status_good_frame  ()
  );
  assign push_w = axi_i.w_valid && queued_ready && rst_ni;
  assign pop_w  = queued_valid && queued_rsp.w_ready;
  counter #(
    .WIDTH(9)
  ) occupancy (
    .clk_i,
    .rst_ni,
    .clear_i   (1'b0),
    .en_i      (push_w ^ pop_w),
    .load_i    (1'b0),
    .down_i    (pop_w),
    .d_i       (9'b0),
    .q_o       (buffered_w),
    .overflow_o()
  );
  always_comb begin
    queued_req = axi_i;
    queued_req.w = queued_w;
    queued_req.w_valid = queued_valid;
    axi_o = queued_rsp;
    axi_o.w_ready = queued_ready && rst_ni;
  end
  axi_atop_filter #(
    .AxiIdWidth     (IdWidth),
    .AxiMaxWriteTxns(1),
    .axi_req_t      (axi_req_t),
    .axi_resp_t     (axi_resp_t)
  ) reject_atomics (
    .clk_i,
    .rst_ni,
    .slv_req_i (queued_req),
    .slv_resp_o(queued_rsp),
    .mst_req_o (clean_req),
    .mst_resp_i(clean_rsp)
  );
  axi_coherent_dma_engine #(
    .AddrWidth       (AddrWidth),
    .DataWidth       (DataWidth),
    .IdWidth         (IdWidth),
    .LineBytes       (LineBytes),
    .WritebackRetries(WritebackRetries),
    .axi_req_t       (axi_req_t),
    .axi_resp_t      (axi_resp_t),
    .ace_req_t       (ace_req_t),
    .ace_resp_t      (ace_resp_t)
  ) engine (
    .clk_i,
    .rst_ni,
    .buffered_w_i(buffered_w),
    .axi_i       (clean_req),
    .axi_o       (clean_rsp),
    .ace_o,
    .ace_i,
    .rack_o,
    .wack_o,
    .commit_o,
    .fault_o,
    .busy_o,
    .retry_i
  );
endmodule

module axi_coherent_dma_engine #(
  parameter int unsigned AddrWidth = 32,
  parameter int unsigned DataWidth = 64,
  parameter int unsigned IdWidth = 4,
  parameter int unsigned LineBytes = 16,
  parameter int unsigned WritebackRetries = 2,
  parameter type axi_req_t = logic,
  parameter type axi_resp_t = logic,
  parameter type ace_req_t = logic,
  parameter type ace_resp_t = logic
) (
  input logic clk_i,
  input logic rst_ni,
  input logic [8:0] buffered_w_i,
  input axi_req_t axi_i,
  output axi_resp_t axi_o,
  output ace_req_t ace_o,
  input ace_resp_t ace_i,
  output logic rack_o,
  output logic wack_o,
  output logic commit_o,
  output logic fault_o,
  output logic busy_o,
  input logic retry_i
);
  localparam int BusBytes = DataWidth / 8;
  localparam int LineBeats = LineBytes / BusBytes;
  localparam int OffsetBits = $clog2(LineBytes);
  localparam int BusBits = $clog2(BusBytes);
  localparam int BeatBits = LineBeats > 1 ? $clog2(LineBeats) : 1;
  typedef logic [AddrWidth-1:0] addr_t;
  typedef enum logic [3:0] {
    IDLE,
    ACQUIRE,
    LINE_R,
    READ_ACK,
    READ_OUT,
    MERGE,
    WRITEBACK,
    WRITE_B,
    WRITE_ACK,
    DRAIN,
    B_OUT,
    READ_ERROR,
    FAULT
  } state_t;
  state_t state;
  type (axi_i.aw) aw;
  type (axi_i.ar) ar;
  type (axi_i.w) wd;
  logic aw_full, w_full, is_write, prefer_read;
  logic [DataWidth-1:0] line_data[LineBeats];
  addr_t address, line_address;
  logic [8:0] beat_count;
  logic [BeatBits-1:0] line_beat;
  logic [1:0] response, line_error;
  logic line_dirty, aw_sent, w_done, finish_write, abort_write;
  int unsigned retries;
  logic choose_read, write_available;
  logic [BusBytes-1:0] legal_lanes;
  addr_t next_address;
  logic last_axi_beat, same_line;
  logic [BeatBits-1:0] word_index;

  function automatic addr_t increment(input addr_t a, input logic [2:0] size);
    // AXI INCR: first address may be unaligned, subsequent addresses are aligned.
    return addr_t'(axi_pkg::aligned_addr(a, size) + (128'd1 << size));
  endfunction
  function automatic logic valid_header(input addr_t a, input logic [7:0] len,
                                        input logic [2:0] size, input logic [1:0] burst,
                                        input logic lock);
    // Only the 4 KiB offset matters. AxLEN+1 is at most 256 and AxSIZE
    // at most 7, so 16 bits represent every intermediate without overflow.
    // Avoid a full-address carry chain on the header admission path.
    logic [15:0] end_offset;
    end_offset = (16'(a[11:0]) >> size << size) + ((16'(len) + 1) << size);
    return burst == axi_pkg::BURST_INCR && size <= BusBits && !lock && end_offset <= 16'd4096;
  endfunction
  always_comb begin
    legal_lanes = '0;
    for (int j = 0; j < BusBytes; j++)
    legal_lanes[j]=(j>=int'(address%BusBytes)) &&
        (j<int'((address%BusBytes)>> (is_write?aw.size:ar.size) << (is_write?aw.size:ar.size))+
         (1<<(is_write?aw.size:ar.size)));
  end
  assign next_address = increment(address, is_write ? aw.size : ar.size);
  assign last_axi_beat = beat_count == 9'(is_write ? aw.len : ar.len);
  assign same_line = (next_address >> OffsetBits) == (line_address >> OffsetBits);
  assign word_index = BeatBits'((address % LineBytes) / BusBytes);
  assign write_available = aw_full && (buffered_w_i + 9'(w_full) >= 9'(aw.len) + 1);
  assign choose_read=state==IDLE && !write_available && axi_i.ar_valid &&
    (aw_full || !axi_i.aw_valid || prefer_read);

  always_comb begin
    axi_o = '0;
    ace_o = '0;
    commit_o = state == READ_ACK || state == WRITE_ACK;
    fault_o = state == FAULT;
    busy_o = state != IDLE || aw_full;
    axi_o.aw_ready = state == IDLE && !aw_full && !choose_read;
    axi_o.ar_ready = choose_read;
    axi_o.w_ready = !w_full && (state == IDLE || state == MERGE || state == DRAIN);
    ace_o.ar.addr = line_address;
    ace_o.ar.id = is_write ? aw.id : ar.id;
    ace_o.ar.len = 8'(LineBeats - 1);
    ace_o.ar.size = 3'(BusBits);
    ace_o.ar.burst = axi_pkg::BURST_INCR;
    ace_o.ar.cache = axi_pkg::CACHE_MODIFIABLE;
    ace_o.ar.domain = ace_pkg::InnerShareable;
    ace_o.ar.snoop = is_write ? ace_pkg::ReadUnique : ace_pkg::ReadOnce;
    ace_o.ar.prot = is_write ? aw.prot : ar.prot;
    // Keep the initiating AXI USER on every coherent line operation. Compact
    // requester identities must survive ID remapping and the
    // ReadUnique/WriteBack sequence so ordinary DMA writes invalidate the
    // appropriate downstream reservations. This bridge does not carry LR/SC.
    // The pinned CCU also attributes generated dirty writebacks to AR.USER.
    ace_o.ar.user = is_write ? aw.user : ar.user;
    ace_o.ar_valid = state == ACQUIRE;
    ace_o.r_ready = state == LINE_R;
    ace_o.aw.addr = line_address;
    ace_o.aw.id = aw.id;
    ace_o.aw.len = 8'(LineBeats - 1);
    ace_o.aw.size = 3'(BusBits);
    ace_o.aw.burst = axi_pkg::BURST_INCR;
    ace_o.aw.cache = axi_pkg::CACHE_MODIFIABLE;
    ace_o.aw.domain = ace_pkg::InnerShareable;
    ace_o.aw.snoop = ace_pkg::WriteBack;
    ace_o.aw.prot = aw.prot;
    ace_o.aw.user = aw.user;
    ace_o.aw_valid = state == WRITEBACK && !aw_sent;
    ace_o.w_valid = state == WRITEBACK && !w_done;
    ace_o.w.data = line_data[line_beat];
    ace_o.w.strb = '1;
    ace_o.w.last = line_beat == BeatBits'(LineBeats - 1);
    ace_o.w.user = aw.user;
    ace_o.b_ready = state == WRITE_B;
    axi_o.r_valid = state == READ_OUT || state == READ_ERROR;
    axi_o.r.id = ar.id;
    axi_o.r.resp = state == READ_ERROR ? axi_pkg::RESP_DECERR : line_error;
    axi_o.r.last = last_axi_beat;
    axi_o.r.user = ar.user;
    for (int j = 0; j < BusBytes; j++)
    if (legal_lanes[j] && state == READ_OUT) axi_o.r.data[j*8+:8] = line_data[word_index][j*8+:8];
    axi_o.b_valid = state == B_OUT;
    axi_o.b.id = aw.id;
    axi_o.b.resp = response;
    axi_o.b.user = aw.user;
  end
  always_ff @(posedge clk_i or negedge rst_ni) begin
    if (!rst_ni) begin
      rack_o <= 0;
      wack_o <= 0;
      state <= IDLE;
      aw <= '0;
      ar <= '0;
      wd <= '0;
      aw_full <= 0;
      w_full <= 0;
      is_write <= 0;
      prefer_read <= 0;
      address <= 0;
      line_address <= 0;
      beat_count <= 0;
      line_beat <= 0;
      response <= 0;
      line_error <= 0;
      line_dirty <= 0;
      aw_sent <= 0;
      w_done <= 0;
      finish_write <= 0;
      abort_write <= 0;
      retries <= 0;
      for (int k = 0; k < LineBeats; k++) line_data[k] <= 0;
    end else begin
      rack_o <= ace_i.r_valid && ace_o.r_ready && ace_i.r.last;
      wack_o <= ace_i.b_valid && ace_o.b_ready;
      if (axi_i.w_valid && axi_o.w_ready) begin
        wd <= axi_i.w;
        w_full <= 1;
      end
      case (state)
        IDLE: begin
          if (axi_i.aw_valid && axi_o.aw_ready) begin
            aw <= axi_i.aw;
            aw_full <= 1;
          end
          if (write_available) begin
            is_write <= 1;
            address <= aw.addr;
            line_address <= aw.addr >> OffsetBits << OffsetBits;
            beat_count <= 0;
            response <= 0;
            abort_write <= 0;
            finish_write <= 0;
            prefer_read <= 1;
            state <= valid_header(aw.addr, aw.len, aw.size, aw.burst, aw.lock) ? ACQUIRE : DRAIN;
            if (!valid_header(aw.addr, aw.len, aw.size, aw.burst, aw.lock))
              response <= axi_pkg::RESP_DECERR;
          end else if (choose_read) begin
            ar <= axi_i.ar;
            is_write <= 0;
            address <= axi_i.ar.addr;
            line_address <= axi_i.ar.addr >> OffsetBits << OffsetBits;
            beat_count <= 0;
            prefer_read <= 0;
            state <= valid_header(
              axi_i.ar.addr, axi_i.ar.len, axi_i.ar.size, axi_i.ar.burst, axi_i.ar.lock
            ) ? ACQUIRE : READ_ERROR;
          end
        end
        ACQUIRE:
        if (ace_i.ar_ready) begin
          line_beat <= 0;
          line_error <= 0;
          line_dirty <= 0;
          state <= LINE_R;
        end
        LINE_R:
        if (ace_i.r_valid) begin
          line_data[line_beat] <= ace_i.r.data;
          if (ace_i.r.resp[1]) line_error <= ace_i.r.resp[1:0];
          line_dirty <= line_dirty || ace_i.r.resp[2];
          if (ace_i.r.last) begin
            if (is_write) begin
              if ((line_error != 0 || ace_i.r.resp[1]) && (line_dirty || ace_i.r.resp[2]))
                state <= FAULT;
              else if (line_error != 0 || ace_i.r.resp[1]) begin
                response <= line_error != 0 ? line_error : ace_i.r.resp[1:0];
                abort_write <= 1;
                state <= WRITE_ACK;
              end else state <= MERGE;
            end else state <= READ_ACK;
          end else line_beat <= line_beat + 1'b1;
        end
        READ_ACK: state <= READ_OUT;
        READ_OUT:
        if (axi_i.r_ready) begin
          if (last_axi_beat) state <= IDLE;
          else begin
            beat_count <= beat_count + 1'b1;
            address <= next_address;
            if (!same_line) begin
              line_address <= next_address >> OffsetBits << OffsetBits;
              state <= ACQUIRE;
            end
          end
        end
        READ_ERROR:
        if (axi_i.r_ready) begin
          if (last_axi_beat) state <= IDLE;
          else beat_count <= beat_count + 1'b1;
        end
        MERGE:
        if (w_full) begin
          for (int j = 0; j < BusBytes; j++)
          if (wd.strb[j] && legal_lanes[j]) line_data[word_index][j*8+:8] <= wd.data[j*8+:8];
          if ((wd.strb & ~legal_lanes) != 0 || wd.last != last_axi_beat)
            response <= axi_pkg::RESP_SLVERR;
          w_full <= 0;
          if (last_axi_beat || !same_line) begin
            finish_write <= last_axi_beat;
            state <= WRITEBACK;
            line_beat <= 0;
            aw_sent <= 0;
            w_done <= 0;
            retries <= 0;
          end else begin
            beat_count <= beat_count + 1'b1;
            address <= next_address;
          end
        end
        WRITEBACK: begin
          if (ace_o.aw_valid && ace_i.aw_ready) aw_sent <= 1;
          if (ace_o.w_valid && ace_i.w_ready) begin
            if (ace_o.w.last) w_done <= 1;
            else line_beat <= line_beat + 1'b1;
          end
          if((aw_sent || (ace_o.aw_valid && ace_i.aw_ready)) &&
             (w_done || (ace_o.w_valid && ace_i.w_ready && ace_o.w.last)))
            state <= WRITE_B;
        end
        WRITE_B:
        if (ace_i.b_valid) begin
          if (ace_i.b.resp[1]) begin
            response <= ace_i.b.resp;
            if (retries < WritebackRetries) begin
              retries <= retries + 1;
              aw_sent <= 0;
              w_done <= 0;
              line_beat <= 0;
              state <= WRITEBACK;
            end else state <= FAULT;
          end else state <= WRITE_ACK;
        end
        WRITE_ACK: begin
          if (abort_write) state <= DRAIN;
          else if (finish_write) state <= B_OUT;
          else begin
            beat_count <= beat_count + 1'b1;
            address <= next_address;
            line_address <= next_address >> OffsetBits << OffsetBits;
            state <= ACQUIRE;
          end
        end
        DRAIN:
        if (w_full) begin
          w_full <= 0;
          if (last_axi_beat) state <= B_OUT;
          else beat_count <= beat_count + 1'b1;
        end
        B_OUT:
        if (axi_i.b_ready) begin
          aw_full <= 0;
          state   <= IDLE;
        end
        FAULT:
        if (retry_i && line_error == 0) begin
          retries <= 0;
          aw_sent <= 0;
          w_done <= 0;
          line_beat <= 0;
          state <= WRITEBACK;
        end
        default:  state <= IDLE;
      endcase
    end
  end
  // pragma translate_off
  initial begin
    assert (AddrWidth >= 12 && DataWidth >= 8 && (DataWidth & (DataWidth - 1)) == 0);
    assert (LineBytes >= BusBytes && (LineBytes & (LineBytes - 1)) == 0 && LineBeats <= 256);
    assert ($bits(axi_i.aw.id) == IdWidth && $bits(ace_o.aw.id) == IdWidth);
  end
  assert property (@(posedge clk_i) disable iff(!rst_ni)
    ace_o.aw_valid && !ace_i.aw_ready |=> ace_o.aw_valid && $stable(
    ace_o.aw
  ));
  assert property (@(posedge clk_i) disable iff(!rst_ni)
    ace_o.w_valid && !ace_i.w_ready |=> ace_o.w_valid && $stable(
    ace_o.w
  ));
  // pragma translate_on
endmodule
