#!/usr/bin/env bash
# Admission: LLVM 16.0.4 decides which inputs are valid IR; llvmlean only translates admitted ones.
#
#   admission.sh admit FILE [EXPECTED]   runs the pinned llvm-as on FILE (a path in this repository)
#                                        and appends its row to admission/manifest.tsv. A file
#                                        LLVM rejects needs EXPECTED, a part of LLVM's error that
#                                        names the reason, so the row records why it fails.
#   admission.sh check                   re-runs llvm-as on every row and fails on any difference:
#                                        a missing file, another sha256, another verdict, or a
#                                        fail row whose error does not contain its EXPECTED text.
#
# The verdict is `pass` only when llvm-as (verifier on) exits 0 and writes nothing to stderr:
# for broken debug info it only warns and strips it. The manifest is compiled into llvmlean
# (gate.zig), which translates only bytes whose sha256 has a `pass` row.
set -euo pipefail
dir=$(cd -P "$(dirname "$0")/.." && pwd)
manifest=$dir/admission/manifest.tsv
bin=$(bash "$dir/admission/llvm16.sh")

# verdict FILE: prints `pass`, or `fail` and LLVM's stderr on the next lines.
verdict() {
    local err rc=0
    err=$("$bin/llvm-as" -o /dev/null "$1" 2>&1 >/dev/null) || rc=$?
    if [[ $rc -eq 0 && -z $err ]]; then
        echo pass
    else
        printf 'fail\n%s\n' "$err"
    fi
}

rows() { grep -v '^#' "$manifest" | grep -v '^$' || true; }

case ${1:-} in
admit)
    file=${2:?usage: admission.sh admit FILE [EXPECTED]}
    expect=${3:-}
    [[ -f $dir/$file ]] || { echo "admit: $file is not a file of this repository (give a path from its root)" >&2; exit 1; }
    sha=$(shasum -a 256 "$dir/$file" | awk '{ print $1 }')
    if rows | awk -F'\t' -v s="$sha" -v p="$file" '$1 == s || $3 == p { found = 1 } END { exit !found }'; then
        echo "admit: $file (or its sha256) already has a row" >&2
        exit 1
    fi
    out=$(verdict "$dir/$file")
    v=${out%%$'\n'*}
    if [[ $v == pass ]]; then
        [[ -z $expect ]] || { echo "admit: LLVM accepts $file; EXPECTED is only for files it rejects" >&2; exit 1; }
        [[ $file == admission/air/* ]] || { echo "admit: a pass row is compiler output and lives in admission/air/" >&2; exit 1; }
        expect=-
    else
        err=${out#*$'\n'}
        if [[ -z $expect ]]; then
            printf 'admit: LLVM rejects %s; give EXPECTED, a part of its error:\n%s\n' "$file" "$err" >&2
            exit 1
        fi
        [[ $err == *"$expect"* ]] || { printf 'admit: LLVM rejects %s, but its error does not contain "%s":\n%s\n' "$file" "$expect" "$err" >&2; exit 1; }
        [[ $expect != *$'\t'* ]] || { echo "admit: EXPECTED holds a tab" >&2; exit 1; }
    fi
    printf '%s\t%s\t%s\t%s\n' "$sha" "$v" "$file" "$expect" >>"$manifest"
    echo "admitted $file: $v"
    ;;
check)
    pass=0
    fail=0
    bad=0
    while IFS=$'\t' read -r sha v file expect extra; do
        # The same row form as the gate (gate.zig): four columns, a sha256, a verdict.
        if [[ -n $extra || -z $expect || ! $sha =~ ^[0-9a-f]{64}$ || ! $v =~ ^(pass|fail)$ ]]; then
            echo "check: malformed row for $file" >&2
            bad=$((bad + 1))
            continue
        fi
        # The input rule: a pass row is compiler output, kept in admission/air/; a fail row names
        # the error LLVM must give.
        if [[ $v == pass && ( $file != admission/air/* || $expect != - ) ]] || [[ $v == fail && $expect == - ]]; then
            echo "check: $file: a pass row must be in admission/air/ with EXPECTED -, a fail row needs EXPECTED" >&2
            bad=$((bad + 1))
            continue
        fi
        if [[ ! -f $dir/$file ]]; then
            echo "check: $file is missing" >&2
            bad=$((bad + 1))
            continue
        fi
        got=$(shasum -a 256 "$dir/$file" | awk '{ print $1 }')
        if [[ $got != "$sha" ]]; then
            echo "check: $file has sha256 $got, the manifest records $sha" >&2
            bad=$((bad + 1))
            continue
        fi
        out=$(verdict "$dir/$file")
        now=${out%%$'\n'*}
        if [[ $now != "$v" ]]; then
            printf 'check: %s: LLVM 16.0.4 now says %s, the manifest records %s\n%s\n' "$file" "$now" "$v" "$out" >&2
            bad=$((bad + 1))
        elif [[ $v == fail && ${out#*$'\n'} != *"$expect"* ]]; then
            printf 'check: %s: LLVM rejects it, but not with "%s":\n%s\n' "$file" "$expect" "$out" >&2
            bad=$((bad + 1))
        elif [[ $v == pass ]]; then
            pass=$((pass + 1))
        else
            fail=$((fail + 1))
        fi
    done < <(rows)
    dups=$(rows | awk -F'\t' '{ print $1; print $3 }' | sort | uniq -d)
    if [[ -n $dups ]]; then
        echo "check: repeated sha256 or path: $dups" >&2
        bad=$((bad + 1))
    fi
    echo "admission: $pass pass and $fail fail rows agree with LLVM 16.0.4; $bad differ"
    [[ $bad -eq 0 && $pass -gt 0 ]]
    ;;
*)
    echo "usage: admission.sh admit FILE [EXPECTED] | check" >&2
    exit 2
    ;;
esac
