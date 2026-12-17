# llvmlean

Generic textual LLVM IR (`.ll`) and Apple AIR frontend, strict floating-point fast-math auditor, debug-location mapper, and non-associative Lean 4 expression-tree generator, packaged for Quickpack.

## Scope

`llvmlean` contains only generic LLVM IR / AIR analysis and lowering. Project-specific kernel lists, Lean contracts, and mutation fixtures live in consuming repositories.

- **`root.zig`**: Parses textual LLVM IR / AIR modules (`define`, `attributes #N`, basic blocks, CFG edges, `!DILocation`/`!DISubprogram`/`!DIFile`), rejects fast-math flags (`fast`, `contract`, `reassoc`, `afn`, `arcp`, `nnan`, `ninf`, `nsz`) and unsafe FP function attributes (`unsafe-fp-math`, `approx-func-fp-math`, `no-infs-fp-math`, `no-nans-fp-math`, `no-signed-zeros-fp-math`) in `precise` mode with instruction + `file:line:col` diagnostics, forwards non-escaped `alloca` `store`→`load` pairs only within the same basic block with no intervening store, call, or unknown write, models loop-carried `phi` / accumulator slots as step-function parameters while refusing unresolved branch-merge `phi` and cross-block slot loads fail-closed, lowers `select` explicitly, and emits non-associative Lean 4 `algebra` (`Arithmetic α`) or `expr_tree` (`ExprTree`) definitions.
- **`extract.zig`**: Spec-driven CLI (`extract <spec.json> <out-dir> <ir.ll>...`), standalone fast-math auditor (`--audit`), and instruction inventory (`--inventory`).
- **`dump.sh`**: Emits textual LLVM IR with `-gline-tables-only -ffp-contract=off`, defaulting to pre-`InstCombine` `-O0` (with optional `--mem2reg`).
- **`mutate.sh`**: Single-file exact-substring mutator for negative proof fixtures.
- **`category.rb`**: Instruction-category classifier for coverage reports.

## Testing

```bash
zig test tests.zig
ruby coverage.rb
ruby test-category.rb
bash test-cli.sh
```
