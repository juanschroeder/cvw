#!/usr/bin/env bash
set -euo pipefail
script_dir=$(cd -- "$(dirname -- "${BASH_SOURCE[0]}")" && pwd)
revision=9f452d50560d02fb391bc8039f5453c54e0911af
spinal_revision=c362657003fa178350d6955055867e9ab363c44a
rvls_revision=db0e5acbc941e4bef416c151dc19c47574a80f3b
work_dir=${NAX_WORK:-${XDG_CACHE_HOME:-$HOME/.cache}/cvwsoc-naxriscv/$revision}
source_dir=${NAX_SOURCE:-$work_dir/upstream}
xlen=64
output_dir=$script_dir/generated
while [[ $# -gt 0 ]]; do
    case "$1" in
        --xlen) xlen=${2:?Missing XLEN}; shift 2 ;;
        --output-dir) output_dir=${2:?Missing output directory}; shift 2 ;;
        --help) echo "Usage: $0 [--xlen 32|64] [--output-dir DIR] (NAX_SOURCE/NAX_WORK select external scratch)"; exit 0 ;;
        *) echo "Unknown option: $1" >&2; exit 2 ;;
    esac
done
[[ $xlen == 32 || $xlen == 64 ]] || { echo "XLEN must be 32 or 64" >&2; exit 2; }
mkdir -p "$work_dir" "$output_dir"
work_dir=$(cd "$work_dir" && pwd)
output_dir=$(cd "$output_dir" && pwd)
if [[ ! -e $source_dir/.git ]]; then
    git clone --no-checkout https://github.com/SpinalHDL/NaxRiscv.git "$source_dir"
    git -C "$source_dir" checkout --detach "$revision"
fi
source_dir=$(cd "$source_dir" && pwd)
[[ $(git -C "$source_dir" rev-parse HEAD) == "$revision" ]] || { echo "Wrong Nax revision" >&2; exit 1; }
# Only missing dependencies are initialized; generation with ready pins is offline.
for dependency in SpinalHDL rvls; do
    if [[ ! -e $source_dir/ext/$dependency/.git ]]; then
        git -C "$source_dir" submodule update --init "ext/$dependency"
    fi
done
[[ $(git -C "$source_dir/ext/SpinalHDL" rev-parse HEAD) == "$spinal_revision" ]]
[[ $(git -C "$source_dir/ext/rvls" rev-parse HEAD) == "$rvls_revision" ]]
for checkout in "$source_dir" "$source_dir/ext/SpinalHDL" "$source_dir/ext/rvls"; do
    [[ -z $(git -C "$checkout" status --porcelain --untracked-files=no) ]] || { echo "Dirty upstream: $checkout" >&2; exit 1; }
done
# Paths are passed as Scala string literals to sbt, not as shell source.
for path in "$script_dir" "$output_dir"; do
    [[ $path != *'"'* && $path != *'\'* && $path != *$'\n'* ]] || exit 2
done
commands=("set Compile / unmanagedSources += file(\"$script_dir/CvwNaxGen.scala\")"
          "runMain cvwsoc.naxriscv.CvwNaxGen $output_dir $xlen")
cd "$source_dir"
sbt "${commands[@]}" 2>&1 | tee "$work_dir/generation.log"
# Namespace CPU-internal modules and bind both variants to the shared RAMs.
python3 - "$output_dir" "$xlen" <<'PYTHON'
import re
import sys
from pathlib import Path
output = Path(sys.argv[1])
xlen = sys.argv[2]
top = "NaxRiscv" + xlen
prefix = "NaxCVW_" if xlen == "64" else "NaxCVW32_"
file = output / (top + ".v")
rtl = file.read_text()
modules = set(re.findall(r"^module\s+(\w+)", rtl, re.M))
modules.discard(top)
pattern = r"\b(?:" + "|".join(sorted(modules)) + r")\b"
rtl = re.sub(pattern, lambda match: prefix + match.group(0), rtl)
rtl = re.sub(r"\bRam_1w_1ra\b", "cvwsoc_ram_1w_1rasync", rtl)
rtl = re.sub(r"\bRam_1w_1rs\b", "cvwsoc_ram_1w_1rsync", rtl)
file.write_text(rtl)
PYTHON
sha256sum "$output_dir/NaxRiscv$xlen.v" > "$work_dir/rtl-$xlen-sha256.txt"
echo "RTL: $output_dir; logs and hashes: $work_dir"
