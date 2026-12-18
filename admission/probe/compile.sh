#!/usr/bin/env bash
# compile.sh MLX_CLONE: compile the scope-constant probe against MLX's defines.h at the pin, with
# MLX's flags, into admission/air/mlx_rms_looped_limit.mlxflags.ll. Then admit it with admission.sh.
set -euo pipefail
pin=266a9bd0145351e3c5f95b8341a576ca1d61f1b9
mlx=${1:?usage: compile.sh MLX_CLONE}
dir=$(cd -P "$(dirname "$0")/../.." && pwd)
out=$dir/admission/air/mlx_rms_looped_limit.mlxflags.ll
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
