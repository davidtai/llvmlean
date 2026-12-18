/-
  `lake exe l5-pairs <pairs dir> <out file>`: stage 1 of the claim generator. Reads each
  family's launch binding (`<pairs dir>/<family>.json`) with `Lean.Json`, resolves it against the
  extracted kernels (`Gen.Kernels`), and writes `Gen.Pairs` (see `Llvmlean.Generate`).
-/
import Llvmlean
import Gen.Kernels

open Llvmlean

/-- Reads and resolves the binding of every family. -/
def loadPlans (pairsDir : System.FilePath) : IO (List Binding.Plan) :=
  OpFamily.all.mapM fun fam => do
    let text ← IO.FS.readFile (pairsDir / s!"{fam.name}.json")
    let json ← IO.ofExcept (Lean.Json.parse text)
    match Binding.resolve fam json Gen.kernels with
    | .ok p => pure p
    | .error e => throw (IO.userError s!"{fam.name}: {e}")

def main (args : List String) : IO UInt32 := do
  let [pairsDir, out] := args | do
    IO.eprintln "usage: l5-pairs <pairs dir> <out file>"
    return 2
  let plans ← loadPlans pairsDir
  for p in plans do
    IO.println s!"{p.fam.name}: QS kernel {p.qs.func.name}, launch alignment {p.align}"
    for v in p.variants do
      match v with
      | .ok v => IO.println s!"  {v.entry} / {v.variant}: MLX {v.mlx.func.name}"
      | .error r => IO.println s!"  {r.entry} / {r.variant}: {r.reason}"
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
