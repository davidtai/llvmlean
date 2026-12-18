/-
  `lake exe l5-pairs <pairs dir> <out file>`: stage 1 of the claim generator. The binding exports
  are compiled in (`Vendored.exports`); it checks the vendored folder against them
  (`Binding.loadPlans`: exactly the files `SHA256SUMS` lists, regular files, digests, and the
  modules the exports come from), resolves every export against the extracted kernels
  (`Gen.Kernels`), and writes `Gen.Pairs` (see `Llvmlean.Generate`).
-/
import Llvmlean
import Vendored
import Gen.Kernels

open Llvmlean

def main (args : List String) : IO UInt32 := do
  let [pairsDir, out] := args | do
    IO.eprintln "usage: l5-pairs <pairs dir> <out file>"
    return 2
  let plans ← Binding.loadPlans pairsDir Vendored.exports Gen.kernels
  for p in plans do
    IO.println s!"{p.family}: QS kernel {p.qs.func.name}, launch alignment {p.align}, scope constant {p.scopeLimit} (measured by the probe kernel {Binding.scopeProbeKernel})"
    for q in p.pairs do
      IO.println s!"  pair {q.id}"
      for v in q.variants do
        match v with
        | .ok v => IO.println s!"    {v.entry} / {v.variant}"
        | .error r => IO.println s!"    {r.entry} / {r.variant}: {r.reason}"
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
