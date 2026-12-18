# Vendored inputs of the claim generator

The vendored inputs are Lean modules. Their producers write typed Lean source that builds
values of llvmlean's input structures (`Llvmlean.Export`), and the Lean compiler is their only
reader: a missing, duplicate or unknown field, an unknown constructor, or another schema than
the one llvmlean reads is a compile error (`Vendored.lean` imports them and checks each module's
schema with `rfl`). Strings are string literals inside the values, floats are exact bit
patterns (so `-0.0` keeps its sign), and naturals are Nat literals. llvmlean reads no JSON.

At run time the claim generator (`lake exe l5-pairs`, `lake exe l5-claims`) checks this folder
against the compiled modules (`Binding.loadPlans`): it holds exactly the files `SHA256SUMS`
lists (and this README), each a regular file (a symlink, a FIFO or a directory in its place is
refused) with that sha256, and those files are exactly the modules the compiled inputs come
from. `test-lean.sh` also checks the sums before it runs the generator. Beyond this folder the
generator reads the kernels that `test-lean.sh` extracts from `admission/air` and the scope
probe's admission records (`admission/manifest.tsv`, `admission/pins.tsv`).

| File | Source | sha256 |
|---|---|---|
| `RmsNorm.lean` | Quicksilver repository, `packages/quickproof/quicksilver/targets/bindings/rms_norm.lean` at commit `815d807` of branch `lean2/binding-lean-export` (to be replaced by its merge commit): the binding export `homology/generate.py --binding-exports-only --write-binding-exports` writes from the binding `targets/bindings/rms_norm.json`. The whole file, unchanged (git blob `080a9b58505e9f7c0935839751152196ceb1024d`). The export records its source binding and that binding's sha256 (`88aa5c80fcbd8b69af4055d8eddf020bbcea69433fa9b4a55d19eb2633ced61a`). | `9f3882be8bdbe9d198a79117db06eb1fccfb29036def180e6120f2c2f75bca73` |
| `Device.lean` | Quicksilver repository, `packages/quickdevice/src/testdata/probe-apple-m5-max.lean` at the same commit: what `quickdevice probe --lean` renders from the values of the device probe `quickdevice probe --json --no-overlay` measured once at Quicksilver commit `04f80af7d805d92d14ff10e0578252eafc10f173` (sha256 `c0f8f8d286c02c0ff663ec6b127c4f35e12f1182b09679723cc4b364196ae6ba`). quickdevice's unit test renders those values and checks this file byte for byte (git blob `b8b568f367f38b05e75081f896a6fd541e94fdf0`). Device `apple-m5-max` (Apple M5 Max, apple10, Metal 4.1); `max_threads_per_group` 1024 with provenance `metal`. | `7352854dd645c1a08cebeaa1219ea37e833a88015e2e9ba230c2ec0486ab5792` |

## What the generator reads

- Each binding export module (`<Family>.lean`, namespace `Bindings.<Family>`, value
  `exported : Llvmlean.Binding.Export`, schema `quicksilver/homology-binding-lean/v1`) is the
  binding of one op family; `Vendored.exports` lists them. Its `source` must be
  `targets/bindings/<family>.json`, which names its module file (`rms_norm` → `RmsNorm.lean`).
  Quicksilver's `homology/generate.py` owns the binding grammar and exports the parse trees as
  values of the closed type `Llvmlean.Expr.Ex`: `num`, `var`, `neg`, `binop` (`+ - * / %`),
  `call` (`min`, `max`, `ceil`), `cmp` (`== != < <= > >=`), `and`, `disjoint`; the operators are
  closed types too. The generator parses no binding text. Its `sourceSha256` must be a sha256
  and its `family` (the homology family, `norm_rope_softmax` here) non-empty, and no entry,
  variant, buffer or scalar name may be listed twice; anything else refuses the run.
- A name a tree reads must be `p.<shape field>`, `scope_limit`, or a builtin of the entry: the
  QS argument a builtin row names, read by the row's role through the one table of builtins
  (`Binding.builtinField`: `threadgroup_position_in_grid` is the shape's `tgid`,
  `threads_per_threadgroup` its `lsize`); any other name makes the case UNSUPPORTED. `%` takes a
  positive divisor only, where Lean's `%` and the exporter's floor mod agree; a negative one is
  an evaluation failure, which makes the case UNSUPPORTED, naming the expression. Every integer a
  variant states (each `num` and each constant buffer's length) must be below `2^(w-1)`, the
  signed bound of the widest integer type of the two kernels' parameters and the QS struct
  members (`w` = 32 here, so below 2^31), else the variant is UNSUPPORTED, naming the value and
  the bound; a constant buffer longer than the element count of the case's float buffers
  (`M * H`) makes the case UNSUPPORTED.
- The generator uses the entries whose QS kernel and MLX kernel (`mlxHostName`) are both
  extracted. Each (QS kernel, MLX kernel) is one pair, with id `<qs kernel>__<mlx AIR function
  name>`. Today these are `qs_rms_norm_mlx_bf16__rms_loopedbfloat16` (entry `looped`) and
  `qs_rms_norm_mlx_bf16__rmsbfloat16` (entries `single_row_aligned` and `single_row_tail`),
  weighted and unweighted. The `f32` entries and `qs_rms_norm_bf16` are skipped and listed as
  skipped in the report.
- A pair's claimed scope is the union of its entries' domains. A shape is outside it only when
  every domain evaluates to false; a domain that does not evaluate (an unknown name, a division
  by zero) makes the shape a case, UNSUPPORTED and naming the domain. The MLX-order single-row
  domains state `lsize * 4 >= p.H`, the region where QS's loop runs once; a case with
  `lsize * 4 < H` is outside the claimed scope, and since it lies inside the pair's launch
  region (the domains without their builtin atoms, `Cases.launchRegion`) it is still run and
  its outcome, with its first difference, is kept in the report as information. The scope
  constant (4096 for RMSNorm) is MLX's `RMS_LOOPED_LIMIT`, measured by running the admitted probe
  kernel (`admission/probe/`, `admission/air/mlx_rms_looped_limit.mlxflags.ll`) in the
  interpreter (`Binding.scopeLimit`). The `num` literal the domain trees compare `p.H` with must
  equal it; otherwise every variant is UNSUPPORTED, naming both. The report names the
  constant's source from the probe module's `pass` row in `admission/manifest.tsv` (its bytes
  must have that sha256) and its row in `admission/pins.tsv` (repository, commit, source file).
- A switch-arm entry key must have a strict-decimal arm number: a key with `[op=` and no
  `[op=<N>:` refuses the run.
- Pair ids: `<qs kernel>__<mlx AIR function name>`, and `<qs kernel>_op<N>__<mlx AIR function
  name>` for a homology switch-arm entry (`<qs kernel>[op=<N>:<name>]`). Any byte outside
  `[A-Za-z0-9_]` is written `_x` and two lowercase hex digits (`Binding.pairId`). A duplicate
  id, or one that does not start with a letter, refuses the run.
- `Device.lean` (value `QuickdeviceProbe.profile : Llvmlean.Binding.Device`, schema
  `quickdevice/probe-lean/v1`): the device identity and `max_threads_per_group`, which must be
  from 1 to 2^16 and have provenance `metal` (measured on the device); another provenance fails.
  The `lsize` bound of a pair is the minimum of this device maximum and the kernels' declared
  `air.max_work_group_size` (the RMSNorm kernels declare none). The export has no device-fact
  preconditions; the device facts enter only through this bound.

## What the generator writes

`l5-claims` writes, from the same in-memory records: the theorems (`Gen/Proofs/`), the Lean
modules `Gen/Manifest.lean` (manifest rows) and `Gen/Report.lean` (evaluated cases, scope
sources) that `L5Test` imports, and the outputs `theorems.json` (the proof-gate manifest) and
`l5-report.json`. llvmlean never reads the JSON outputs back.
