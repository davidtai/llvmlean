/-
  `lake exe l5-pairs <pairs dir> <out file>`: stage 1 of the claim generator. Reads every binding
  export (`<pairs dir>/<family>.parsed.json`) under the rules of `Llvmlean.Input`, resolves it
  against the extracted kernels (`Gen.Kernels`), and writes `Gen.Pairs` (see `Llvmlean.Generate`).
-/
import Llvmlean
import Gen.Kernels

open Llvmlean

def main (args : List String) : IO UInt32 := do
  let [pairsDir, out] := args | do
    IO.eprintln "usage: l5-pairs <pairs dir> <out file>"
    return 2
  let plans ← Binding.loadPlans pairsDir Gen.kernels Gen.refusedKernels
  for p in plans do
    IO.println s!"{p.family}: scope constant {p.scopeLimit} (measured by the probe kernel {Binding.scopeProbeKernel})"
    for q in p.pairs do
      IO.println s!"  pair {q.id}: QS kernel {q.qs.func.name}, MLX kernel {q.mlx.func.name}, launch alignment {q.align}"
      for v in q.variants do
        match v with
        | .ok v => IO.println s!"    {v.entry} / {v.variant}"
        | .error r => IO.println s!"    {r.entry} / {r.variant}: {r.reason}"
    for (id, k, why) in p.refusedPairs do
      IO.println s!"  pair {id} ({k}): {why}"
    for (k, why) in p.skipped do
      IO.println s!"  skipped {k}: {why}"
  match Generate.pairsModule plans "Gen.Kernels" with
  | .ok text =>
    IO.FS.writeFile out text
    IO.println s!"wrote {out}"
    return 0
  | .error e =>
    IO.eprintln e
    return 1
