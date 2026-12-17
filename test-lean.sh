#!/usr/bin/env bash
# Translate the RMSNorm fixtures to Lean and build the Lean package, which evaluates them.
# Needs Zig 0.17.1 and Lean 4.32.2 on PATH. Generated files go to lean/Gen (not committed).
set -euo pipefail
dir=$(cd -P "$(dirname "$0")" && pwd)
work=$(mktemp -d)
trap 'rm -rf "$work"' EXIT
zig build-exe "$dir/extract.zig" -O Debug -femit-bin="$work/llvmlean-extract"

gen=$dir/lean/Gen
rm -rf "$gen"
mkdir -p "$gen"
emit() {
    local ir=$1 fn=$2 def=$3 module=$4
    "$work/llvmlean-extract" --lean "$dir/testdata/rms/$ir" "$fn" "$def" > "$work/$module.lean"
    printf 'import Llvmlean\n\n' | cat - "$work/$module.lean" > "$gen/$module.lean"
}
qs=_Z20qs_rms_norm_mlx_bf16PU3AS1Ku6__bf16S0_PU3AS1u6__bf16RU3AS215QsRmsNormParamsjjjjj
single=_Z14rms_single_rowIu6__bf16Li4EEvPU3AS1KT_S2_PU3AS1S0_RU3AS2fRU3AS2jS8_jjjj
looped=_Z10rms_loopedIu6__bf16Li4EEvPU3AS1KT_S2_PU3AS1S0_RU3AS2fRU3AS2jS8_jjjjj
for fc in off on; do
    sfx=$([[ $fc == on ]] && echo On || true)
    emit qs_rms_bf16.contract-$fc.ll $qs qsRmsNormBf16$sfx QsRms$sfx
    emit mlx_rms_bf16.contract-$fc.ll $single mlxRmsSingleRowBf16$sfx MlxRmsSingleRow$sfx
    emit mlx_rms_bf16.contract-$fc.ll $looped mlxRmsLoopedBf16$sfx MlxRmsLooped$sfx
done

cd "$dir/lean"
lake build
echo "llvmlean Lean tests passed"
