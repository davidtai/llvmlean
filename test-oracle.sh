#!/usr/bin/env bash
# Test-only LLVM oracle for llvmlean's front end. LLVM is not part of the translator.
#
# For each fixture and each mutation of it (oracle.zig mutate):
#   - LLVM rejects the input  => llvmlean must reject it (parse or translation);
#   - LLVM accepts the input  => llvmlean's front end must accept it, or reject it as
#     Unsupported (outside the subset), never as a syntax or name error;
#   - both accept             => LLVM's re-print must translate to the same terms.
#
# The oracle is the Clang that ships with the pinned Zig 0.17.1 (LLVM 22, the version that wrote
# today's fixtures). `zig cc -S -emit-llvm` with LLVM passes disabled parses, verifies and
# re-prints the module.
set -euo pipefail
shopt -s nullglob
dir=$(cd -P "$(dirname "$0")" && pwd)
work=$(mktemp -d)
trap 'rm -rf "$work"' EXIT

zig_version=$(zig version)
if [[ $zig_version != 0.17.1 ]]; then
    echo "oracle: needs Zig 0.17.1 (its Clang is the pinned LLVM), found $zig_version" >&2
    exit 1
fi
zig build-exe "$dir/oracle.zig" -O Debug -femit-bin="$work/oracle"

llvm_reprint() { # in out -> status 0 if LLVM accepts
    zig cc -S -emit-llvm -Xclang -disable-llvm-passes -Wno-override-module -o "$2" "$1" >"$work/llvm.log" 2>&1
}

pass=0
fail=0
compared=0
outside=0
rejected=0
check() { # file label
    local f=$1 label=$2 ours
    ours=$("$work/oracle" verdict "$f")
    if llvm_reprint "$f" "$work/re.ll"; then
        case $ours in
            accept)
                if ! "$work/oracle" compare "$f" "$work/re.ll" >/dev/null; then
                    echo "MISMATCH $label: the re-print translates differently" >&2
                    fail=$((fail + 1))
                    return
                fi
                compared=$((compared + 1)) ;;
            outside-subset*|"reject Unsupported"*) outside=$((outside + 1)) ;;
            *)
                echo "MISMATCH $label: LLVM accepts, llvmlean: $ours" >&2
                fail=$((fail + 1))
                return ;;
        esac
    else
        if [[ $ours == accept* ]]; then
            echo "MISMATCH $label: LLVM rejects ($(grep -m1 error: "$work/llvm.log")), llvmlean accepts" >&2
            fail=$((fail + 1))
            return
        fi
        rejected=$((rejected + 1))
    fi
    pass=$((pass + 1))
}

mkdir -p "$work/rows"
"$work/oracle" split "$dir/testdata/oracle/rows.txt" "$work/rows" >/dev/null
"$work/oracle" split "$dir/testdata/oracle/probes.txt" "$work/rows" >/dev/null
# The datalayout family runs on the fixtures and on one row (the rows share one layout).
for fx in "$dir"/testdata/rms/*.ll "$work"/rows/*.ll; do
    name=$(basename "$fx" .ll)
    check "$fx" "$name"
    mkdir -p "$work/mut/$name"
    dl=
    [[ $fx == */rms/* || $name == p04-tab ]] && dl=datalayout
    "$work/oracle" mutate "$fx" "$work/mut/$name" $dl >/dev/null
    for m in "$work/mut/$name"/*.ll; do
        check "$m" "$name/$(basename "$m" .ll)"
    done
done

echo "oracle: $pass agree ($compared same terms after LLVM's re-print, $outside valid but outside the subset, $rejected rejected by both), $fail disagree"
[[ $fail -eq 0 ]]
# Not vacuous: some inputs reach the term comparison and some are rejected by LLVM.
[[ $compared -gt 0 && $rejected -gt 0 ]]
