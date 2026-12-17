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
#    Every AIR fixture passes (llvm.fmuladd is an opaque primitive); an approximate callee or
#    Clang -ffast-math IR fails.
for f in "$dir"/testdata/air/*.ll; do
    "$x" --audit "$f"
done
qs=$dir/testdata/air/qs_rms_norm.mlxflags.ll
bash "$dir/mutate.sh" "$qs" "@llvm.fmuladd.f32" "@llvm.fma.f32" "$work/fma.ll"
if "$x" --audit "$work/fma.ll" >"$work/fma.log" 2>&1; then
    echo "expected --audit to reject llvm.fma" >&2
    exit 1
fi
grep -Fq "UnknownCallee: @llvm.fma.f32" "$work/fma.log"
cat > "$work/kernel.c" <<'C'
float scale(float w, float x, float inv) { return w * (x * inv); }
C
bash "$dir/dump.sh" --lang c --opt 0 "$work/kernel.c" > "$work/kernel.ll"
bash "$dir/dump.sh" --lang c --opt 1 --flag -ffast-math "$work/kernel.c" > "$work/fast.ll"
if "$x" --audit "$work/fast.ll" >"$work/audit.log" 2>&1; then
    echo "expected --audit to reject -ffast-math IR" >&2
    exit 1
fi

# 2. --lean on the QS RMSNorm AIR; each mutation of the IR must change the Lean term.
fn=qs_rms_norm_mlx_bf16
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
mutation "%141 = fmul float %122, %140" "%141 = fmul float %140, %122"
mutation "%57 = tail call float @llvm.fmuladd.f32(float %56, float %56, float %53)" "%57 = tail call float @llvm.fmuladd.f32(float %56, float %53, float %56)"
mutation "%142 = fptrunc float %141 to bfloat" "%142 = fptrunc float %140 to bfloat"
mutation "%59 = icmp eq i32 %58, 4" "%59 = icmp eq i32 %58, 3"
mutation "%86 = icmp ult i32 %6, 33" "%86 = icmp ult i32 %6, 32"
mutation "%55 = extractelement <4 x bfloat> %51, i32 %54" "%55 = extractelement <4 x bfloat> %51, i32 0"
mutation "@air.wg.barrier(i32 2, i32 5, i32 1)" "@air.wg.barrier(i32 1, i32 5, i32 1)"

# 3. A fast-math flag or an unknown callee anywhere in the function fails translation.
bash "$dir/mutate.sh" "$qs" "%89 = fdiv float %85, %88" "%89 = fdiv arcp float %85, %88" "$work/arcp.ll"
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
