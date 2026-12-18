# llvmlean

Translates one whole Apple AIR function into a Lean value, and runs it in Lean. Packaged for Quickpack.

The translation is exact or it fails. Validity and meaning have separate owners:

- **Validity belongs to LLVM 16.0.4.** AIR follows LLVM 16's grammar. Each input module is admitted once, by sha256, into `admission/manifest.tsv` with the verdict of the pinned `llvm-as` (verifier on). CI re-runs `llvm-as` on every row. llvmlean translates only bytes whose sha256 has a `pass` row. LLVM never runs in the translation path.
- **Meaning belongs to one table in llvmlean** (`module.zig`, "THE MEANING TABLE"). llvmlean gives a meaning only to the forms the table lists, exactly as listed. Any other instruction, flag, attribute set, callee, metadata form or global is `Unsupported`. Nothing is dropped, rewritten or approximated.

## Parts

- **`admission/`**: the validity owner.
  - `admission.sh admit FILE [EXPECTED]` runs the pinned `llvm-as` on a file of this repository and appends its row: sha256, verdict, path, and for a rejected file a part of LLVM's error. The verdict is `pass` only when `llvm-as` exits 0 and writes nothing to stderr: for broken debug info, LLVM only warns and strips it.
  - `admission.sh check` re-runs `llvm-as` on every row and fails on any difference. CI runs it.
  - `llvm16.sh` fetches the release named in `llvm-16.0.4.txt` into `.llvm-cache/` and checks its sha256. `LLVM16_BIN` may name an unpacked copy of the same release.
  - `air/`: the admitted modules, whole and as Apple's Metal compiler wrote them (see `air/README.md`). Only these are proof inputs.
  - `reject/`: one small module per kind of invalid IR, each a `fail` row. They show that the run path refuses what LLVM rejects.
- **`gate.zig`**: the run path's input rule. The manifest is compiled in. The CLI reads the input once, hashes it, requires a `pass` row, and translates the same buffer. The library's `translate` does not check admission (tests and the oracle use it on other text), so a term that a proof uses comes only from `extract --lean`.
- **`lex.zig`** and **`module.zig`**: the front end. They are the only code that reads IR text.
  - `lex.zig` follows LLVM's token grammar: whitespace and line breaks carry no meaning, `;` starts a comment, and an unknown token fails with its line and column.
  - `module.zig` parses the module and builds one symbol table per namespace. Every name compares by its unescaped bytes: `%x` and `%"x"` are one name, `!\61ir.kernel` is `!air.kernel`, `!\64bg` is `!dbg`, and `%5` is not `%"5"`. Repeated `attributes #N` lines merge, repeated named-metadata lines append, and structurally equal uniqued metadata nodes are one node, as in LLVM.
  - Type identity has one definition, `typeKey`. Pointers are typed pointers; the opaque `ptr` is outside the subset.
  - The meaning table lists each instruction with its flags and operand-type rule, each primitive with the exact attribute sets of its declaration and call site, the kernel's attributes and parameter attributes, the threadgroup-variable form, the named metadata and `!air.kernel` forms, and the compile options.
- **`translate.zig`**: one function of a parsed AIR module to a Lean `Llvmlean.Func`. It reads tokens, symbol tables and the meaning table, and adds no rule of its own. Through a typed pointer, the accessed type must be the pointee; every register operand has its definition's type; phis match the predecessor edges.
- **`lean/Llvmlean/Ir.lean`**: the Lean syntax of the subset.
- **`lean/Llvmlean/Sem.lean`**: an interpreter for one threadgroup.
  - Integers follow LLVM exactly, including poison.
  - Floats live in a `FloatModel` (a carrier and monadic operations, each given the instruction's `InstLoc`). In the `Free` model, values are terms over the inputs (`FT = node Head args`). Every operation and every rounding point (`fpext`, `fptrunc`) is a node, so two kernels have equal terms only if they compute the same operations in the same order with the same rounding points.
  - Apple primitives and `fmuladd` are opaque operations of the model.
  - A run fails instead of guessing on any of these: poison stored, branched on or used as an address; an out-of-bounds or misaligned access; a read of uninitialized threadgroup memory; a data race; a barrier or simdgroup collective that is not reached uniformly.
- **`extract.zig`**: the CLI. A function name is an LLVM name without the `@` (`k`, or `'"k k"'` for a quoted one):
  - `--lean <ir.ll> <function> <lean-def-name>` (admitted inputs only);
  - `--audit [--fn NAME] <ir.ll>...` (admitted inputs only): passes only if every defined function (or the named one) translates;
  - `--inventory <ir.ll>...`.
- **`category.rb`**: the instruction classifier of the inventory.

## Not modelled

- Debug-info node kinds behind attachments (`!dbg` must name a location). The term does not depend on them; LLVM's verdict covers them.
- The target triple beyond choosing AIR.
- Dominance of definitions over uses: LLVM's verifier decides it at admission.
- Unique module flags: LLVM's verifier decides it at admission; no term reads module flags.

## Testing

```bash
zig test tests.zig                    # rules, meaning table, names, admission, full modules, properties
ruby coverage.rb                      # line coverage of every Zig source (>= 95%)
bash test-cli.sh                      # the CLI and its admission gate
ruby test-category.rb
bash test-lean.sh                     # translate the admitted RMSNorm kernels and evaluate them in Lean 4.32.2
bash admission/admission.sh check     # LLVM 16.0.4 re-checks every manifest row
bash test-oracle.sh [GROUP-PREFIX]    # llvmlean reads verified IR as LLVM 16.0.4 does
```

`test-oracle.sh` is a test-only oracle; LLVM never enters the translator. `oracle.zig generate` writes the families, all from the meaning table:

- each instruction row with each of its flags once and twice, each other flag and each fast-math flag;
- each primitive with each declaration and call-site attribute dropped, added, repeated or moved between its group and an inline attribute, the group split, the other `tail` marker, a calling convention, the name quoted and the function type spelled out;
- the kernel's attributes and parameter attributes the same way;
- each attachment kind, named metadata, builtin and compile option, with escaped spellings;
- escaped spellings in every namespace, comments with decoy text, and rejoins (one line, one token per line) of every admitted module.

A table row without a family does not compile: the templates switch over every `Rule`, `CastRule` and attachment kind, and the other families loop over their tables. For each case:

- the dialect is `module.dialectOf`'s; a non-AIR case must not translate;
- if LLVM 16.0.4 rejects the case (exit code or stderr, as at admission), it is only counted: admission owns validity;
- if LLVM accepts it, llvmlean accepts it or reports it outside the table, never as invalid IR;
- if llvmlean accepts it, LLVM's re-print (typed pointers kept) translates to the same terms, or is outside the table: LLVM 16 prints `memory(none)` where Apple prints `readnone`. So the oracle cannot see a meaning gap that the re-print does not change; the exact table and its review cover those;
- a `same-*` case keeps the program, so it must translate exactly as its group's base.
