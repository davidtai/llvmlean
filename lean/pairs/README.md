# Vendored inputs of the claim generator

The claim generator (`lake exe l5-pairs`, `lake exe l5-claims`) reads only the files in this
folder, the kernels that `test-lean.sh` extracts from `admission/air`, and the scope probe's
admission records (`admission/manifest.tsv`, `admission/pins.tsv`). `test-lean.sh` checks the
files against `SHA256SUMS` before it runs the generator.

Every input is read under the rules of `Llvmlean.Input`: only a regular file is read (a
symlink, a FIFO or a directory in its place is refused), and a number read from text is strict
decimal (no `_`, no leading zero).

| File | Source | sha256 |
|---|---|---|
| `rms_norm.parsed.json` | Quicksilver repository, `packages/quickproof/quicksilver/targets/bindings/rms_norm.parsed.json` at commit `2368e5be7012fd2c01aa9c8772dfe8c4fa5343fa` (quicksilver PR #391): the parse trees `homology/generate.py` exports from the binding `targets/bindings/rms_norm.json`. The whole file, unchanged (git blob `879e74ae8f7d27c538bb293679ac9537e00f916c`). The export records its source binding and that binding's sha256 (`3afe51520df52f9b0e01cfcd345bd912c5c0ea96b11f8a096cb8c8b69d4edb06`). | `2bb5cfbd3628e56d9db8debcd5f4d75d191f7610bfe54b768a2b87291038557e` |
| `quickdevice-probe.json` | The output of `zig build quickdevice && ./zig-out/bin/quickdevice probe --json --no-overlay` at Quicksilver commit `04f80af7d805d92d14ff10e0578252eafc10f173`, run once on the device, unchanged (git blob `e22d1d0e5ab5163cee38f803934af30eede8fe8c`). Device `apple-m5-max` (Apple M5 Max, apple10, Metal 4.1); `max_threads_per_group` 1024 with provenance `metal`. | `c0f8f8d286c02c0ff663ec6b127c4f35e12f1182b09679723cc4b364196ae6ba` |

## What the generator reads

- Each `<family>.parsed.json` is the binding export of one op family (the family is the file
  name without `.parsed.json`); any other vendored `*.json` but the device profile refuses the
  run. Quicksilver's `homology/generate.py` owns the binding grammar and exports the parse
  trees (schema `quicksilver/homology-binding-parsed/v1`); the generator reads the trees into a
  closed type (`Llvmlean.Expr`) and evaluates them. It parses no binding text. The node set is
  closed: `num`, `ident`, `neg`, `binop` (`+ - * / %`), `call` (`min`, `max`, `ceil`), `cmp`
  (`== != < <= > >=`), `and`, `disjoint`. An unknown node, key or operator, at any level of the
  export, refuses the run (`Binding.checkSchema`). The export's `family` (the homology family,
  `norm_rope_softmax` here) must be a non-empty string, and its `source` must be the binding of
  the file's family (`targets/bindings/rms_norm.json` for `rms_norm.parsed.json`). A name a
  tree reads must be `p.<shape field>`, `tgid` or `scope_limit` where it is evaluated; any
  other name makes the case UNSUPPORTED. `%` takes a positive divisor only, where Lean's `%`
  and the exporter's floor mod agree; a negative one is an evaluation failure, which makes the
  case UNSUPPORTED, naming the expression. Every integer a variant states (each `num` and each
  `const_buffer.len`) must be below `2^(w-1)`, the signed bound of the widest integer type of
  the two kernels' parameters and the QS struct members (`w` = 32 here, so below 2^31), else
  the variant is UNSUPPORTED, naming the value and the bound; a `const_buffer.len` above the element
  count of the case's float buffers (`M * H`) makes the case UNSUPPORTED.
- The generator uses the entries whose QS kernel (`qs_kernel`) and MLX kernel (`mlx_host_name`)
  are both extracted. Each (QS kernel, MLX kernel) is one pair, with id `<qs kernel>__<mlx AIR
  function name>`, and has its own launch alignment (the largest any access or parameter of its
  two kernels requires). `test-lean.sh` extracts every RMSNorm kernel the export names. Today
  the pairs are `qs_rms_norm_mlx_bf16__rms_loopedbfloat16` (entry `looped`),
  `qs_rms_norm_mlx_bf16__rmsbfloat16` (entries `single_row_aligned` and `single_row_tail`),
  `qs_rms_norm_mlx_f32__rms_loopedfloat32` and `qs_rms_norm_mlx_f32__rmsfloat32`, weighted and
  unweighted. An entry whose kernel the extractor refuses is an UNSUPPORTED pair in the report,
  with the extractor's message (`Gen.refusedKernels`): today the QS-order kernels
  `qs_rms_norm_bf16` (its `shufflevector` is not in the meaning table) and `qs_rms_norm_f32`
  (`@air.fma.f32` is not a listed primitive).
- Element types come from the inputs: a buffer's from its `air.arg_type_name` in the kernel's
  metadata (`Binding.floatTy`), a `const_buffer`'s from the export's `dtype` through the one
  dtype table (`Binding.dtypeTable`: `bfloat16_t`, `float`). An unknown dtype, or a dtype that is
  not the element type of the QS argument it stands for, makes the variant UNSUPPORTED.
- A pair's claimed scope is the union of its entries' domains. A shape is outside it only when
  every domain evaluates to false; a domain that does not evaluate (an unknown name, a division
  by zero) makes the shape a case, UNSUPPORTED and naming the domain. The scope constant (4096
  for RMSNorm) is MLX's `RMS_LOOPED_LIMIT`, measured by running the admitted probe kernel
  (`admission/probe/`, `admission/air/mlx_rms_looped_limit.mlxflags.ll`) in the interpreter
  (`Binding.scopeLimit`). The `num` literal the domain trees compare `p.H` with must equal it;
  otherwise every variant is UNSUPPORTED, naming both. The report names the constant's source
  from the probe module's `pass` row in `admission/manifest.tsv` (its bytes must have that
  sha256) and its row in `admission/pins.tsv` (repository, commit, source file).
- A switch-arm entry key must have a strict-decimal arm number: a key with `[op=` and no
  `[op=<N>:` refuses the run.
- Pair ids: `<qs kernel>__<mlx AIR function name>`, and `<qs kernel>_op<N>__<mlx AIR function
  name>` for a homology switch-arm entry (`<qs kernel>[op=<N>:<name>]`). Any byte outside
  `[A-Za-z0-9_]` is written `_x` and two lowercase hex digits (`Binding.pairId`). A duplicate
  id, or one that does not start with a letter, refuses the run.
- `quickdevice-probe.json`: the device identity and `max_threads_per_group`, which must have
  provenance `metal` (measured on the device). A missing file or field, or another provenance,
  fails. The `lsize` bound of a pair is the minimum of this device maximum and the kernels'
  declared `air.max_work_group_size` (the RMSNorm kernels declare none). The export has no
  device-fact preconditions; the device facts enter only through this bound.
