#!/usr/bin/env bash
# Translate the RMSNorm fixtures to Lean and build the Lean package, which evaluates them.
# Needs Zig 0.17.1 and Lean 4.32.2 on PATH. Generated files go to lean/Gen (not committed).
set -euo pipefail
dir=$(cd -P "$(dirname "$0")" && pwd)
work=$(mktemp -d)
trap 'rm -rf "$work"' EXIT
zig build-exe "$dir/extract.zig" -O Debug -femit-bin="$work/llvmlean-extract"

gen=$dir/lean/Gen
mkdir -p "$gen"
emit() {
    local ir=$1 fn=$2 def=$3 module=$4
    "$work/llvmlean-extract" --lean "$dir/testdata/rms/$ir" "$fn" "$def" > "$work/$module.lean"
    printf 'import Llvmlean\n\n' | cat - "$work/$module.lean" > "$gen/$module.lean"
}
emit qs_rms_bf16.contract-off.ll _Z20qs_rms_norm_mlx_bf16PU3AS1Ku6__bf16S0_PU3AS1u6__bf16RU3AS215QsRmsNormParamsjjjjj qsRmsNormBf16 QsRms
emit mlx_rms_bf16.contract-off.ll _Z14rms_single_rowIu6__bf16Li4EEvPU3AS1KT_S2_PU3AS1S0_RU3AS2fRU3AS2jS8_jjjj mlxRmsSingleRowBf16 MlxRmsSingleRow
emit mlx_rms_bf16.contract-off.ll _Z10rms_loopedIu6__bf16Li4EEvPU3AS1KT_S2_PU3AS1S0_RU3AS2fRU3AS2jS8_jjjjj mlxRmsLoopedBf16 MlxRmsLooped

# Contraction on: llvm.fmuladd is not an accepted callee, so translation must fail.
if "$work/llvmlean-extract" --lean "$dir/testdata/rms/qs_rms_bf16.contract-on.ll" \
    _Z20qs_rms_norm_mlx_bf16PU3AS1Ku6__bf16S0_PU3AS1u6__bf16RU3AS215QsRmsNormParamsjjjjj x 2>"$work/on.log" >/dev/null; then
    echo "expected contract-on IR to be rejected" >&2
    exit 1
fi
grep -Fq "UnknownCallee: @llvm.fmuladd.f32" "$work/on.log"

cd "$dir/lean"
lake build
echo "llvmlean Lean tests passed"
