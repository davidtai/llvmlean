# RMSNorm AIR fixtures

These kernels were compiled by Apple's metal compiler (`metal 32023.921`, target `air64-apple-darwin27.2.0`) to textual AIR (`-S -emit-llvm`). Sources: MLX `mlx/backend/metal/kernels/rms_norm.metal` at commit 266a9bd01, and quicksilver `src/metal/qs_ops.metal` at commit 6a8bbbb.

| File | Kernels | Flags |
|---|---|---|
| `mlx_rms_norm.mlxflags.ll` | `rmsbfloat16` (`rms_single_row<bfloat16_t>`), `rms_loopedbfloat16` | MLX: `-x metal -Wall -Wextra -fno-fast-math -Wno-c++17-extensions -Wno-c++20-extensions -Wmetal-addr-spaces` |
| `qs_rms_norm.mlxflags.ll` | `qs_rms_norm_mlx_bf16` | MLX flags |
| `mlx_rms_norm.qsflags.ll`, `qs_rms_norm.qsflags.ll` | same | QS: `-std=metal3.2 -O2 -fmetal-math-mode=safe` |

The two flag sets produce the same kernel bodies; only the Metal language version differs (4.1 against 3.2).

`extract.rb` cut each file from the full compiled module. It keeps the named kernels and everything they reach: named types, globals, declarations, attribute groups, numbered metadata, and the `!air.kernel` entries for those kernels. It also keeps `!air.version`, `!air.language_version` and `!air.compile_options`. Other functions are dropped, and strings that held a path keep only the file name. The sha256 of each full module was:

| Module | sha256 |
|---|---|
| `mlx_rms_norm.mlxflags.ll` | `a804f250d50caeeb02e855fa434a8c7254c5dd088b23c7c2451d3d130f51fb45` |
| `mlx_rms_norm.qsflags.ll` | `d464df92b23c6173360c5f28caec52ffae3e76d16501758f5e32197460d4b91b` |
| `qs_ops.mlxflags.ll` | `3be142b4023cb06721101f3eeaf63fbc302a3bd8d9b7213ec3e503c53c827a0c` |
| `qs_ops.qsflags.ll` | `feefe5fbb0c203dd0277793c48c6f535bd2ac5cdf02437c7ba5b790e5f5a8fc3` |

MLX is MIT licensed, Copyright © 2023 Apple Inc.
