#!/usr/bin/env bash
# Translate the RMSNorm kernels from the admitted full AIR modules (admission/air) to Lean and
# build the Lean package, which evaluates them (RmsEval). Needs Zig 0.17.1 and Lean 4.32.2 on
# PATH. Generated files go to lean/Gen (not committed).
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
    "$work/llvmlean-extract" --lean "$dir/admission/air/$ir" "$fn" "$def" > "$work/$module.lean"
    printf 'import Llvmlean\n\n' | cat - "$work/$module.lean" > "$gen/$module.lean"
}
# mlxflags is the working pair; qsflags (same bodies, other language version) is the check.
for flags in mlxflags qsflags; do
    sfx=$([[ $flags == qsflags ]] && echo Q || true)
    emit qs_ops.$flags.ll qs_rms_norm_mlx_bf16 qsRmsNormBf16$sfx QsRms$sfx
    emit mlx_rms_norm.$flags.ll rmsbfloat16 mlxRmsSingleRowBf16$sfx MlxRmsSingleRow$sfx
    emit mlx_rms_norm.$flags.ll rms_loopedbfloat16 mlxRmsLoopedBf16$sfx MlxRmsLooped$sfx
done

cd "$dir/lean"
lake build

# What the proofs rest on. check_sound and the toy pair must use only Lean's three standard
# principles; the RMS pair adds the compiler trust of native_decide.
deps=$(printf '%s\n' 'import EquivTest' 'import RmsEval' \
    '#print axioms Llvmlean.Equiv.check_sound' \
    '#print axioms EquivTest.addXY_reordered' \
    '#print axioms RmsEval.rmsLoopedEquiv' | lake env lean --stdin)
echo "$deps"
for name in Llvmlean.Equiv.check_sound EquivTest.addXY_reordered; do
    line=$(echo "$deps" | tr '\n' ' ' | grep -o "'$name' depends on axioms: \[[^]]*\]" || true)
    [[ -n $line ]] || { echo "no dependency list for $name" >&2; exit 1; }
    for d in $(echo "${line#*[}" | tr -d '],'); do
        case $d in
            propext | Classical.choice | Quot.sound) ;;
            *) echo "$name depends on $d" >&2; exit 1 ;;
        esac
    done
done
echo "llvmlean Lean tests passed"
