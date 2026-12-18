# Admitted AIR modules

These are whole modules exactly as Apple's Metal compiler wrote them (`metal 32023.921`, `metalfe-32023.921.6`, target `air64_v29-apple-macosx27.2.0`), with `-S -emit-llvm`. Nothing was edited after compilation. They are the proof inputs of the RMSNorm slice.

| File | Source | Flags |
|---|---|---|
| `mlx_rms_norm.mlxflags.ll` | MLX `mlx/backend/metal/kernels/rms_norm.metal` at 266a9bd01 | MLX |
| `mlx_rms_norm.qsflags.ll` | the same | QS |
| `qs_ops.mlxflags.ll` | quicksilver `src/metal/qs_ops.metal` at 6a8bbbb | MLX |
| `qs_ops.qsflags.ll` | the same | QS |
| `mlx_rms_looped_limit.mlxflags.ll` | `admission/probe/rms_looped_limit.metal` with MLX `mlx/backend/metal/kernels/defines.h` at 266a9bd01 | MLX |

- MLX flags: `-x metal -Wall -Wextra -fno-fast-math -Wno-c++17-extensions -Wno-c++20-extensions -Wmetal-addr-spaces`.
- QS flags: `-std=metal3.2 -O2 -fmetal-math-mode=safe`.

Each source was compiled from its repository root, with a relative file name and `-I.`, so no local path enters the module. The compiler still writes an absolute source path into `!air.source_file_name`; the sources were exported to a temporary directory for that reason.

The RMSNorm kernels: `rmsbfloat16` (`rms_single_row<bfloat16_t>`) and `rms_loopedbfloat16` in the MLX modules, `qs_rms_norm_mlx_bf16` in the QS modules. The two flag sets give the same kernel bodies; only the Metal language version differs (4.1 against 3.2).

The scope probe `rms_looped_limit_probe` stores MLX's `RMS_LOOPED_LIMIT` (a `constexpr int` in `defines.h`) to `out[0]`. The claim generator runs it in llvmlean's interpreter to get the boundary between MLX's `rms_single_row` and `rms_looped`, so the value comes from MLX through the Metal compiler, LLVM's admission and the interpreter, and no header text is read. `admission/probe/compile.sh MLX_CLONE` rebuilds it: it exports `defines.h` from the clone's git at the pin into `/tmp/llvmlean-probe`, compiles there with relative paths and the MLX flags, and refuses an output that holds a user path. The compiler is `env -u MACOSX_DEPLOYMENT_TARGET xcrun -sdk macosx metal`.

`admission/manifest.tsv` records each file's sha256 with LLVM 16.0.4's verdict (`pass`).

MLX is MIT licensed, Copyright © 2023 Apple Inc.
