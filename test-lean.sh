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
# Extracts one kernel into Gen/<module>.lean. On a refusal it returns 1 and leaves the
# extractor's message in $work/emit.err.
emit() {
    local ir=$1 fn=$2 def=$3 module=$4
    "$work/llvmlean-extract" --lean "$dir/admission/air/$ir" "$fn" "$def" > "$work/$module.lean" 2> "$work/emit.err" || return 1
    printf 'import Llvmlean\n\n' | cat - "$work/$module.lean" > "$gen/$module.lean"
}
# A Lean string literal of the first line of the extractor's message, the repository path
# removed.
leanMsg() {
    local m
    m=$(head -n 1 "$work/emit.err" | sed "s|$dir/||g")
    m=${m//\\/\\\\}
    m=${m//\"/\\\"}
    printf '"%s"' "$m"
}
# mlxflags is the working pair; qsflags (same bodies, other language version) is the check.
# The working kernels are listed in Gen/Kernels.lean, the claim generator's kernel index. A
# kernel the extractor refuses (mlxflags) is listed in Gen.refusedKernels with the extractor's
# message, and the generator reports its pairs UNSUPPORTED with it; the same kernel's qsflags
# check may be refused too. Any other refusal fails the run.
imports=""
index=""
sources=""
refused=""
refusedFns=" "
for flags in mlxflags qsflags; do
    sfx=$([[ $flags == qsflags ]] && echo Q || true)
    # Every RMSNorm kernel the binding export names: the MLX-order QS kernels, the QS-order QS
    # kernels, and MLX's single-row and looped kernels, in bf16 and f32.
    for k in "qs_ops qs_rms_norm_mlx_bf16 qsRmsNormBf16 QsRms" \
             "mlx_rms_norm rmsbfloat16 mlxRmsSingleRowBf16 MlxRmsSingleRow" \
             "mlx_rms_norm rms_loopedbfloat16 mlxRmsLoopedBf16 MlxRmsLooped" \
             "qs_ops qs_rms_norm_mlx_f32 qsRmsNormF32 QsRmsF32" \
             "mlx_rms_norm rmsfloat32 mlxRmsSingleRowF32 MlxRmsSingleRowF32" \
             "mlx_rms_norm rms_loopedfloat32 mlxRmsLoopedF32 MlxRmsLoopedF32" \
             "qs_ops qs_rms_norm_bf16 qsRmsNormQsOrderBf16 QsRmsQsOrderBf16" \
             "qs_ops qs_rms_norm_f32 qsRmsNormQsOrderF32 QsRmsQsOrderF32"; do
        read -r ir fn def module <<< "$k"
        if emit "$ir.$flags.ll" "$fn" "$def$sfx" "$module$sfx"; then
            if [[ $flags == mlxflags ]]; then
                imports+="import Gen.$module"$'\n'
                index+="${index:+, }⟨\"${def}\", ${def}⟩"
                sources+="${sources:+, }(\"${def}\", \"admission/air/$ir.$flags.ll\")"
            fi
        elif [[ $flags == mlxflags ]]; then
            echo "extraction refused: $fn: $(head -n 1 "$work/emit.err" | sed "s|$dir/||g")"
            refused+="${refused:+, }(\"$fn\", $(leanMsg))"
            refusedFns+="$fn "
        elif [[ $refusedFns != *" $fn "* ]]; then
            cat "$work/emit.err" >&2
            exit 1
        fi
    done
done
# The scope-constant probe: MLX's RMS_LOOPED_LIMIT, admitted and run by the interpreter.
probe=mlx_rms_looped_limit.mlxflags.ll
emit "$probe" rms_looped_limit_probe mlxRmsLoopedLimitProbe MlxRmsLoopedLimit || { cat "$work/emit.err" >&2; exit 1; }
imports+="import Gen.MlxRmsLoopedLimit"$'\n'
index+=", ⟨\"mlxRmsLoopedLimitProbe\", mlxRmsLoopedLimitProbe⟩"
sources+=", (\"mlxRmsLoopedLimitProbe\", \"admission/air/$probe\")"
printf 'import Llvmlean\n%s\n/-- The kernels test-lean.sh extracted (mlxflags), by Lean name. -/\ndef Gen.kernels : List Llvmlean.Binding.Kernel := [%s]\n\n/-- The admitted module each kernel was extracted from, by Lean name. -/\ndef Gen.kernelSources : List (String × String) := [%s]\n\n/-- The kernels the extractor refused (mlxflags), by AIR function name, with its message. -/\ndef Gen.refusedKernels : List (String × String) := [%s]\n' \
    "$imports" "$index" "$sources" "$refused" > "$gen/Kernels.lean"

cd "$dir/lean"
# The vendored generator inputs are the bytes their README names.
(cd pairs && shasum -a 256 *.json && shasum -a 256 -c SHA256SUMS)

start=$SECONDS
lake exe l5-pairs pairs Gen/Pairs.lean
echo "l5-pairs: $((SECONDS - start)) s (build and run)"
start=$SECONDS
lake exe l5-claims pairs . "$dir" "${L5_M_BOUND:-3}" "${L5_SAMPLE:-16}" "${L5_SEED:-1}" "${L5_CHUNKS:-4}" |
    tee "$work/claims.log"
echo "l5-claims: $((SECONDS - start)) s (build and run)"
# With the default case count, every pair's counts and the case and theorem totals are pinned: a
# change to the spread, a launch alignment or a verdict changes one of them.
if [[ -z ${L5_M_BOUND:-}${L5_SAMPLE:-}${L5_SEED:-}${L5_CHUNKS:-} ]]; then
    want='qs_rms_norm_mlx_bf16__rms_loopedbfloat16: PROVED 15, DIFFERENT 13, EXCLUDED 0, outside claimed scope 34, UNSUPPORTED 0
qs_rms_norm_mlx_bf16__rmsbfloat16: PROVED 5, DIFFERENT 81, EXCLUDED 0, outside claimed scope 5, UNSUPPORTED 0
qs_rms_norm_mlx_f32__rms_loopedfloat32: PROVED 19, DIFFERENT 1, EXCLUDED 0, outside claimed scope 30, UNSUPPORTED 0
qs_rms_norm_mlx_f32__rmsfloat32: PROVED 7, DIFFERENT 45, EXCLUDED 0, outside claimed scope 5, UNSUPPORTED 0
cases run: 186; 46 theorems in 4 modules'
    got=$(grep -E '^[a-z0-9_]+: PROVED |^cases run: ' "$work/claims.log" | sed -e 's/ ([0-9]* ms)$//' -e 's/; eval [0-9]* ms//')
    if [[ $got != "$want" ]]; then
        printf 'l5-claims counts differ from the pinned counts.\nexpected:\n%s\ngot:\n%s\n' "$want" "$got" >&2
        exit 1
    fi
    echo "pinned counts: every pair, 186 cases, 46 theorems"
fi
# A number argument that is not strict decimal, or out of range, exits 2 with a message, before
# any work: each number must be below 2^31, and M at most its cap (GenClaims.mBoundCap, 12).
for bad in "x 16 1 4" "3 -1 1 4" "0 16 1 4" "3 16 1 0" "3 16 1e3 4" "1_0 16 1 4" "003 16 1 4" "3 16 01 4" \
    "13 16 1 4" "2147483648 16 1 4" "3 2147483648 1 4" "3 16 2147483648 4" "3 16 1 2147483648"; do
    rc=0
    # shellcheck disable=SC2086
    lake exe l5-claims pairs . "$dir" $bad > "$work/bad.log" 2>&1 || rc=$?
    [[ $rc -eq 2 ]] || { echo "l5-claims with numbers '$bad' exited $rc, not 2" >&2; cat "$work/bad.log" >&2; exit 1; }
done
# The largest numbers are accepted: the run passes the number checks and stops at the missing
# pairs folder (exit 1), before any work.
for good in "12 16 1 4" "3 2147483647 2147483647 2147483647"; do
    rc=0
    # shellcheck disable=SC2086
    lake exe l5-claims "$work/no-pairs" . "$dir" $good > "$work/good.log" 2>&1 || rc=$?
    if [[ $rc -ne 1 ]] || grep -q "^l5-claims: " "$work/good.log"; then
        echo "l5-claims with numbers '$good' exited $rc, not 1 at the missing pairs folder" >&2
        cat "$work/good.log" >&2
        exit 1
    fi
done
# The scope probe's bytes must have the sha256 of its admission manifest row: in a copy of the
# admission records whose probe module has one more byte, l5-claims fails naming the mismatch,
# before any work.
probeRoot=$work/probe-root
mkdir -p "$probeRoot/admission/air"
cp "$dir/admission/manifest.tsv" "$dir/admission/pins.tsv" "$probeRoot/admission/"
cp "$dir/admission/air/$probe" "$probeRoot/admission/air/"
printf '\n' >> "$probeRoot/admission/air/$probe"
rc=0
lake exe l5-claims pairs "$work" "$probeRoot" 3 16 1 4 > "$work/probe.log" 2>&1 || rc=$?
if [[ $rc -eq 0 ]] || ! grep -q "admission/air/$probe has sha256 [0-9a-f]\{64\}, the admission manifest records" "$work/probe.log"; then
    echo "l5-claims with a changed probe module exited $rc without naming the sha256 mismatch" >&2
    cat "$work/probe.log" >&2
    exit 1
fi
echo "probe module rule: bytes that are not the manifest row's are refused"
# Every vendored input is read only as a regular file: a symlink to the real file, a FIFO and a
# directory in its place are refused (a FIFO would block a plain read), and a plain copy passes.
# Each run is watched, so a read that hangs fails the test instead of the test hanging.
watch() {
    local log=$1
    shift
    "$@" > "$log" 2>&1 &
    local pid=$! waited=0
    while kill -0 "$pid" 2> /dev/null; do
        if ((waited >= 60)); then
            pkill -P "$pid" 2> /dev/null || true
            kill "$pid" 2> /dev/null || true
            wait "$pid" 2> /dev/null || true
            echo "hung: $*" >> "$log"
            return 124
        fi
        sleep 1
        waited=$((waited + 1))
    done
    wait "$pid"
}
fails=()
for kind in copy symlink fifo dir; do
    for f in rms_norm.parsed.json quickdevice-probe.json SHA256SUMS; do
        bad=$work/pairs-$kind-${f//./-}
        mkdir -p "$bad"
        cp pairs/* "$bad/"
        case $kind in
            copy) ;;
            symlink) rm "$bad/$f" && ln -s "$dir/lean/pairs/$f" "$bad/$f" ;;
            fifo) rm "$bad/$f" && mkfifo "$bad/$f" ;;
            dir) rm "$bad/$f" && mkdir "$bad/$f" ;;
        esac
        rc=0
        log=$work/regular-$kind-${f//./-}.log
        watch "$log" lake exe l5-pairs "$bad" "$work/Pairs.lean" || rc=$?
        if [[ $kind == copy ]]; then
            [[ $rc -eq 0 ]] || fails+=("l5-pairs refused a plain copy of pairs/ ($f): $(tail -n 3 "$log")")
        elif [[ $rc -eq 0 || $rc -eq 124 ]] || ! grep -q "not a regular file" "$log"; then
            fails+=("l5-pairs with $f as a $kind exited $rc without refusing it as not a regular file: $(tail -n 3 "$log")")
        fi
    done
done
if ((${#fails[@]} > 0)); then
    printf '%s\n' "${fails[@]}" >&2
    exit 1
fi
echo "regular-file rule: a symlink, a FIFO and a directory are refused for each vendored input"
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
echo "llvmlean Lean tests passed in $SECONDS s"
