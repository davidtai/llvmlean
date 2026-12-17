#!/usr/bin/env bash
# End-to-end CLI test for llvmlean: --lean and --audit translate only admitted inputs
# (admission/manifest.tsv, compiled in), and --inventory lists instructions.
set -euo pipefail
dir=$(cd -P "$(dirname "$0")" && pwd)
work=$(mktemp -d)
trap 'rm -rf "$work"' EXIT

zig build-exe "$dir/extract.zig" -O Debug -femit-bin="$work/llvmlean-extract"
x=$work/llvmlean-extract
qs=$dir/admission/air/qs_ops.qsflags.ll
mlx=$dir/admission/air/mlx_rms_norm.mlxflags.ll

refused() { # expected-error command...
    local want=$1
    shift
    if "$@" >"$work/out.log" 2>&1; then
        echo "expected '$*' to be refused" >&2
        exit 1
    fi
    grep -Fq "$want" "$work/out.log" || { cat "$work/out.log" >&2; exit 1; }
}

# 1. Admitted full modules translate; the QS kernel's binding comes from !air.kernel.
"$x" --lean "$qs" qs_rms_norm_mlx_bf16 qs > "$work/qs.lean"
grep -Fq "def qs : Llvmlean.Func where" "$work/qs.lean"
grep -Fq "binds := #[(.buffer 0 1 .read), (.buffer 1 1 .read), (.buffer 2 1 .readWrite), (.buffer 3 2 .read), .tgid, .tid, .lsize, .lane, .sgi]" "$work/qs.lean"
"$x" --audit --fn rmsbfloat16 "$mlx"
"$x" --audit --fn rms_loopedbfloat16 "$mlx"
# A kernel outside the meaning table fails --audit (qs_ops holds many).
refused "Unsupported" "$x" --audit "$qs"

# 2. The run path refuses anything the manifest does not admit with a pass: one changed byte,
#    a file LLVM 16.0.4 rejects (a fail row), and a module that is not in the manifest.
sed 's/i32 2, i32 5, i32 1)/i32 1, i32 5, i32 1)/' "$qs" > "$work/changed.ll"
refused "NotAdmitted" "$x" --lean "$work/changed.ll" qs_rms_norm_mlx_bf16 qs
refused "NotAdmitted" "$x" --audit --fn qs_rms_norm_mlx_bf16 "$work/changed.ll"
refused "RejectedByLlvm" "$x" --lean "$dir/admission/reject/I18-dominance.ll" k k
refused "NotAdmitted" "$x" --lean "$dir/testdata/kernel.ll" k k

# 3. Inventory.
"$x" --inventory "$dir/testdata/kernel.ll" | grep -Fq $'\tload\tload\t'

echo "llvmlean CLI tests passed"
