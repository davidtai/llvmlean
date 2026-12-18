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
#   - every function that translates must translate to the same term from LLVM's re-print
#     (`llvm-as | llvm-dis`, typed pointers kept, LLVM 16's `memory(...)` mapped back to the
#     older spelling Apple's compiler writes); any other result disagrees;
#   - a `same-*` case keeps the program, so it translates exactly as its group's base; a case
#     that changes the program and translates must give another term than its base;
#   - every group with a case that translates has at least one function compared with its
#     re-print, and on a full run every function that test-lean.sh evaluates was compared.
#
#   test-oracle.sh [GROUP-PREFIX]   runs the groups whose names start with GROUP-PREFIX (all
#                                   by default); the totals must be non-zero only for a full run.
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

mismatch() { # name message
    echo "MISMATCH $1: $2" >&2
    fail=$((fail + 1))
}

cases=0
fail=0
compared=0
functions=0
same=0
differ=0
rejected=0
refused=0
: >"$work/translated-groups"
: >"$work/compared-groups"
: >"$work/compared-functions"
for f in "$work/gen/$prefix"*.ll; do
    name=$(basename "$f" .ll)
    group=${name%%__*}
    case=${name#*__}
    cases=$((cases + 1))
    ours=$("$o" verdict "$f")
    dialect=${ours%% *}
    ours=${ours#* }
    if [[ $dialect != air ]]; then
        if [[ $ours == accept ]]; then mismatch "$name" "a $dialect module translates"; else refused=$((refused + 1)); fi
        continue
    fi
    if ! llvm_pass "$f"; then
        rejected=$((rejected + 1))
        continue
    fi
    case $ours in
        accept | outside*) ;;
        *)
            mismatch "$name" "LLVM 16.0.4 accepts it, llvmlean: $ours"
            continue ;;
    esac
    # Every function that translates, compared with LLVM's reading.
    if ! reprint "$f" "$work/re.ll" 2>"$work/re.err"; then
        mismatch "$name" "LLVM accepts it but does not re-print it: $(head -1 "$work/re.err")"
        continue
    fi
    if ! res=$("$o" reprint-compare "$f" "$work/re.ll" 2>"$work/rc.err"); then
        mismatch "$name" "$(head -1 "$work/rc.err")"
        continue
    fi
    n=${res#compared }
    n=${n%%:*}
    if [[ $n -gt 0 ]]; then
        echo "$group" >>"$work/translated-groups"
        echo "$group" >>"$work/compared-groups"
        compared=$((compared + 1))
        functions=$((functions + n))
        tr ' ' '\n' <<<"${res#*:}" >>"$work/compared-functions"
    elif [[ $ours == accept ]]; then
        echo "$group" >>"$work/translated-groups"
    fi
    base=$work/gen/${group}__base.ll
    if [[ $case == same-* ]]; then
        if ! "$o" compare "$base" "$f" >/dev/null 2>&1; then
            mismatch "$name" "a spelling that keeps the program changes the term"
            continue
        fi
        same=$((same + 1))
    elif [[ $case != base && $ours == accept ]]; then
        # A change to the program that translates must change the term: nothing is dropped.
        if "$o" compare "$base" "$f" >/dev/null 2>&1; then
            mismatch "$name" "translates to its base's term, so a construct was dropped"
            continue
        fi
        differ=$((differ + 1))
    fi
done

# Every group with a case that translates had a function compared with its re-print.
for g in $(sort -u "$work/translated-groups"); do
    grep -qx "$g" "$work/compared-groups" || mismatch "$g" "no function of the group was compared with LLVM's re-print"
done
# On a full run, every function test-lean.sh evaluates was compared.
if [[ -z $prefix || $prefix == full* ]]; then
    for fn in $(awk '$1 == "emit" { print $3 }' "$dir/test-lean.sh"); do
        grep -qx "$fn" "$work/compared-functions" || mismatch "$fn" "a test-lean.sh function was never compared with LLVM's re-print"
    done
fi

echo "oracle: $cases cases: $functions functions in $compared cases equal to LLVM's re-print, $same same-program spellings equal to their base, $differ changes with another term, $rejected rejected by LLVM 16.0.4, $refused non-AIR refused; $fail disagree"
[[ $fail -eq 0 && $cases -gt 0 ]]
# Not vacuous on a full run: each kind of check ran.
[[ -n $prefix ]] || [[ $compared -gt 0 && $same -gt 0 && $differ -gt 0 && $rejected -gt 0 && $refused -gt 0 ]]
