///////////////////////////////////////////
// cvwsoc_clint_apb.sv
//
// Written: David_Harris@hmc.edu 14 January 2021
// Modified:
//
// Purpose: Core-Local Interruptor
//   See FE310-G002-Manual-v19p05 for specifications
//
// Documentation: RISC-V System on Chip Design
//
// A component of the CORE-V-WALLY configurable RISC-V project.
// https://github.com/openhwgroup/cvw
//
// Copyright (C) 2021-23 Harvey Mudd College & Oklahoma State University
//
// SPDX-License-Identifier: Apache-2.0 WITH SHL-2.1
//
// Licensed under the Solderpad Hardware License v 2.1 (the “License”); you may not use this file
// except in compliance with the License, or, at your option, the Apache License version 2.0. You
// may obtain a copy of the License at
//
// https://solderpad.org/licenses/SHL-2.1/
//
// Unless required by applicable law or agreed to in writing, any work distributed under the
// License is distributed on an “AS IS” BASIS, WITHOUT WARRANTIES OR CONDITIONS OF ANY KIND,
// either express or implied. See the License for the specific language governing permissions
// and limitations under the License.
////////////////////////////////////////////////////////////////////////////////////////////////

// Derived from Wally src/uncore/clint_apb.sv. Adds per-hart MSIP and
// MTIMECMP registers, with the same shared MTIME and APB register layout.
module cvwsoc_clint_apb
  import cvw::*;
#(
  parameter cvw_t P,
  parameter int unsigned NumHarts = 1
) (
  input  logic                PCLK,
  input  logic                PRESETn,
  input  logic                PSEL,
  input  logic [        15:0] PADDR,
  input  logic [  P.AHBW-1:0] PWDATA,
  input  logic [P.AHBW/8-1:0] PSTRB,
  input  logic                PWRITE,
  input  logic                PENABLE,
  output logic [  P.AHBW-1:0] PRDATA,
  output logic                PREADY,
  output logic [        63:0] MTIME,
  output logic [NumHarts-1:0] MTimerInt,
  output logic [NumHarts-1:0] MSwInt
);
  // Register map: one software interrupt and compare register per hart.
  localparam CLINT_MSIP     = 16'h0000;
  localparam CLINT_MTIMECMP = 16'h4000;
  localparam CLINT_MTIME    = 16'hBFF8;

  logic [NumHarts-1:0][63:0] MTIMECMP;
  logic [        15:0]       entry;
  logic                      memwrite;

  assign entry    = PADDR & ~(16'(P.AHBW/8) - 1);
  assign memwrite = PWRITE & PENABLE & PSEL;
  assign PREADY   = 1'b1;

  for (genvar h = 0; h < NumHarts; h++) begin : gen_timer_irq
    assign MTimerInt[h] = MTIME >= MTIMECMP[h];
  end

  always_ff @(posedge PCLK) begin
    // Like Wally's register block, reads are registered even during reset.
    PRDATA <= '0;
    for (int b = 0; b < P.AHBW / 8; b++) begin
      for (int h = 0; h < NumHarts; h++) begin
        if (entry + b == CLINT_MSIP + h * 4) PRDATA[b*8+:8] <= {7'b0, MSwInt[h]};
        for (int k = 0; k < 8; k++) begin
          if (entry + b == CLINT_MTIMECMP + h * 8 + k) PRDATA[b*8+:8] <= MTIMECMP[h][k*8+:8];
        end
      end
      for (int k = 0; k < 8; k++) begin
        if (entry + b == CLINT_MTIME + k) PRDATA[b*8+:8] <= MTIME[k*8+:8];
      end
    end

    if (~PRESETn) begin
      MTIME    <= '0;
      MSwInt   <= '0;
      MTIMECMP <= '1;
    end else begin
      if (!(memwrite && (entry == CLINT_MTIME || (P.AHBW == 32 && entry == CLINT_MTIME + 4))))
        MTIME <= MTIME + 1;
      for (int b = 0; b < P.AHBW / 8; b++) begin
        for (int h = 0; h < NumHarts; h++) begin
          if (entry + b == CLINT_MSIP + h * 4) begin
            // Legacy single-hart MSIP writes ignore PSTRB. With two packed
            // MSIPs, the strobe selects the addressed hart's byte lane.
            if (memwrite && (NumHarts == 1 || PSTRB[b])) MSwInt[h] <= PWDATA[b*8];
          end
          for (int k = 0; k < 8; k++) begin
            if (entry + b == CLINT_MTIMECMP + h * 8 + k) begin
              if (memwrite && PSTRB[b]) MTIMECMP[h][k*8+:8] <= PWDATA[b*8+:8];
            end
          end
        end
        for (int k = 0; k < 8; k++) begin
          if (entry + b == CLINT_MTIME + k) begin
            if (memwrite && PSTRB[b]) MTIME[k*8+:8] <= PWDATA[b*8+:8];
          end
        end
      end
    end
  end
endmodule
