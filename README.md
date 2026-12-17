# llvmlean

Translates one whole LLVM IR (or Apple AIR) function into a Lean value, and runs it in Lean. Packaged for Quickpack.

The translation is exact or it fails. Each accepted LLVM construct prints as one Lean constructor with the same operands, types and flags. Anything outside the accepted subset is an error with `file:line`. That includes an unknown instruction, flag, callee, metadata kind, attribute or constant. Nothing is dropped, rewritten or approximated.

## Parts

- **`translate.zig`**: `.ll` function to a Lean `Llvmlean.Func`. The accepted subset:
  - integer arithmetic and `icmp` with their poison flags (`nuw`, `nsw`, `exact`, `disjoint`, `nneg`, `samesign`);
  - `fadd fsub fmul fdiv fneg` on `float` and `bfloat`, with no fast-math flags;
  - casts, `select`, `phi`;
  - `load`, `store` and `getelementptr` in address spaces 0-3;
  - `extractelement` and `insertelement`;
  - `br` and `ret void`;
  - calls to the listed primitives only: `air.simd_sum.f32`, `air.simd_broadcast.f32`, `air.rsqrt.f32`, `air.wg.barrier`, and `llvm.fmuladd.f32` (its own opaque operation, since the compiler may fuse it or not).
  - Parameter binding comes from the function's `!air.kernel` entry only. Each parameter is either a buffer (`air.location_index` slot, address space, access) or one scalar `uint` builtin: `threadgroup_position_in_grid`, `thread_index_in_threadgroup` / `thread_position_in_threadgroup`, `threads_per_threadgroup`, `thread_index_in_simdgroup` or `simdgroup_index_in_threadgroup`. A missing entry, a missing or repeated parameter, or an unknown key fails. The layout follows two open AIR emitters (dxmt, Modular); real Apple compiler output is the authority once available.
- **`lean/Llvmlean/Ir.lean`**: the Lean syntax of that subset.
- **`lean/Llvmlean/Sem.lean`**: an interpreter for one threadgroup.
  - Integers follow LLVM exactly, including poison.
  - Floats live in a `FloatModel` (a carrier and monadic operations, each given the instruction's `InstLoc`). In the `Free` model, values are terms over the inputs (`FT = node Head args`). Every operation and every rounding point (`fpext`, `fptrunc`) is a node, so two kernels have equal terms only if they compute the same operations in the same order with the same rounding points.
  - Apple primitives and `fmuladd` are opaque operations of the model.
  - Errors carry the thread and the `InstLoc`.
  - A run fails instead of guessing on any of these: poison stored, branched on or used as an address; an out-of-bounds or misaligned access; a read of uninitialized threadgroup memory; a data race; a barrier or simdgroup collective that is not reached uniformly.
- **`root.zig`**: module scanner and `!dbg` locations.
- **`extract.zig`**: the CLI:
  - `--lean <ir.ll> <function> <lean-def-name>`;
  - `--audit [--fn NAME] <ir.ll>...`: passes only if every function (or the named one) translates. It is the translator, so there is one gate on what the IR may contain;
  - `--inventory <ir.ll>...`.
- **`dump.sh`**, **`mutate.sh`**, **`category.rb`**: IR emission, mutation fixtures, and the instruction classifier.
- **`testdata/rms`**: RMSNorm kernels (QS `qs_rms_norm_mlx_bf16`; MLX `rms_single_row` and `rms_looped` for bf16), lowered by clang 22.1.8 through a Metal-subset shim at `-O2`. This is not AIR.

## Testing

```bash
zig test tests.zig       # per-rule tests: expected term, a mutation that changes it, rejections
ruby coverage.rb         # line coverage of root.zig, translate.zig, extract.zig (>= 95%)
bash test-cli.sh         # CLI, audit, and IR mutations that must change the Lean term
ruby test-category.rb
bash test-lean.sh        # translate the RMSNorm fixtures and evaluate them in Lean 4.32.2
```
