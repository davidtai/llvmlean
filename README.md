# llvmlean

Translates one whole LLVM IR (or Apple AIR) function into a Lean value, and runs it in Lean. Packaged for Quickpack.

The translation is exact or it fails. Each accepted LLVM construct prints as one Lean constructor with the same operands, types and flags. Anything outside the accepted subset is an error with `file:line`. That includes an unknown instruction, flag, callee, metadata kind, attribute or constant. Nothing is dropped, rewritten or approximated.

## Parts

- **`translate.zig`**: `.ll` function to a Lean `Llvmlean.Func`. The accepted subset:
  - opaque (`ptr addrspace(N)`) and typed (`T addrspace(N)*`) pointers, and named structs (`%struct.X = type { ... }`);
  - integer arithmetic and `icmp` with their poison flags (`nuw`, `nsw`, `exact`, `disjoint`, `nneg`, `samesign`);
  - `fadd fsub fmul fdiv fneg` on `float` and `bfloat`, with no fast-math flags;
  - casts, with `bitcast` only from pointer to pointer in one address space;
  - `select`, `phi`, `freeze`, and `undef`, which the interpreter refines to poison;
  - `alloca` (private memory), and `load`, `store` and `getelementptr` (arrays, vectors, structs) in address spaces 0-3;
  - `extractelement` and `insertelement`, with constant or dynamic indices;
  - `br` and `ret void`;
  - calls to these primitives only, with AIR's names and signatures:
    - `air.simd_sum.f32`, `air.simd_broadcast.f32`, `air.rsqrt.f32` and `air.wg.barrier(i32, i32, i32)`;
    - `air.convert.f.f32.u.i32` (`float(uint)`);
    - `llvm.fmuladd.f32`, its own opaque operation, since the compiler may fuse it or not;
    - `llvm.lifetime.start/end`.
  - Parameter binding comes from the function's `!air.kernel` entry only. Each parameter is either a buffer (`air.location_index` slot, address space, access) or one scalar `uint` builtin: `threadgroup_position_in_grid`, `thread_index_in_threadgroup` / `thread_position_in_threadgroup`, `threads_per_threadgroup`, `thread_index_in_simdgroup` or `simdgroup_index_in_threadgroup`. A missing entry, a missing or repeated parameter, or an unknown key fails.
- **`lean/Llvmlean/Ir.lean`**: the Lean syntax of that subset.
- **`lean/Llvmlean/Sem.lean`**: an interpreter for one threadgroup.
  - Integers follow LLVM exactly, including poison.
  - Floats live in a `FloatModel` (a carrier and monadic operations, each given the instruction's `InstLoc`). In the `Free` model, values are terms over the inputs (`FT = node Head args`). Every operation and every rounding point (`fpext`, `fptrunc`) is a node, so two kernels have equal terms only if they compute the same operations in the same order with the same rounding points.
  - Apple primitives and `fmuladd` are opaque operations of the model. `air.convert.f.f32.u.i32` gives the same node as `uitofp`.
  - An `alloca` is a fresh private object per thread and per execution. Its address cannot be taken with `ptrtoint`, and pointers cannot be stored, so it cannot escape. Lifetime markers make its cells uninitialized.
  - Errors carry the thread and the `InstLoc`.
  - A run fails instead of guessing on any of these:
    - poison stored, branched on, used as an address, or frozen;
    - an out-of-bounds or misaligned access;
    - a read of uninitialized memory, or a read of a `writeonly` buffer;
    - a data race;
    - a barrier or simdgroup collective that is not reached uniformly;
    - a barrier other than AIR's `(2, 5, 1)`.
- **`root.zig`**: module scanner and `!dbg` locations.
- **`extract.zig`**: the CLI:
  - `--lean <ir.ll> <function> <lean-def-name>`;
  - `--audit [--fn NAME] <ir.ll>...`: passes only if every function (or the named one) translates. It is the translator, so there is one gate on what the IR may contain;
  - `--inventory <ir.ll>...`.
- **`dump.sh`**, **`mutate.sh`**, **`category.rb`**: IR emission, mutation fixtures, and the instruction classifier.
- **`testdata/air`**: the RMSNorm kernels (QS `qs_rms_norm_mlx_bf16`; MLX `rms_single_row` and `rms_looped` for bf16) compiled to AIR by Apple's metal compiler, under both flag sets. See its README.

## Testing

```bash
zig test tests.zig       # per-rule tests: expected term, a mutation that changes it, rejections
ruby coverage.rb         # line coverage of root.zig, translate.zig, extract.zig (>= 95%)
bash test-cli.sh         # CLI, audit, and IR mutations that must change the Lean term
ruby test-category.rb
bash test-lean.sh        # translate the AIR fixtures and evaluate them in Lean 4.32.2
```
