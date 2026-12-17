# llvmlean

Translates one whole LLVM IR (or Apple AIR) function into a Lean value, and runs it in Lean. Packaged for Quickpack.

The translation is exact or it fails. Each accepted LLVM construct prints as one Lean constructor with the same operands, types and flags. Anything outside the accepted subset is an error with `file:line`. That includes an unknown instruction, flag, callee, metadata kind, attribute or constant. Nothing is dropped, rewritten or approximated.

## Parts

- **`lex.zig`** and **`module.zig`**: the front end. They are the only code that reads IR text.
  - `lex.zig` follows LLVM's token grammar: whitespace and line breaks carry no meaning, `;` starts a comment, and an unknown token fails with its line and column.
  - `module.zig` parses the module and builds one symbol table per namespace under LLVM's rules:
    - a name is its unescaped bytes, so `%x` and `%"x"` are one name, and `%5` is not `%"5"`;
    - arguments, values and labels share one namespace in a function, and unnamed numbers increase;
    - functions and globals share one module namespace;
    - a second definition is an error, including a `declare` plus a `define`;
    - repeated `attributes #N` lines merge, and a repeated string key keeps the last value;
    - repeated named-metadata lines append;
    - every `@name`, `!N` and local name must resolve.
- **`translate.zig`**: one function of a parsed module to a Lean `Llvmlean.Func`. It reads tokens and the symbol tables, never text. The accepted subset:
  - integer arithmetic and `icmp` with their poison flags (`nuw`, `nsw`, `exact`, `disjoint`, `nneg`, `samesign`);
  - `fadd fsub fmul fdiv fneg` on `float` and `bfloat`, with no fast-math flags;
  - casts, `select`, `phi`;
  - `load`, `store` and `getelementptr` in address spaces 0-3;
  - `extractelement` and `insertelement`;
  - `br` and `ret void`;
  - calls to the listed primitives only: `air.simd_sum.f32`, `air.simd_broadcast.f32`, `air.rsqrt.f32`, `air.wg.barrier`, and `llvm.fmuladd.f32` (its own opaque operation, since the compiler may fuse it or not). A call is a primitive only for a direct `@name` that the module declares, and does not define, with the primitive's type, the default calling convention and no varargs.
  - Every register operand has its definition's type, and no branch targets the entry block (LLVM verifier rules).
- **`lean/Llvmlean/Ir.lean`**: the Lean syntax of that subset.
- **`lean/Llvmlean/Sem.lean`**: an interpreter for one threadgroup.
  - Integers follow LLVM exactly, including poison.
  - Floats live in a `FloatModel` (a carrier and monadic operations, each given the instruction's `InstLoc`). In the `Free` model, values are terms over the inputs (`FT = node Head args`). Every operation and every rounding point (`fpext`, `fptrunc`) is a node, so two kernels have equal terms only if they compute the same operations in the same order with the same rounding points.
  - Apple primitives and `fmuladd` are opaque operations of the model.
  - Errors carry the thread and the `InstLoc`.
  - A run fails instead of guessing on any of these: poison stored, branched on or used as an address; an out-of-bounds or misaligned access; a read of uninitialized threadgroup memory; a data race; a barrier or simdgroup collective that is not reached uniformly.
- **`root.zig`**: the library root and the instruction inventory.
- **`extract.zig`**: the CLI. A function name is an LLVM name without the `@` (`k`, or `'"k k"'` for a quoted one):
  - `--lean <ir.ll> <function> <lean-def-name>`;
  - `--audit [--fn NAME] <ir.ll>...`: passes only if every file parses, defines a function, and every defined function (or the named one) translates. It is the translator, so there is one gate on what the IR may contain;
  - `--inventory <ir.ll>...`.
- **`dump.sh`**, **`mutate.sh`**, **`category.rb`**: IR emission, mutation fixtures, and the instruction classifier.
- **`testdata/rms`**: RMSNorm kernels (QS `qs_rms_norm_mlx_bf16`; MLX `rms_single_row` and `rms_looped` for bf16), lowered by clang 22.1.8 through a Metal-subset shim at `-O2`. This is not AIR.

## Testing

```bash
zig test tests.zig       # per-rule tests, front-end rules, name-resolution rows, property test
ruby coverage.rb         # line coverage of every Zig source (>= 95%)
bash test-cli.sh         # CLI, audit, and IR mutations that must change the Lean term
ruby test-category.rb
bash test-lean.sh        # translate the RMSNorm fixtures and evaluate them in Lean 4.32.2
bash test-oracle.sh      # LLVM as a test-only oracle on the fixtures and their mutations
```

`test-oracle.sh` checks the front end against LLVM's own parser, which never enters the translator. It runs on each fixture, each case in `testdata/oracle/rows.txt` and `probes.txt`, and each mutation of them. `oracle.zig mutate` has one or more mutation families per grammar production the front end accepts. The rules:
- if LLVM rejects the input, llvmlean must reject it;
- if LLVM accepts it, llvmlean must accept it or report it as outside the subset (`Unsupported`, `FastMathFlag`, `UnknownCallee`), never as a syntax, name or invalid-IR error;
- if both accept, LLVM's re-print must translate to the same terms. Numbered names are compared modulo LLVM's dense renumbering.

A new production in the front end needs a new mutation family.

The oracle LLVM is the Clang that ships with the pinned Zig 0.17.1 (LLVM 22, the version that wrote the fixtures).
