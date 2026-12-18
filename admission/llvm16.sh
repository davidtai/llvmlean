#!/usr/bin/env bash
# Prints the bin directory of the pinned LLVM 16.0.4 release (admission/llvm-16.0.4.txt).
#
# LLVM16_BIN may name an unpacked copy of that release; its llvm-as must report 16.0.4.
# Otherwise the tarball in .llvm-cache/download/ must have the pinned sha256, and llvm-as is
# extracted from it once. `--fetch` downloads the tarball first if it is missing.
set -euo pipefail
dir=$(cd -P "$(dirname "$0")/.." && pwd)
pin=$dir/admission/llvm-16.0.4.txt
url=$(awk '$1 == "url" { print $2 }' "$pin")
want=$(awk '$1 == "sha256" { print $2 }' "$pin")

is_16_0_4() {
    "$1/llvm-as" --version | grep -q 'LLVM version 16.0.4' || {
        echo "llvm16: $1/llvm-as is not LLVM 16.0.4" >&2
        exit 1
    }
}

if [[ -n ${LLVM16_BIN:-} ]]; then
    is_16_0_4 "$LLVM16_BIN"
    echo "$LLVM16_BIN"
    exit 0
fi
cache=$dir/.llvm-cache
tarball=$cache/download/${url##*/}
if [[ ${1:-} == --fetch && ! -f $tarball ]]; then
    mkdir -p "$cache/download"
    curl -fsSL --retry 3 "$url" -o "$tarball.part"
    mv "$tarball.part" "$tarball"
fi
if [[ ! -f $tarball ]]; then
    echo "llvm16: $tarball is missing (run llvm16.sh --fetch, or set LLVM16_BIN)" >&2
    exit 1
fi
got=$(shasum -a 256 "$tarball" | awk '{ print $1 }')
if [[ $got != "$want" ]]; then
    echo "llvm16: $tarball has sha256 $got, pinned $want" >&2
    exit 1
fi
top=${url##*/}
top=${top%.tar.xz}
# The binaries are extracted once, with their sha256 recorded at extraction; a copy that no
# longer matches is extracted again from the checked tarball.
stamp=$cache/$want/bin.sha256
if [[ ! -f $stamp ]] || ! (cd "$cache/$want" && shasum -a 256 -c bin.sha256 >/dev/null 2>&1); then
    rm -rf "$cache/$want" "$cache/$want.tmp"
    mkdir -p "$cache/$want.tmp"
    tar -xJf "$tarball" -C "$cache/$want.tmp" "$top/bin/llvm-as" "$top/bin/llvm-dis"
    mv "$cache/$want.tmp/$top" "$cache/$want"
    rmdir "$cache/$want.tmp"
    (cd "$cache/$want" && shasum -a 256 bin/llvm-as bin/llvm-dis >bin.sha256)
fi
is_16_0_4 "$cache/$want/bin"
echo "$cache/$want/bin"
