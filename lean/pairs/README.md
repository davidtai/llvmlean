# Vendored inputs of the claim generator

The claim generator (`lake exe l5-pairs`, `lake exe l5-claims`) reads only the files in this
folder and the kernels that `test-lean.sh` extracts from `admission/air`. `test-lean.sh` checks
the files against `SHA256SUMS` before it runs the generator.

| File | Source | sha256 |
|---|---|---|
| `rms_norm.json` | Quicksilver repository, `packages/quickproof/quicksilver/targets/bindings/rms_norm.json` at commit `c8a1cd1fdb07903a113966f575267a285892bb85` (quicksilver PR #391). The whole file, unchanged (git blob `7bdfef8e0ad36d2e42ab92aefdc316a0a5c14d5b`). | `f239e8fa2fd6824e24a75b274379ec5b5fa5af2256fb8bfe81fe26209d5e4613` |
| `quickdevice-probe.json` | The output of `zig build quickdevice && ./zig-out/bin/quickdevice probe --json --no-overlay` at Quicksilver commit `04f80af7d805d92d14ff10e0578252eafc10f173`, run once on the device, unchanged (git blob `e22d1d0e5ab5163cee38f803934af30eede8fe8c`). Device `apple-m5-max` (Apple M5 Max, apple10, Metal 4.1); `max_threads_per_group` 1024 with provenance `metal`. | `c0f8f8d286c02c0ff663ec6b127c4f35e12f1182b09679723cc4b364196ae6ba` |

## What the generator reads

- Each `<family>.json` is the launch binding of one op family (the file's stem). The generator
  uses the entries whose QS kernel (`qs_kernel`) and MLX kernel (`mlx_host_name`) are both
  extracted. Each (QS kernel, MLX kernel) is one pair, with id `<qs kernel>__<mlx AIR function
  name>`. Today these are `qs_rms_norm_mlx_bf16__rms_loopedbfloat16` (entry `looped`) and
  `qs_rms_norm_mlx_bf16__rmsbfloat16` (entries `single_row_aligned` and `single_row_tail`),
  weighted and unweighted. The `f32` entries and `qs_rms_norm_bf16` are skipped and listed as
  skipped in the report.
- A pair's claimed scope is the union of its entries' domains. The scope constant (4096 for
  RMSNorm) is MLX's `RMS_LOOPED_LIMIT`, measured by running the admitted probe kernel
  (`admission/probe/`, `admission/air/mlx_rms_looped_limit.mlxflags.ll`) in the interpreter
  (`Binding.scopeLimit`). The literal the domains state must equal it; otherwise every variant
  is UNSUPPORTED, naming both.
- Pair ids: `<qs kernel>__<mlx AIR function name>`, and `<qs kernel>_op<N>__<mlx AIR function
  name>` for a homology switch-arm entry (`<qs kernel>[op=<N>:<name>]`). Any byte outside
  `[A-Za-z0-9_]` is written `_x` and two lowercase hex digits (`Binding.pairId`). A duplicate
  id, or one that does not start with a letter, refuses the run.
- `quickdevice-probe.json`: the device identity and `max_threads_per_group`, which must have
  provenance `metal` (measured on the device). A missing file or field, or another provenance,
  fails. The `lsize` bound of a pair is the minimum of this device maximum and the kernels'
  declared `air.max_work_group_size` (the RMSNorm kernels declare none).
