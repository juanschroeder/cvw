# Frozen GateMate VexRiscv cores

Normal builds select only `VexriscvCVWSoC_litex.v`: RV32IMA + Zicsr/Zifencei,
ilp32, M/S/U and Sv32, four-entry I/D TLBs, 4 KiB direct-mapped I/D caches,
32-bit internal and AXI buses, hardware multiply and iterative divide. It has
no RVC or FPU. The existing CVWSoC reset vector is 0x1000 and MMIO/cache windows,
interrupts and debug interface are preserved; debugReset must follow CPU reset.

This is the single-hart `VexRiscvSmpClusterGen.vexRiscvConfig` factory from
VexRiscv 625fc8437952ca00d474f0547faef72cbe68a32c and SpinalHDL
002ffd50bca59e0f8b9c74b0d00cac86d8379810, adapted with CVWSoC AXI/MMIO size,
address classification and RV32 mstatush compatibility. I-cache settings are
twoCycleRam=false, twoCycleCache=true, relaxed PC and no predictor/injector.
The retained file is copied byte-for-byte from the hardware-tested seed-3 build's
cache-lane-packed RTL. Packing changes byte-array representation only; it is
already frozen in this file and is never performed during a build.

`VexriscvCVWSoC.v` is the existing RV32IMAFDC/W64 core used by the other
platforms. It was moved here without changing its generated contents.
The unused GateMate `_4k` candidate has been removed. The two retained cores
have the same generated module name and must not be compiled together;
each platform's explicit source list selects its core.

No normal build regenerates CPU RTL. Historical generator/study sources are
in the external pre-cleanup archive, not build dependencies.

- `VexriscvCVWSoC.v` SHA256 `d99eaac5a01b01f7d4400def9ab3138531bc432b69cb1335820f5ab5fcf01f6f`
- `VexriscvCVWSoC_litex.v` SHA256 `9eae7d7d3cd22abbaf41661019ce01663d89e38bf0ed6b297366c101e94da356`
