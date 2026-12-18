#!/usr/bin/env bash
# Translate the RMSNorm kernels (admission/air) to Lean, run the claim generator, and build and
# test the Lean package. Needs Zig 0.17.1 and Lean 4.32.2. L5_M_BOUND, L5_SAMPLE, L5_SEED and
# L5_CHUNKS set the case count (rows bound, sample size, seed, theorem modules).
set -euo pipefail
dir=$(cd -P "$(dirname "$0")" && pwd)
work=$(mktemp -d)
trap 'rm -rf "$work"' EXIT
zig build-exe "$dir/extract.zig" -O Debug -femit-bin="$work/llvmlean-extract"

gen=$dir/lean/Gen
rm -rf "$gen" "$dir/lean/theorems.json" "$dir/lean/l5-report.json"
mkdir -p "$gen"
emit() {
    local ir=$1 fn=$2 def=$3 module=$4
    "$work/llvmlean-extract" --lean "$dir/admission/air/$ir" "$fn" "$def" > "$work/$module.lean"
    printf 'import Llvmlean\n\n' | cat - "$work/$module.lean" > "$gen/$module.lean"
}
# mlxflags is the working pair; qsflags (same bodies, other language version) is the check.
# The working kernels are listed in Gen/Kernels.lean, the claim generator's kernel index.
imports=""
index=""
for flags in mlxflags qsflags; do
    sfx=$([[ $flags == qsflags ]] && echo Q || true)
    for k in "qs_ops qs_rms_norm_mlx_bf16 qsRmsNormBf16 QsRms" \
             "mlx_rms_norm rmsbfloat16 mlxRmsSingleRowBf16 MlxRmsSingleRow" \
             "mlx_rms_norm rms_loopedbfloat16 mlxRmsLoopedBf16 MlxRmsLooped"; do
        read -r ir fn def module <<< "$k"
        emit "$ir.$flags.ll" "$fn" "$def$sfx" "$module$sfx"
        if [[ $flags == mlxflags ]]; then
            imports+="import Gen.$module"$'\n'
            index+="${index:+, }⟨\"${def}\", ${def}⟩"
        fi
    done
done
# The scope-constant probe: MLX's RMS_LOOPED_LIMIT, admitted and run by the interpreter.
probe=mlx_rms_looped_limit.mlxflags.ll
emit "$probe" rms_looped_limit_probe mlxRmsLoopedLimitProbe MlxRmsLoopedLimit
imports+="import Gen.MlxRmsLoopedLimit"$'\n'
index+=", ⟨\"mlxRmsLoopedLimitProbe\", mlxRmsLoopedLimitProbe⟩"
printf 'import Llvmlean\n%s\n/-- The kernels test-lean.sh extracted (mlxflags), by Lean name. -/\ndef Gen.kernels : List Llvmlean.Binding.Kernel := [%s]\n' \
    "$imports" "$index" > "$gen/Kernels.lean"

cd "$dir/lean"
# The vendored generator inputs are the bytes their README names.
(cd pairs && shasum -a 256 *.json && shasum -a 256 -c SHA256SUMS)

start=$SECONDS
lake exe l5-pairs pairs Gen/Pairs.lean
echo "l5-pairs: $((SECONDS - start)) s (build and run)"
start=$SECONDS
lake exe l5-claims pairs . "$dir/admission/air/$probe" "${L5_M_BOUND:-3}" "${L5_SAMPLE:-16}" "${L5_SEED:-1}" "${L5_CHUNKS:-4}"
echo "l5-claims: $((SECONDS - start)) s (build and run)"
# A malformed or out-of-range number argument exits 2 with a message, before any work.
for bad in "x 16 1 4" "3 -1 1 4" "0 16 1 4" "3 16 1 0" "3 16 1e3 4"; do
    rc=0
    # shellcheck disable=SC2086
    lake exe l5-claims pairs . "$dir/admission/air/$probe" $bad > "$work/bad.log" 2>&1 || rc=$?
    [[ $rc -eq 2 ]] || { echo "l5-claims with numbers '$bad' exited $rc, not 2" >&2; cat "$work/bad.log" >&2; exit 1; }
done
# L5Test reads pairs/, theorems.json and l5-report.json, which lake does not track as inputs:
# drop its build outputs and Gen's so every run checks the files on disk.
rm -rf .lake/build/lib/lean/L5Test.* .lake/build/ir/L5Test.* .lake/build/lib/lean/Gen .lake/build/ir/Gen
start=$SECONDS
lake build
echo "lake build: $((SECONDS - start)) s"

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
