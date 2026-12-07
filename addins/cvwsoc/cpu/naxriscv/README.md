# NaxRiscv in CVWSoC

Single-core RV32GC/Sv32 and RV64GC/Sv39 with M/S/U privilege, 32-bit physical
addresses and three 64-bit AXI4 interfaces. Both configurations have been tested
on Genesys 2 hardware. Generation output remains ignored by Git. The manually installed CPU RTL files in this directory are tracked.

## Configuration

Both variants use noncoherent Lsu2, two decode/ALU/commit lanes, a 64-entry ROB,
32 dispatch slots, 16-entry load/store queues, 16-KiB four-way instruction/data
caches and single/double-precision floating point. Upstream branch-predictor and
refill/writeback settings are retained. The reset vector is 0x1000. CVWSoC
supplies the existing interrupts and 64-bit mtime; the CPU contains no CLINT,
PLIC, debug subsystem, LLC or coherent hub.

BootROM and SRAM are executable. DDR is cached except for
0x84000000–0x840fffff, which uses the uncached data port. MMIO is uncached. The
complete fixed PMA predicates are in `CvwNaxGen.scala`; keep them consistent with
the CVWSoC memory map. PMP, Zicbom and general DMA coherency are not implemented.
Standard FENCE.I handles cached code modification in the pinned implementation.

The local RV32-only mstatush plugin registers CSR 0x310 as read-zero/write-ignored
for this little-endian configuration without H or Smdbltrp. It preserves machine
privilege checks and permits current OpenSBI startup. No upstream source patch
is needed.

| Interface | Data/address bits | Native ID bits | Outstanding reads/writes |
|---|---|---|---|
| Instruction AXI4 read | 64/32 | 0 | 1/0 |
| Cached data AXI4 | 64/32 | 2 | 2/2 |
| Uncached data AXI4 | 64/32 | 0 | 1/1 |

The wrapper zero-extends ID-less ports to two bits, adds source bits through the
existing PULP axi_mux, then uses axi_id_remap to preserve the SoC's two-bit ID
width. Access sizes, bursts, strobes and error responses are preserved. TileLink
stays inside the generated CPU. Atomics execute locally in the noncoherent L1.
Both retirement masks/PCs remain available for debug; the legacy scalar probe
selects a valid lane. Raw committed instructions and a trap-retirement pulse are
not exported. External stall does not gate the CPU or AXI channels.

## Generation

Use JDK 11, sbt, Git and Python 3. Generator dependencies are pinned:

| Dependency | Revision |
|---|---|
| NaxRiscv | 9f452d50560d02fb391bc8039f5453c54e0911af |
| SpinalHDL | c362657003fa178350d6955055867e9ab363c44a |
| rvls | db0e5acbc941e4bef416c151dc19c47574a80f3b |

From the repository root:

```sh
addins/cvwsoc/cpu/naxriscv/generate.sh --xlen 64
addins/cvwsoc/cpu/naxriscv/generate.sh --xlen 32
```

Both variants write to the ignored `generated/` directory. After reviewing the output, manually copy `NaxRiscv64.v` and `NaxRiscv32.v` into this `naxriscv/` directory when updating the tracked RTL.
CPU-internal modules use distinct `NaxCVW_` and `NaxCVW32_` prefixes. Both
variants use the shared `cvwsoc_ram_1w_1rasync.sv` and
`cvwsoc_ram_1w_1rsync.sv` modules in `addins/cvwsoc/`. These RAMs originate
from LiteX pythondata-cpu-naxriscv revision
`975694c59b37b8257a069d94d6e72be0ea7764af`; generation no longer fetches
that package. Commit the reviewed RTL copies in this directory, not the `generated/` output.

The default checkout/cache/log root is
`${XDG_CACHE_HOME:-$HOME/.cache}/cvwsoc-naxriscv/<revision>`, outside FPGA sources.
`NAX_WORK` changes that root; `NAX_SOURCE` selects an existing clean checkout;
`--output-dir` changes RTL output.
The script verifies revisions and records generation logs/RTL
hashes externally. Do not upgrade SpinalHDL independently.

## Build and firmware

```sh
make -C sim deriv
make -j4 -f sim/verilator/Makefile.cvwsoc run-cvwsoc-linux-fast NAX=1 RV32=1 BOOTROM=0 CROSS_COMPILE=riscv-none-elf-
make -C fpga/generator genesys2naxrv32soc CROSS_COMPILE=riscv-none-elf-
```

Use `RV32=0` for RV64 simulation and `genesys2naxsoc` for the RV64 FPGA target.
Simulation defaults to Yocto machines `naxriscvsoc-virt32` or `naxriscvsoc-virt`,
including their normal preload directories. Existing deploy-directory and
firmware/DTS overrides remain available. Match firmware XLEN/ABI and advertise
only supported extensions; RV32 uses ILP32D and Sv32, RV64 uses LP64D and Sv39.

BOOTROM defaults to the configuration's SPL selection. `BOOTROM=0` selects the
existing OpenSBI/stub/kernel preload path; `BOOTROM=1 SDHCI=1` selects real SD
boot. SDHCI remains an independent option. Build just the normal SPL images with
`make -f sim/verilator/Makefile.cvwsoc NAX=1 RV32=1 CROSS_COMPILE=riscv-none-elf- cvwsoc-spl`.

| Genesys 2 target | Requested CPU clock | Implemented CPU/mtime clock | SPL DTS |
|---|---|---|---|
| genesys2naxsoc | 90 MHz | 90,909,091 Hz | cvwsoc-spl-genesys2nax |
| genesys2naxrv32soc | 110 MHz | 109,090,909 Hz | cvwsoc-spl-genesys2naxrv32 |

Both SPL trees include the common SPL dtsi and use a 100-MHz peripheral clock.
Clock values reflect the existing MMCM configurations/reports; update the SPL
and OS device trees if changing the clock configuration. The FPGA Makefile uses
the ordinary synthesis/implementation/bitstream flow and separates SPL outputs
by boardconfig. Required RTL must be generated before building the selected CPU.
