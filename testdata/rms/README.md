# RMSNorm test fixtures

These are compiler output, not AIR. Clang 22.1.8 (from Zig 0.17.1) lowered the kernels through a Metal-subset shim, with `-O2 -g0 -fno-vectorize -fno-slp-vectorize -fno-fast-math`. The fixtures are used to test the translator and the interpreter. The ModuleID and source_filename lines were shortened.

| File | Source | `-ffp-contract` |
|---|---|---|
| `qs_rms_bf16.contract-off.ll` | quicksilver `src/metal/qs_ops.metal` `qs_rms_norm_mlx_bf16` (commit 6a8bbbb9, sha256 29867a30…) | off |
| `qs_rms_bf16.contract-on.ll` | same | on (contains `llvm.fmuladd`, an opaque operation) |
| `mlx_rms_bf16.contract-off.ll` | MLX `mlx/backend/metal/kernels/rms_norm.metal` `rms_single_row` and `rms_looped` for bf16 (commit 266a9bd0, sha256 b2e04e37…) | off |
| `mlx_rms_bf16.contract-on.ll` | same | on |

The laptop compiler emits no `!air.kernel` metadata. The `!air.kernel` block at the end of each file was written by hand, following the AIR layout of the dxmt and Modular emitters, and marked so in the file's first line. Replace these files with real AIR fixtures when those exist.

MLX is MIT licensed, Copyright © 2023 Apple Inc.
