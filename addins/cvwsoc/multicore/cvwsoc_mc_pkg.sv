// SPDX-License-Identifier: Apache-2.0 WITH SHL-2.1
`include "axi/typedef.svh"
`include "ace/typedef.svh"
`include "ace/domain.svh"
package cvwsoc_mc_pkg;
  function automatic ccu_pkg::ccu_config_t ccu_config(input int unsigned NumCores,
                                                      input int unsigned CacheLineWidth,
                                                      input int unsigned UserWidth = 3);
    ccu_pkg::ccu_user_config_t cfg = '{
      numSubordinates: NumCores + 1,
      numShareableTransactions: 8,
      numDispatchSlots: 8,
      numSnoopTransactions: 4,
      numCdBufferLines: 1,
      axiAddressWidth: 32,
      axiDataWidth: 64,
      axiUserWidth: UserWidth,
      axiSubordinateIdWidth: 4,
      hasUntrackedArId: 1,
      untrackedArId: 8,
      cachelineWidth: CacheLineWidth,
      // Broadcast snoops to the CPU caches selected by the domain map.
      enableSnoopFilter:
      0,
      enableCSRs: 0,
      numRSlots: 4,
      numPortSlots: 4,
      numWritebackSlots: 2,
      numBackInvalSlots: 2,
      flopBuffers: 1,
      cutSubordinate:
      (
      1 << ccu_pkg::CutAr
      ) | (
      1 << ccu_pkg::CutAw
      ) | (
      1 << ccu_pkg::CutW
      ) | (
      1 << ccu_pkg::CutR
      ) | (
      1 << ccu_pkg::CutB
      ),
      default: '0
    };
    return ccu_pkg::ccu_build_cfg(cfg);
  endfunction
  typedef struct packed {
    logic [31:0] paddr;
    logic pwrite;
    logic [31:0] pwdata;
    logic [3:0] pstrb;
    logic psel;
    logic penable;
    logic [2:0] pprot;
  } mmio_req_t;
  typedef struct packed {
    logic [31:0] prdata;
    logic pslverr;
    logic pready;
  } mmio_resp_t;
endpackage
