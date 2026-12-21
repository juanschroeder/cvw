# Multicore CVA6 integration

The existing CPU selection supports scalar CVA6DC, superscalar CVA6SPDC and
RV32W64 CVA6SPQC. cvwsoc_cpu instantiates cpu/cvwsoc_cpu_cva6mc.sv, which owns
the CPUs, coherent HPDcache/ACE links, CCU, shared coherent DMA ingress,
CPU-side CLINT and CPU/bus CDCs. cvwsoc_axi owns DDR/MMIO routing, ID conversion,
AXI cuts, atomics and the optional LLC datapath. The DDR path is acyclic:
CCU output never returns through its DMA ingress.

| Configuration | Harts | L1 line bytes | CPU / AXI MHz | LLC |
|---|---:|---:|---|---|
| DC RV64 | 2 | 64 | 60 / 100 | off |
| DC RV32W64 | 2 | 16 | 75 / 100 | off |
| QC RV32W64 | 4 | 16 | 75 / 100 | off |

Cache geometry comes from the normal derivlist/cvw_t configuration. RV32
uses an IMAC/Sv32 CPU profile. 
FPGA Linux DTs and software are maintained in Yocto.

## Build and run

```sh
make -j4 -f sim/verilator/Makefile.cvwsoc CVA6SPDC=1 run-cvwsoc-linux-fast
make -j4 -f sim/verilator/Makefile.cvwsoc CVA6SPDC=1 RV32=1 CROSS_COMPILE=riscv-none-elf- run-cvwsoc-linux-fast
make -j4 -f sim/verilator/Makefile.cvwsoc CVA6SPQC=1 RV32=1 CROSS_COMPILE=riscv-none-elf- run-cvwsoc-linux-fast
make -C fpga/generator genesys2cva6spdcsoc CROSS_COMPILE=riscv-none-elf-
make -C fpga/generator genesys2cva6spdcrv32w64soc CROSS_COMPILE=riscv-none-elf-
make -C fpga/generator genesys2cva6spqcrv32w64soc CROSS_COMPILE=riscv-none-elf-
```

Use CVA6DC=1 for scalar dual-core. Existing preload, BOOTROM=1, UART and
TRACE=sv/runtime mechanisms are shared with other native configurations.
Source preparation selects the compatible CVA6 revision and applies the same
common-IP copy patches for simulation and FPGA. Gitlinks are authoritative;
normal recursive submodule initialization supplies the dependencies.

## Ordering and DMA

Ordinary WB stores remain nonblocking. Architectural fences use HPDcache
CMO_FENCE completion and the CPU's existing flush/replay paths. The DMA
bridge uses ReadOnce for reads and ReadUnique/WriteBack for writes; explicit
CCU commit retains ownership until the modified line is committed. It rejects
exclusive accesses and ATOPs, including uncached LR/SC through that ingress.
All bridge users must obey its supported ordinary AXI INCR transaction subset.

Stable USER owner identities distinguish harts and the shared DMA ingress
without changing response-routing IDs. Existing ID adapters preserve source
identity; multiple ordinary iDMA masters can share the ingress. Both FPGA and
simulation use four outstanding downstream atomic writes for multicore,
eight for single-core. Coherence-domain and CDC resets must stay coordinated.

## Known limitations and retained regression

RV32 64-byte cache-line FPGA runs repeatedly lost the final 64-bit beat of
initialized PTE lines. Simulation has not reproduced the corruption. The
16-byte default is a workaround, not a root-cause fix. The standalone
[PTW regression](../../../tests/coherent/ptw-last-beat.md) runs unchanged on
both geometries and retains initialization verification and failure dumps.

Historical SB/FENCE evidence, PTW failures and meaningful timing/performance
results are outside production sources.