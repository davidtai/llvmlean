#!/usr/bin/env bash
# End-to-end CLI test for llvmlean: dump.sh (Clang IR) with --audit, --lean on the RMSNorm
# fixtures with source mutations that must change the Lean term, and --inventory.
set -euo pipefail
dir=$(cd -P "$(dirname "$0")" && pwd)
work=$(mktemp -d)
trap 'rm -rf "$work"' EXIT

zig build-exe "$dir/extract.zig" -O Debug -femit-bin="$work/llvmlean-extract"
x=$work/llvmlean-extract

# 1. --audit is the translator: it passes exactly when every function translates.
#    Both contraction settings of the fixtures pass (llvm.fmuladd is an opaque primitive);
#    an approximate callee or Clang -ffast-math IR fails.
for f in "$dir"/testdata/rms/*.ll; do
    "$x" --audit "$f"
done
bash "$dir/mutate.sh" "$dir/testdata/rms/qs_rms_bf16.contract-on.ll" "@llvm.fmuladd.f32" "@llvm.fma.f32" "$work/fma.ll"
if "$x" --audit "$work/fma.ll" >"$work/fma.log" 2>&1; then
    echo "expected --audit to reject llvm.fma" >&2
    exit 1
fi
grep -Fq "UnknownCallee: @llvm.fma.f32" "$work/fma.log"
# A truncated fixture and a declarations-only file fail: nothing passes by translating nothing.
head -n 150 "$dir/testdata/rms/qs_rms_bf16.contract-off.ll" > "$work/truncated.ll"
if "$x" --audit "$work/truncated.ll" >"$work/truncated.log" 2>&1; then
    echo "expected --audit to reject a truncated file" >&2
    exit 1
fi
grep -Fq "Syntax: function body is not closed" "$work/truncated.log"
grep -E '^(declare|attributes|target) ' "$dir/testdata/rms/qs_rms_bf16.contract-off.ll" > "$work/decls.ll"
if "$x" --audit "$work/decls.ll" >"$work/decls.log" 2>&1; then
    echo "expected --audit to reject a file that defines no function" >&2
    exit 1
fi
grep -Fq "NoFunction" "$work/decls.log"
cat > "$work/kernel.c" <<'C'
float scale(float w, float x, float inv) { return w * (x * inv); }
C
bash "$dir/dump.sh" --lang c --opt 0 "$work/kernel.c" > "$work/kernel.ll"
bash "$dir/dump.sh" --lang c --opt 1 --flag -ffast-math "$work/kernel.c" > "$work/fast.ll"
if "$x" --audit "$work/fast.ll" >"$work/audit.log" 2>&1; then
    echo "expected --audit to reject -ffast-math IR" >&2
    exit 1
fi

# 2. --lean on the QS RMSNorm fixture; each mutation of the IR must change the Lean term.
qs=$dir/testdata/rms/qs_rms_bf16.contract-off.ll
fn=_Z20qs_rms_norm_mlx_bf16PU3AS1Ku6__bf16S0_PU3AS1u6__bf16RU3AS215QsRmsNormParamsjjjjj
"$x" --lean "$qs" "$fn" qs > "$work/base.lean"
grep -Fq "def qs : Llvmlean.Func where" "$work/base.lean"
mutation() {
    bash "$dir/mutate.sh" "$qs" "$1" "$2" "$work/mut.ll"
    "$x" --lean "$work/mut.ll" "$fn" qs > "$work/mut.lean"
    if cmp -s "$work/base.lean" "$work/mut.lean"; then
        echo "mutation '$1' -> '$2' did not change the Lean term" >&2
        exit 1
    fi
}
mutation "%50 = fmul float %49, %49" "%50 = fmul float %49, %52"
mutation "%54 = fadd float %50, %53" "%54 = fadd float %53, %50"
mutation "%166 = fptrunc float %165 to bfloat" "%166 = fptrunc float %164 to bfloat"
mutation "%99 = or disjoint i64 %69, 3" "%99 = or disjoint i64 %69, 2"
mutation "%116 = icmp ult i32 %6, 33" "%116 = icmp ult i32 %6, 32"
mutation "tail call void @\"\\01air.wg.barrier\"(i32 noundef 2) #2" "tail call void @\"\\01air.wg.barrier\"(i32 noundef 1) #2"

# 3. A fast-math flag or an unknown callee anywhere in the function fails translation.
bash "$dir/mutate.sh" "$qs" "%120 = fdiv float %115, %119" "%120 = fdiv arcp float %115, %119" "$work/arcp.ll"
if "$x" --lean "$work/arcp.ll" "$fn" qs >/dev/null 2>"$work/arcp.log"; then
    echo "expected arcp to be rejected" >&2
    exit 1
fi
grep -Fq "FastMathFlag: arcp" "$work/arcp.log"
bash "$dir/mutate.sh" "$qs" "air.rsqrt.f32" "air.fast_rsqrt.f32" "$work/fast_rsqrt.ll"
if "$x" --lean "$work/fast_rsqrt.ll" "$fn" qs >/dev/null 2>&1; then
    echo "expected air.fast_rsqrt.f32 to be rejected" >&2
    exit 1
fi
if "$x" --audit "$work/fast_rsqrt.ll" >"$work/fast_rsqrt.log" 2>&1; then
    echo "expected --audit to reject air.fast_rsqrt.f32" >&2
    exit 1
fi
grep -Fq "UnknownCallee" "$work/fast_rsqrt.log"

# 4. Inventory.
"$x" --inventory "$work/kernel.ll" | grep -Fq $'\tfmul\tfmul\t'

echo "llvmlean CLI tests passed"
