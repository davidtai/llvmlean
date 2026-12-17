#!/usr/bin/env bash
# Test-only LLVM 16 oracle: llvmlean must read verified IR the way LLVM 16.0.4 does. LLVM is
# not part of the translator; admission owns validity, so an input LLVM rejects is only counted.
#
# `oracle generate` writes the families (every one generated from the meaning table, see
# oracle.zig). For each case:
#   - the dialect is module.dialectOf's (`oracle verdict` prints it); a non-AIR input must not
#     translate;
#   - LLVM 16.0.4 `llvm-as` judges it: pass = exit 0 and empty stderr, as at admission;
#   - LLVM passes => llvmlean accepts it, or reports it outside the table (Unsupported,
#     FastMathFlag, UnknownCallee), never as invalid IR;
#   - llvmlean accepts => LLVM's re-print (`llvm-as | llvm-dis`, typed pointers kept) translates
#     to the same terms, or is outside the table (LLVM 16 prints `memory(...)` where Apple
#     prints `readnone`, so a re-printed primitive declaration is outside it);
#   - a `same-*` case keeps the program, so it translates exactly as its group's base.
#
#   test-oracle.sh [GROUP-PREFIX]   runs the groups whose names start with GROUP-PREFIX (all
#                                   by default); the counts must be non-zero only for a full run.
set -euo pipefail
shopt -s nullglob
dir=$(cd -P "$(dirname "$0")" && pwd)
prefix=${1:-}
work=$(mktemp -d)
trap 'rm -rf "$work"' EXIT
bin=$(bash "$dir/admission/llvm16.sh")
zig build-exe "$dir/oracle.zig" -O ReleaseSafe -femit-bin="$work/oracle"
o=$work/oracle
mkdir -p "$work/gen"
(cd "$dir" && "$o" generate "$work/gen") >/dev/null

llvm_pass() { # file -> status 0 if LLVM 16.0.4 passes it, with admission's invocation
    local err
    err=$("$bin/llvm-as" -o /dev/null "$1" 2>&1 >/dev/null) && [[ -z $err ]]
}

# LLVM 16 reads typed pointers as opaque ones and prints `ptr`; `-opaque-pointers=0` keeps the
# AIR spelling, so the re-print is AIR again.
reprint() { # file out
    "$bin/llvm-as" -opaque-pointers=0 -o "$work/re.bc" "$1" && "$bin/llvm-dis" -opaque-pointers=0 -o "$2" "$work/re.bc"
}

cases=0
fail=0
compared=0
reprint_outside=0
same=0
rejected=0
refused=0
for f in "$work/gen/$prefix"*.ll; do
    name=$(basename "$f" .ll)
    group=${name%%__*}
    cases=$((cases + 1))
    ours=$("$o" verdict "$f")
    dialect=${ours%% *}
    ours=${ours#* }
    if [[ $dialect != air ]]; then
        if [[ $ours == accept ]]; then
            echo "MISMATCH $name: a $dialect module translates" >&2
            fail=$((fail + 1))
        else
            refused=$((refused + 1))
        fi
        continue
    fi
    if ! llvm_pass "$f"; then
        rejected=$((rejected + 1))
        continue
    fi
    case $ours in
        accept)
            reprint "$f" "$work/re.ll"
            if [[ $("$o" verdict "$work/re.ll") == "air accept" ]]; then
                if ! "$o" compare "$f" "$work/re.ll" >/dev/null; then
                    echo "MISMATCH $name: LLVM's re-print translates differently" >&2
                    fail=$((fail + 1))
                    continue
                fi
                compared=$((compared + 1))
            else
                reprint_outside=$((reprint_outside + 1))
            fi ;;
        outside*) ;;
        *)
            echo "MISMATCH $name: LLVM 16.0.4 accepts it, llvmlean: $ours" >&2
            fail=$((fail + 1))
            continue ;;
    esac
    if [[ ${name#*__} == same-* ]]; then
        if ! "$o" compare "$work/gen/${group}__base.ll" "$f" >/dev/null; then
            echo "MISMATCH $name: a spelling that keeps the program changes the term" >&2
            fail=$((fail + 1))
            continue
        fi
        same=$((same + 1))
    fi
done

echo "oracle: $cases cases: $compared same terms after LLVM's re-print, $reprint_outside re-prints outside the table, $same same-program spellings equal to their base, $rejected rejected by LLVM 16.0.4, $refused non-AIR refused; $fail disagree"
[[ $fail -eq 0 && $cases -gt 0 ]]
# Not vacuous on a full run: each kind of check ran.
[[ -n $prefix ]] || [[ $compared -gt 0 && $same -gt 0 && $rejected -gt 0 && $refused -gt 0 ]]
