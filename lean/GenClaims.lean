/-
  `lake exe l5-claims <pairs dir> <device catalog> <lean dir> <M bound> <sample size> <seed> <chunks>`:
  stage 2 of the claim generator. Computes the spread of shapes for every family, evaluates
  every case with the compiled evaluator (the code `native_decide` runs), and writes:
  - `Gen/Proofs/<Family><k>.lean`: one theorem per PROVED case;
  - `theorems.json`: the proof-gate manifest, from the same records as the theorems;
  - `l5-report.json`: every case with its shape, verdict, detail and evaluation time.
-/
import Llvmlean
import Gen.Pairs

open Llvmlean
open Lean (Json)

/-- `rms_norm` → `RmsNorm`. -/
def camel (s : String) : String :=
  String.join ((s.splitOn "_").map fun w => match w.toList with
    | c :: cs => String.ofList (c.toUpper :: cs)
    | [] => "")

/-- The median of a list (the lower middle element), if any. -/
def median (xs : List Nat) : Option Nat := xs[(xs.length - 1) / 2]?

/-- One evaluated case. -/
structure Case where
  fam : OpFamily
  shape : Shape
  out : Cases.Outcome
  ms : Nat

/-- One generated theorem: the theorem and the manifest row are written from this record. -/
structure Proved where
  name : String
  fam : OpFamily
  shape : Shape
  module : String

/-- The theorem text of a record: the shape's fields, in declaration order, as Nat literals. -/
def Proved.theorem (p : Proved) : String :=
  let lits := ", ".intercalate (p.shape.fields.map fun (_, v) => toString v)
  s!"theorem {p.name} : Llvmlean.PairClaim .{p.fam.name} ⟨{lits}⟩ :=\n  {Generate.proofTerm}\n"

def Proved.json (p : Proved) : Json :=
  Json.mkObj [("name", p.name), ("op_family", p.fam.name), ("proved_shape", p.shape.render), ("module", p.module)]

def natsJson (xs : List Nat) : Json := Json.arr (xs.map Lean.toJson).toArray

def shapeJson (s : Shape) : Json := Json.mkObj (s.fields.map fun (n, v) => (n, (v : Json)))

/-- The spread inputs of a family: both kernels' constants, the device limit, and the bounds. -/
def spreadInput (plan : Binding.Plan) (devMax mCap : Nat) : Cases.SpreadInput :=
  let resolved := plan.variants.filterMap (·.toOption)
  let mlxFuncs := resolved.map (·.mlx.func)
  let consts := Cases.dedup ((plan.qs.func :: mlxFuncs).flatMap Cases.intConsts)
  let domLits := resolved.flatMap fun v => Expr.literals v.domain
  let hCap := domLits.foldl max 0 + 1
  -- The misaligned buffer's element alignment under the QS kernel's data layout.
  let elemAlign := (resolved.findSome? fun v => v.qsPlan.fills.toList.findSome? fun
      | .floats _ t _ _ (some _) => plan.qs.func.layout.align t.ty
      | _ => none).getD 1
  { consts, domainLits := Cases.dedup domLits, devMax, hCap, mCap, align := plan.align, elemAlign }

/-- The host's `lsize` at a shape: the `lsize_expr` of the binding entry whose domain holds. -/
def hostLsize (plan : Binding.Plan) (devMax : Nat) (s : Shape) : Option Nat :=
  (Cases.pick plan devMax s).toOption.bind fun v =>
    (Expr.evalNat (Cases.env devMax s) Cases.noDisjoint v.lsizeExpr).toOption

/-- Base points: per binding entry, the median candidate `H` of the entry's domain, with the
    median `M`, `tgid = 0`, weighted, aligned, and the host's `lsize` (else the median
    candidate). -/
def basePoints (plan : Binding.Plan) (si : Cases.SpreadInput) : List Shape :=
  let resolved := plan.variants.filterMap (·.toOption)
  let entries := resolved.foldl (fun acc v => if acc.any (·.entry == v.entry) then acc else acc ++ [v]) []
  let lsizes := Cases.candidates si "lsize"
  Cases.dedupShapes <| entries.flatMap fun v =>
    let ev (s : Shape) e := Expr.evalBool (Cases.env si.devMax s) Cases.noDisjoint e
    let inDom := (Cases.candidates si "H").filter fun h => (ev { (default : Shape) with H := h } v.domain).toOption == some true
    let hs := [median inDom].filterMap id
    hs.filterMap fun h => (median (Cases.candidates si "M")).map fun m =>
      let s : Shape := { H := h, M := m, lsize := 1, tgid := 0, has_weight := 1, x_align := 0 }
      let lsize := match hostLsize plan si.devMax s with
        | some l => if lsizes.contains l then l else (median lsizes).getD 1
        | none => (median lsizes).getD 1
      { s with lsize }

/-- One case, evaluated inside an IO action so that its time is measured around it. -/
@[noinline] def evalCase (plan : Binding.Plan) (devMax : Nat) (pair : Cases.Pair) (s : Shape) :
    IO Cases.Outcome := do
  let out := Cases.run plan devMax pair s
  if out.detail.length == 0 && out.verdict == .unsupported then IO.eprintln s!"{s.render}: empty detail"
  pure out

def main (args : List String) : IO UInt32 := do
  let [pairsDir, catalog, leanDir, mCapS, sampleS, seedS, chunksS] := args | do
    IO.eprintln "usage: l5-claims <pairs dir> <device catalog> <lean dir> <M bound> <sample size> <seed> <chunks>"
    return 2
  let (mCap, sampleN, seed, chunks) := (mCapS.toNat!, sampleS.toNat!, seedS.toNat!, max chunksS.toNat! 1)
  let devMax ← IO.ofExcept (Binding.deviceMaxThreads (← IO.FS.readFile catalog))
  IO.println s!"device max threads per threadgroup: {devMax}"
  let mut cases : Array Case := #[]
  let mut spreads : List (String × Json) := []
  let mut refused : List Json := []
  let t0 ← IO.monoMsNow
  for fam in OpFamily.all do
    let json ← IO.ofExcept (Lean.Json.parse (← IO.FS.readFile (System.FilePath.mk pairsDir / s!"{fam.name}.json")))
    let plan ← match Binding.resolve fam json Gen.kernels with
      | .ok p => pure p
      | .error e => throw (IO.userError s!"{fam.name}: {e}")
    for v in plan.variants do
      if let .error r := v then
        refused := refused ++ [Json.mkObj [("entry", r.entry), ("variant", r.variant), ("reason", r.reason)]]
    let si := spreadInput plan devMax mCap
    let bases := basePoints plan si
    let shapes := Cases.dedupShapes
      (bases.flatMap (Cases.oneAtATime si (hostLsize plan devMax)) ++ Cases.sample si seed sampleN)
    IO.println s!"{fam.name}: {shapes.length} cases ({bases.length} base points, sample {sampleN}, seed {seed})"
    spreads := spreads ++ [(fam.name, Json.mkObj [
      ("constants", natsJson si.consts),
      ("bounds", Json.mkObj [("H", (si.hCap : Json)), ("M", (si.mCap : Json)), ("lsize", (si.devMax : Json))]),
      ("launch_alignment", (si.align : Json)),
      ("candidates", Json.mkObj (Shape.fieldNames.map fun p => (p, natsJson (Cases.candidates si p)))),
      ("base_points", Json.arr (bases.map shapeJson).toArray),
      ("skipped_entries", Json.arr (plan.skipped.map fun (k, w) => Json.mkObj [("entry", k), ("why", w)]).toArray)])]
    let pair : Cases.Pair := {
      qsFunc := qsFunc fam, mlxFunc := mlxFunc fam, qsLaunch := qsLaunch fam, mlxLaunch := mlxLaunch fam,
      check := Equiv.check }
    for s in shapes do
      let c0 ← IO.monoMsNow
      let out ← evalCase plan devMax pair s
      let v := out.verdict.name
      let c1 ← IO.monoMsNow
      IO.println s!"  {s.render}: {v} ({c1 - c0} ms) {out.entry}"
      cases := cases.push { fam, shape := s, out, ms := c1 - c0 }
  let t1 ← IO.monoMsNow
  -- Theorems and the manifest, from one list of records.
  let mut proved : Array Proved := #[]
  for fam in OpFamily.all do
    let ps := (cases.toList.filter fun c => c.fam == fam && c.out.verdict == .proved).zipIdx
    for (c, n) in ps do
      let k := n % chunks
      let module := if chunks == 1 then s!"Gen.Proofs.{camel fam.name}" else s!"Gen.Proofs.{camel fam.name}{k}"
      proved := proved.push { name := s!"{fam.name}_{n}", fam, shape := c.shape, module }
  let modules := proved.toList.foldl (fun acc p => if acc.contains p.module then acc else acc ++ [p.module]) []
  IO.FS.createDirAll (System.FilePath.mk leanDir / "Gen" / "Proofs")
  for m in modules do
    let body := String.join ((proved.toList.filter (·.module == m)).map (·.theorem))
    let path := leanDir ++ "/" ++ "/".intercalate (m.splitOn ".") ++ ".lean"
    IO.FS.writeFile path s!"-- Generated by `lake exe l5-claims`. Do not edit.\nimport Gen.Pairs\n\n{body}"
  -- Every proof module, for the consistency check of the manifest.
  let imports := String.join (modules.map (s!"import {·}\n"))
  IO.FS.writeFile (System.FilePath.mk leanDir / "Gen" / "Proofs" / "All.lean")
    s!"-- Generated by `lake exe l5-claims`. Do not edit.\nimport Gen.Pairs\n{imports}"
  let manifest := Json.mkObj [("schema", "quickproof/proof-gate-manifest/v1"),
    ("theorems", Json.arr (proved.map (·.json)))]
  IO.FS.writeFile (System.FilePath.mk leanDir / "theorems.json") (manifest.pretty ++ "\n")
  let count (v : Cases.Verdict) := (cases.filter (·.out.verdict == v)).size
  let counts := [Cases.Verdict.proved, .different, .excluded, .unsupported].map fun v => (v.name, count v)
  let report := Json.mkObj [("schema", "llvmlean/l5-report/v1"),
    ("device_max_threads", (devMax : Json)),
    ("spread", Json.mkObj spreads),
    ("refused_variants", Json.arr refused.toArray),
    ("counts", Json.mkObj (counts.map fun (n, c) => (n, (c : Json)))),
    ("eval_ms_total", ((t1 - t0 : Nat) : Json)),
    ("cases", Json.arr (cases.map fun c => Json.mkObj [
      ("op_family", c.fam.name), ("shape", shapeJson c.shape), ("proved_shape", c.shape.render),
      ("verdict", c.out.verdict.name), ("detail", c.out.detail), ("binding", c.out.entry),
      ("host_lsize", match c.out.hostLsize with | some b => (b : Json) | none => Json.null),
      ("eval_ms", (c.ms : Json))]))]
  IO.FS.writeFile (System.FilePath.mk leanDir / "l5-report.json") (report.pretty ++ "\n")
  IO.println s!"cases: {cases.size}; {", ".intercalate (counts.map fun (n, c) => s!"{n} {c}")}; eval {t1 - t0} ms; {proved.size} theorems in {modules.length} modules"
  -- Each distinct reason once, with its count and first shape (every case is in the report).
  let mut reasons : Array (String × Nat × Shape) := #[]
  for c in cases do
    if c.out.verdict != .proved then
      let key := s!"{c.out.verdict.name} [{c.out.entry}]: {c.out.detail}"
      match reasons.findIdx? (·.1 == key) with
      | some i => reasons := reasons.modify i fun (k, n, s) => (k, n + 1, s)
      | none => reasons := reasons.push (key, 1, c.shape)
  for (k, n, s) in reasons do
    IO.println s!"{n} x {k} (first at {s.render})"
  return 0
