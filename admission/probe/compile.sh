#!/usr/bin/env bash
# compile.sh MLX_CLONE: compile the scope-constant probe against MLX's defines.h at the pin, with
# MLX's flags, into admission/air/mlx_rms_looped_limit.mlxflags.ll. Then admit it with admission.sh.
set -euo pipefail
mlx=${1:?usage: compile.sh MLX_CLONE}
dir=$(cd -P "$(dirname "$0")/../.." && pwd)
rel=admission/air/mlx_rms_looped_limit.mlxflags.ll
out=$dir/$rel
# The MLX commit is the probe's row in admission/pins.tsv.
pin=$(awk -F '\t' -v p="$rel" '$1 == p { print $3 }' "$dir/admission/pins.tsv")
[[ $pin =~ ^[0-9a-f]{40}$ ]] || { echo "compile.sh: no 40-digit pin for $rel in admission/pins.tsv" >&2; exit 1; }
tmp=/tmp/llvmlean-probe
rm -rf "$tmp"
mkdir -p "$tmp"
git -C "$mlx" archive "$pin" mlx/backend/metal/kernels/defines.h | tar -x -C "$tmp"
cp "$dir/admission/probe/rms_looped_limit.metal" "$tmp/"
(
    cd "$tmp"
    env -u MACOSX_DEPLOYMENT_TARGET xcrun -sdk macosx metal -x metal -Wall -Wextra -fno-fast-math \
        -Wno-c++17-extensions -Wno-c++20-extensions -Wmetal-addr-spaces -I. -S -emit-llvm \
        rms_looped_limit.metal -o probe.ll
)
cp "$tmp/probe.ll" "$out"
rm -rf "$tmp"
if grep -nE '/(Users|home)/' "$out"; then
    echo "compile.sh: a user path entered $out" >&2
    exit 1
fi
(cd "$dir" && shasum -a 256 admission/air/mlx_rms_looped_limit.mlxflags.ll)
