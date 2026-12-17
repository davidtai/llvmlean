#!/usr/bin/env bash
# Compile C, C++, or Zig source to textual LLVM IR (.ll) with debug info and
# strict floating-point contraction disabled. Defaults to pre-InstCombine -O0 IR
# so LLVM does not reorder commutative FP operands.
set -euo pipefail

lang=cpp
opt_level=0
target=""
mcpu=""
mem2reg=0
extra=()
source=""

while [[ $# -gt 0 ]]; do
    case "$1" in
        --lang) lang=$2; shift 2 ;;
        --opt) opt_level=$2; shift 2 ;;
        --target) target=$2; shift 2 ;;
        --mcpu) mcpu=$2; shift 2 ;;
        --mem2reg) mem2reg=1; shift ;;
        -I|-D) extra+=("$1" "$2"); shift 2 ;;
        --flag) extra+=("$2"); shift 2 ;;
        -*) echo "Unknown option: $1" >&2; exit 2 ;;
        *) source=$1; shift ;;
    esac
done
[[ -n $source ]] || { echo 'usage: dump.sh [--lang c|cpp|zig] [--opt 0|1|2] [--target TRIPLE] [--mcpu CPU] [--mem2reg] [-I DIR] [-D DEF] [--flag FLAG] SOURCE' >&2; exit 2; }

# Prefer system Apple Clang on macOS if a minimal toolchain clang shadows it.
clang_bin=clang
clangxx_bin=clang++
if [[ $(uname -s) == Darwin && -x /usr/bin/clang && -x /usr/bin/clang++ ]]; then
    clang_bin=/usr/bin/clang
    clangxx_bin=/usr/bin/clang++
fi

emit_ir() {
    case "$lang" in
        c|cpp)
            local cc=$clangxx_bin
            local std_flag="-std=c++17"
            if [[ $lang == c ]]; then
                cc=$clang_bin
                std_flag="-std=c11"
            fi
            local args=("$std_flag" "-O$opt_level" "-gline-tables-only" "-ffp-contract=off" "-S" "-emit-llvm" "-o" "-")
            if [[ $mem2reg == 1 && $opt_level == 0 ]]; then
                args+=("-Xclang" "-disable-O0-optnone")
            fi
            if [[ -n $target ]]; then
                args+=("-target" "$target")
            fi
            if [[ -n $mcpu ]]; then
                args+=("-mcpu=$mcpu")
            fi
            if [[ ${#extra[@]} -gt 0 ]]; then
                args+=("${extra[@]}")
            fi
            if [[ -n $target && $target == nvptx* ]]; then
                zig c++ "${args[@]}" "$source"
            else
                "$cc" "${args[@]}" "$source"
            fi
            ;;
        zig)
            local tmp
            tmp=$(mktemp -d)
            trap 'rm -rf "$tmp"' RETURN
            local args=("build-obj" "-fno-emit-bin" "-femit-llvm-ir=$tmp/out.ll")
            if [[ $opt_level != 0 ]]; then
                args+=("-OReleaseSafe")
            fi
            if [[ -n $target ]]; then
                args+=("-target" "$target")
            fi
            if [[ -n $mcpu ]]; then
                args+=("-mcpu=$mcpu")
            fi
            if [[ ${#extra[@]} -gt 0 ]]; then
                args+=("${extra[@]}")
            fi
            zig "${args[@]}" "$source"
            cat "$tmp/out.ll"
            ;;
        *)
            echo "Unsupported language: $lang" >&2
            exit 2
            ;;
    esac
}

if [[ $mem2reg == 1 ]]; then
    opt_bin=$(command -v opt || true)
    [[ -n $opt_bin ]] || { echo "opt not found on PATH for --mem2reg" >&2; exit 1; }
    emit_ir | "$opt_bin" -passes=mem2reg -S -o -
else
    emit_ir
fi
