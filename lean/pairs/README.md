# Vendored inputs of the claim generator

The claim generator (`lake exe l5-pairs`, `lake exe l5-claims`) reads only the files in this
folder and the kernels that `test-lean.sh` extracts from `admission/air`. `test-lean.sh` checks
the files against `SHA256SUMS` before it runs the generator.

| File | Source | sha256 |
|---|---|---|
| `rms_norm.json` | Quicksilver repository, `packages/quickproof/quicksilver/targets/bindings/rms_norm.json` at commit `c8a1cd1fdb07903a113966f575267a285892bb85` (quicksilver PR #391). The whole file, unchanged (git blob `7bdfef8e0ad36d2e42ab92aefdc316a0a5c14d5b`). | `f239e8fa2fd6824e24a75b274379ec5b5fa5af2256fb8bfe81fe26209d5e4613` |
| `quickdevice-catalog.zig.txt` | Quicksilver repository, `packages/quickdevice/src/probe.zig` at the same commit (git blob `7811d1b37f976c539b0ff620109a9d8adb9302fa`), lines 139-568 unchanged: the `CATALOG` array of device profiles. | `4a23aa6b44b856888111fca5a84a4e1b7bd2b91dd4e3f3d81fc5f21a75cb3323` |

To check the excerpt against its source, in a Quicksilver clone:

```bash
git show c8a1cd1fdb07903a113966f575267a285892bb85:packages/quickdevice/src/probe.zig | sed -n 139,568p | shasum -a 256
```

## What the generator reads from each file

- `rms_norm.json`: the entries whose QS kernel (`qs_kernel`) and MLX kernel (`mlx_host_name`)
  are both extracted. Today these are `qs_rms_norm_mlx_bf16` against `rms_loopedbfloat16` and
  `rmsbfloat16` (paths `looped`, `single_row_aligned`, `single_row_tail`), weighted and
  unweighted. The `f32` entries and `qs_rms_norm_bf16` are skipped and listed as skipped in the
  report.
- `quickdevice-catalog.zig.txt`: only the lines `.max_threads_per_group = <n>,`. All of them
  must give the same number, which is the device's maximum threads per threadgroup; any other
  form of such a line, or none, fails. This is a text read of Zig source. The clean replacement
  is a JSON export of the device profile from quickdevice.
