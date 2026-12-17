# Admitted AIR modules

These are whole modules exactly as Apple's Metal compiler wrote them (`metal 32023.921`, `metalfe-32023.921.6`, target `air64_v29-apple-macosx27.2.0`), with `-S -emit-llvm`. Nothing was edited after compilation. They are the proof inputs of the RMSNorm slice.

| File | Source | Flags |
|---|---|---|
| `mlx_rms_norm.mlxflags.ll` | MLX `mlx/backend/metal/kernels/rms_norm.metal` at 266a9bd01 | MLX |
| `mlx_rms_norm.qsflags.ll` | the same | QS |
| `qs_ops.mlxflags.ll` | quicksilver `src/metal/qs_ops.metal` at 6a8bbbb | MLX |
| `qs_ops.qsflags.ll` | the same | QS |

- MLX flags: `-x metal -Wall -Wextra -fno-fast-math -Wno-c++17-extensions -Wno-c++20-extensions -Wmetal-addr-spaces`.
- QS flags: `-std=metal3.2 -O2 -fmetal-math-mode=safe`.

Each source was compiled from its repository root, with a relative file name and `-I.`, so no local path enters the module. The compiler still writes an absolute source path into `!air.source_file_name`; the sources were exported to a temporary directory for that reason.

The RMSNorm kernels: `rmsbfloat16` (`rms_single_row<bfloat16_t>`) and `rms_loopedbfloat16` in the MLX modules, `qs_rms_norm_mlx_bf16` in the QS modules. The two flag sets give the same kernel bodies; only the Metal language version differs (4.1 against 3.2).

`admission/manifest.tsv` records each file's sha256 with LLVM 16.0.4's verdict (`pass`).

MLX is MIT licensed, Copyright © 2023 Apple Inc.
