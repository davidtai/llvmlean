#!/usr/bin/env bash
# End-to-end CLI smoke test for llvmlean: dump.sh (pre-InstCombine -O0 Clang IR),
# extract.zig (algebra + expr_tree + --audit + --inventory), and mutate.sh.
set -euo pipefail
dir=$(cd -P "$(dirname "$0")" && pwd)
work=$(mktemp -d)
trap 'rm -rf "$work"' EXIT

zig build-exe "$dir/extract.zig" -O Debug -femit-bin="$work/llvmlean-extract"

# 1. Real Clang pre-InstCombine (-O0 -gline-tables-only -ffp-contract=off) C source -> .ll
cat > "$work/kernel.c" <<'C'
extern float ext_rsqrt(float x);
extern float ext_round_bf16(float x);

float scale_ordered(float w, float x, float inv) {
    float scaled = ext_round_bf16(x * inv);
    return w * scaled;
}

float inv_ordered(float total, float width, float eps) {
    return ext_rsqrt(total / width + eps);
}
C

bash "$dir/dump.sh" --lang c --opt 0 "$work/kernel.c" > "$work/kernel.ll"
"$work/llvmlean-extract" --audit "$work/kernel.ll"

cat > "$work/spec.json" <<'JSON'
{
  "mode": "precise",
  "emit": "algebra",
  "lean_output": "Out.lean",
  "sites_output": "Out.tsv",
  "spans_output": "Out.spans",
  "header": "namespace Smoke\n",
  "footer": "end Smoke\n",
  "calls": [
    { "callee": "@ext_rsqrt", "op": "op.rsqrt", "arity": 1 },
    { "callee": "@ext_round_bf16", "op": "op.T", "arity": 1 }
  ],
  "declarations": [
    {
      "name": "inv_ordered",
      "rules": [
        { "name": "invTerm", "params": ["total", "width", "eps"], "select_kind": "ret" }
      ]
    },
    {
      "name": "scale_ordered",
      "rules": [
        { "name": "scaleTerm", "params": ["w", "x", "inv"], "select_kind": "ret" }
      ]
    }
  ]
}
JSON

"$work/llvmlean-extract" "$work/spec.json" "$work" "$work/kernel.ll"
grep -Fq "def invTerm {α : Type} (op : Arithmetic α) (total width eps : α) := (op.rsqrt (op.add (op.div total width) eps))" "$work/Out.lean"
grep -Fq "def scaleTerm {α : Type} (op : Arithmetic α) (w x inv : α) := (op.mul w (op.T (op.mul x inv)))" "$work/Out.lean"
grep -Fq "kernel.c:" "$work/Out.tsv"

# 2. Mutate cast order in source -> extracted Lean expression must change!
bash "$dir/mutate.sh" "$work/kernel.c" "ext_round_bf16(x * inv)" "(x * inv)" "$work/mutated.c"
bash "$dir/dump.sh" --lang c --opt 0 "$work/mutated.c" > "$work/mutated.ll"
"$work/llvmlean-extract" "$work/spec.json" "$work" "$work/mutated.ll"
grep -Fq "def scaleTerm {α : Type} (op : Arithmetic α) (w x inv : α) := (op.mul w (op.mul x inv))" "$work/Out.lean"

# 3. Fast-math compilation (`-ffast-math`) must be rejected by --audit in precise mode!
bash "$dir/dump.sh" --lang c --opt 1 --flag -ffast-math "$work/kernel.c" > "$work/fast.ll"
if "$work/llvmlean-extract" --audit "$work/fast.ll" >"$work/audit.log" 2>&1; then
    echo "Expected --audit to reject -ffast-math IR" >&2
    exit 1
fi
grep -Eq "FastMathFlagForbidden|UnsafeFpAttrForbidden" "$work/audit.log"

# 4. Real Clang -O0 reduction loop: extracts step function `acc + v * v` and refuses post-loop cross-block load.
cat > "$work/loop.c" <<'C'
float sum_sq(const float *x, int n) {
    float acc = 0.0f;
    for (int i = 0; i < n; ++i) {
        float v = x[i];
        acc = acc + v * v;
    }
    return acc;
}
C
bash "$dir/dump.sh" --lang c --opt 0 "$work/loop.c" > "$work/loop.ll"
cat > "$work/loop_spec.json" <<'JSON'
{
  "mode": "precise",
  "emit": "algebra",
  "lean_output": "Loop.lean",
  "declarations": [
    {
      "name": "sum_sq",
      "rules": [
        { "name": "sumSqStep", "params": ["acc", "v"], "select_kind": "opcode", "select_match": "fadd" }
      ]
    }
  ]
}
JSON
"$work/llvmlean-extract" "$work/loop_spec.json" "$work" "$work/loop.ll"
grep -Fq "def sumSqStep {α : Type} (op : Arithmetic α) (acc v : α) := (op.add acc (op.mul v v))" "$work/Loop.lean"

cat > "$work/loop_bad_spec.json" <<'JSON'
{
  "mode": "precise",
  "emit": "algebra",
  "lean_output": "BadLoop.lean",
  "declarations": [
    {
      "name": "sum_sq",
      "rules": [
        { "name": "badRet", "params": [], "select_kind": "ret" }
      ]
    }
  ]
}
JSON
if "$work/llvmlean-extract" "$work/loop_bad_spec.json" "$work" "$work/loop.ll" >"$work/loop_bad.log" 2>&1; then
    echo "Expected cross-block post-loop load to be rejected" >&2
    exit 1
fi
grep -Fq "CrossBlockSlotLoad" "$work/loop_bad.log"

# 5. Inventory smoke.
"$work/llvmlean-extract" --inventory "$work/kernel.ll" | grep -Fq $'\tfmul\tfmul\t'

echo "llvmlean CLI smoke tests passed"
