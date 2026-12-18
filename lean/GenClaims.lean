/-
  `lake exe l5-claims <pairs dir> <lean dir> <repository root> <M bound> <sample size> <seed> <chunks>`:
  stage 2 of the claim generator. The binding exports and the device profile are compiled in
  (`Vendored`); it checks the vendored folder against them (`Binding.loadPlans`) and records
  each module's sha256 in the report, and the scope constant's source from the admission
  records (`admission/manifest.tsv`, `admission/pins.tsv` under the repository root) of the
  extracted probe module. A number argument that is not strict decimal, or out of range (not
  below 2^31; `M` above `mBoundCap`), exits with code 2. For every kernel pair it computes the
  spread of shapes, runs the cases in the pair's claimed scope with the compiled evaluator (the
  code `native_decide` runs), runs the cases outside the claimed scope but inside the pair's
  launch region (`Cases.launchRegion`) for information only, counts the others, and writes, all
  from the same records:
  - `Gen/Proofs/<Family><k>.lean`: one theorem per PROVED case;
  - `Gen/Manifest.lean` and `Gen/Report.lean`: the manifest rows and the evaluated cases, as Lean
    values the tests import;
  - `theorems.json`: the proof-gate manifest (theorem name and module), an output for the gate;
  - `l5-report.json`: every pair's bounds and counts, every case with its shape, verdict,
    detail and evaluation time, and every case outside the claimed scope (with the outcome of
    the information run, if any).
-/
import Llvmlean
import Vendored
import Gen.Pairs

open Llvmlean
open Lean (Json)

/-- The median of a list (the lower middle element), if any. -/
def median (xs : List Nat) : Option Nat := xs[(xs.length - 1) / 2]?

/-- The generated pair whose constructor is named `id`. -/
def pairOf (id : String) : Option Gen.Pairs.Pair :=
  (Gen.Pairs.Pair.family.find? fun (p, _) => ((reprStr p).splitOn ".").getLast? == some id).map (·.1)

/-- One evaluated case. -/
structure Case where
  pair : String
  family : String
  shape : Shape
  out : Cases.Outcome
  ms : Nat

/-- One generated theorem: the theorem and the manifest row are written from this record. -/
structure Proved where
  name : String
  pair : String
  shape : Shape
  module : String

/-- The theorem text of a record: the shape's fields, in declaration order, as Nat literals. -/
def Proved.theorem (p : Proved) : String :=
  let lits := ", ".intercalate (p.shape.fields.map fun (_, v) => toString v)
  s!"theorem {p.name} : {Generate.pairClaim} .{p.pair} ⟨{lits}⟩ :=\n  {Generate.proofTerm}\n"

def Proved.row (p : Proved) : Cases.ManifestRow := { name := p.name, module := p.module }

def Proved.json (p : Proved) : Json := Json.mkObj [("name", p.name), ("module", p.module)]

def natsJson (xs : List Nat) : Json := Json.arr (xs.map Lean.toJson).toArray

def shapeJson (s : Shape) : Json := Json.mkObj (s.fields.map fun (n, v) => (n, (v : Json)))

/-- The spread inputs of a pair: both kernels' constants, the bounds, the alignments. -/
def spreadInput (plan : Binding.Plan) (p : Binding.PairPlan) (lsizeMax mCap : Nat) : Cases.SpreadInput :=
  let resolved := p.variants.filterMap (·.toOption)
  let consts := Cases.dedup ((p.qs.func :: [p.mlx.func]).flatMap Cases.intConsts)
  let domLits := plan.variants.filterMap Cases.domainOf |>.flatMap Expr.literals
  -- The misaligned buffer's element alignment under the QS kernel's data layout.
  let elemAlign := (resolved.findSome? fun v => v.qsPlan.fills.toList.findSome? fun
      | .floats _ t _ _ (some _) => p.qs.func.layout.align t.ty
      | _ => none).getD 1
  let largest := (consts ++ domLits ++ [plan.scopeLimit]).foldl max 0
  { consts, domainLits := Cases.dedup (plan.scopeLimit :: domLits), lsizeMax,
    hCap := plan.scopeLimit + 1, hPowMax := 4 * largest, mCap, align := plan.align, elemAlign }

/-- The host's `lsize` at a shape: the `lsize_expr` of the variant that applies in the pair's
    launch region (`region`, `Cases.launchRegion`), whatever the shape's own `lsize` is. -/
def hostLsize (region : Binding.PairPlan) (k : Cases.Consts) (s : Shape) : Option Nat :=
  (Cases.pick region k s).toOption.bind fun v =>
    (Expr.evalNat (Cases.env k v.builtins s) Cases.noDisjoint v.lsizeExpr).toOption

/-- The candidates of `H` in the launch region of one binding variant (its domain without the
    builtin atoms). -/
def inDomain (si : Cases.SpreadInput) (k : Cases.Consts) (names : List (String × Bind)) (d : Expr.Ex) : List Nat :=
  (Cases.candidates si "H").filter fun h =>
    (Expr.evalBool (Cases.env k names { (default : Shape) with H := h }) Cases.noDisjoint d).toOption == some true

/-- Base points: per binding entry of the pair, the median candidate `H` of the entry's launch
    region up to `hCap` (larger `H` are reached by varying `H`, which bounds the cost of a base
    point's variations), with the median `M`, `tgid = 0`, weighted, aligned, and the host's
    `lsize` (else the median candidate). -/
def basePoints (region : Binding.PairPlan) (si : Cases.SpreadInput) (k : Cases.Consts) : List Shape :=
  let lsizes := Cases.candidates si "lsize"
  let domains := (region.variants.filterMap fun v => (Cases.domainOf v).map ((Cases.builtinsOf v), ·)).foldl
    (fun acc d => if acc.any (·.2 == d.2) then acc else acc ++ [d]) []
  Cases.dedupShapes <| domains.filterMap fun (names, d) =>
    (median ((inDomain si k names d).filter (· ≤ si.hCap))).bind fun h => (median (Cases.candidates si "M")).map fun m =>
      let s : Shape := { H := h, M := m, lsize := 1, tgid := 0, has_weight := 1, x_align := 0 }
      let lsize := match hostLsize region k s with
        | some l => if lsizes.contains l then l else (median lsizes).getD 1
        | none => (median lsizes).getD 1
      { s with lsize }

/-- One case, evaluated inside an IO action so that its time is measured around it. -/
@[noinline] def evalCase (p : Binding.PairPlan) (k : Cases.Consts) (r : Cases.Runner) (s : Shape) :
    IO Cases.Outcome := do
  let out := Cases.run p k r s
  if out.detail.length == 0 && out.verdict == .unsupported then IO.eprintln s!"{s.fields}: empty detail"
  pure out

/-- A command-line number's bound: the signed bound of i32 (`Input.signedBound`), as for the
    integers a binding variant states. -/
def numberBound : Nat := Input.signedBound 32

/-- The largest `M` bound: `M` drives `List.range` (the `tgid` candidates), and `M` = 10^9 used
    32 GiB; this cap is 4 times the largest `M` a CI run uses (3, `test-lean.sh`'s default
    `L5_M_BOUND`). -/
def mBoundCap : Nat := 4 * 3

/-- A command-line number: strict decimal (`Input.strictNat?`), at least `least`, at most `most`
    and below `numberBound`. -/
def number (what s : String) (least : Nat) (most : Nat := numberBound - 1) : Except String Nat :=
  match Input.strictNat? s with
  | some n =>
    if n < least then throw s!"l5-claims: {what} is {n}, below {least}"
    else if n ≥ numberBound then throw s!"l5-claims: {what} is {n}, not below {numberBound}, the signed bound of i32"
    else if n > most then throw s!"l5-claims: {what} is {n}, above its cap {most}"
    else pure n
  | none => throw s!"l5-claims: {what} `{s}` is not a natural number in strict decimal"

/-- The scope constant's source, from the admission records of the extracted probe module: the
    module (`Gen.kernelSources`), its `pass` row in `admission/manifest.tsv` (whose sha256 the
    module's bytes must have) and its pin in `admission/pins.tsv`. -/
def probeSource (root : System.FilePath) : IO String := do
  let some probe := Gen.kernels.find? (·.func.name == Binding.scopeProbeKernel)
    | throw (IO.userError s!"the scope probe {Binding.scopeProbeKernel} is not extracted")
  let some path := Gen.kernelSources.lookup probe.leanName
    | throw (IO.userError s!"no admitted module recorded for {probe.leanName}")
  let manifest ← Input.readRegularText (root / "admission" / "manifest.tsv")
  let pins ← Input.readRegularText (root / "admission" / "pins.tsv")
  let rowSha ← IO.ofExcept (Input.manifestSha manifest path)
  let sha := Sha256.hex (← Input.readRegular (root / path))
  unless sha == rowSha do
    throw (IO.userError s!"{path} has sha256 {sha}, the admission manifest records {rowSha}")
  let pin ← IO.ofExcept (Input.pinOf pins path)
  pure s!"{pin.repo} {pin.source} at {pin.commit}, via the admitted probe {path} (sha256 {sha})"

def main (args : List String) : IO UInt32 := do
  let [pairsDir, leanDir, root, mCapS, sampleS, seedS, chunksS] := args | do
    IO.eprintln "usage: l5-claims <pairs dir> <lean dir> <repository root> <M bound> <sample size> <seed> <chunks>"
    return 2
  let parsed : Except String (Nat × Nat × Nat × Nat) := do
    pure (← number "M bound" mCapS 1 mBoundCap, ← number "sample size" sampleS 0, ← number "seed" seedS 0,
          ← number "chunks" chunksS 1)
  if let .error e := parsed then
    IO.eprintln e
    return 2
  let .ok (mCap, sampleN, seed, chunks) := parsed | return 2
  -- The vendored folder against the compiled inputs (exactly SHA256SUMS's list, digests checked
  -- here), and the probe module.
  let plans ← Binding.loadPlans pairsDir Vendored.exports Gen.kernels
  let files ← Binding.vendored pairsDir
  let deviceSha := (files.lookup Binding.deviceFile).getD ""
  let scopeSource ← probeSource root
  let dev := Vendored.device
  let deviceMax ← IO.ofExcept (Binding.deviceMaxThreads dev)
  IO.println s!"device {dev.deviceId} ({dev.chip}, {dev.gpuFamily}, {dev.driverVersion}): max_threads_per_group {deviceMax} (metal)"
  let mut cases : Array Case := #[]
  let mut pairsJson : List Json := []
  let mut refused : List Json := []
  let t0 ← IO.monoMsNow
  for plan in plans do
    for v in plan.variants do
      if let .error r := v then
        refused := refused ++ [Json.mkObj [("entry", r.entry), ("variant", r.variant), ("reason", r.reason)]]
    for p in plan.pairs do
      let some gp := pairOf p.id | throw (IO.userError s!"pair {p.id} is not in Gen.Pairs")
      let runner : Cases.Runner := {
        qsFunc := Gen.Pairs.qsFunc gp, mlxFunc := Gen.Pairs.mlxFunc gp,
        qsLaunch := Gen.Pairs.qsLaunch gp, mlxLaunch := Gen.Pairs.mlxLaunch gp, check := Equiv.check }
      let (lsizeMax, boundSource) := Cases.lsizeBound deviceMax runner.qsFunc runner.mlxFunc
      let k : Cases.Consts := { scopeLimit := plan.scopeLimit }
      let region := Cases.launchRegion p
      let si := spreadInput plan p lsizeMax mCap
      let bases := basePoints region si k
      let shapes := Cases.dedupShapes
        (bases.flatMap (Cases.oneAtATime si (hostLsize region k)) ++ Cases.sample si seed sampleN)
      let inside := shapes.filter (Cases.inScope p k)
      let outsideShapes := shapes.filter (!Cases.inScope p k ·)
      let outside := outsideShapes.length
      IO.println s!"{p.id}: {shapes.length} spread cases, {inside.length} in claimed scope, {outside} outside; lsize bound {lsizeMax} ({boundSource})"
      let mut counts : Array Nat := #[0, 0, 0, 0]
      for s in inside do
        let c0 ← IO.monoMsNow
        let out ← evalCase p k runner s
        let v := out.verdict.name
        let c1 ← IO.monoMsNow
        IO.println s!"  {s.fields}: {v} ({c1 - c0} ms) {out.entry}"
        let i := match out.verdict with | .proved => 0 | .different => 1 | .excluded => 2 | .unsupported => 3
        counts := counts.modify i (· + 1)
        cases := cases.push { pair := p.id, family := p.family, shape := s, out, ms := c1 - c0 }
      -- Outside the claimed scope: no verdict. A case inside the launch region is still run, and
      -- its outcome (its first difference, if any) is kept as information.
      let mut outsideJson : List Json := []
      for s in outsideShapes do
        if Cases.inScope region k s then
          let out ← evalCase region k runner s
          IO.println s!"  {s.fields}: outside claimed scope; information: {out.verdict.name} {out.entry}"
          outsideJson := outsideJson ++ [Json.mkObj [("shape", shapeJson s), ("information", Json.mkObj [
            ("outcome", out.verdict.name), ("detail", out.detail), ("binding", out.entry)])]]
        else
          outsideJson := outsideJson ++ [Json.mkObj [("shape", shapeJson s)]]
      pairsJson := pairsJson ++ [Json.mkObj [
        ("pair", p.id), ("family", p.family),
        ("counts", Json.mkObj [("PROVED", (counts[0]! : Json)), ("DIFFERENT", (counts[1]! : Json)),
          ("EXCLUDED", (counts[2]! : Json)), ("OUTSIDE_CLAIMED_SCOPE", (outside : Json)),
          ("UNSUPPORTED", (counts[3]! : Json))]),
        ("lsize_bound", Json.mkObj [("value", (lsizeMax : Json)), ("source", boundSource)]),
        ("scope_constant", Json.mkObj [("value", (plan.scopeLimit : Json)),
          ("source", scopeSource)]),
        ("constants", natsJson si.consts),
        ("bounds", Json.mkObj [("H", ((max si.hCap si.hPowMax : Nat) : Json)), ("H_base_points", (si.hCap : Json)),
          ("H_powers_of_two_up_to", (si.hPowMax : Json)), ("M", (si.mCap : Json)), ("lsize", (si.lsizeMax : Json))]),
        ("launch_alignment", (si.align : Json)),
        ("candidates", Json.mkObj (Shape.fieldNames.map fun f => (f, natsJson (Cases.candidates si f)))),
        ("base_points", Json.arr (bases.map shapeJson).toArray),
        ("outside_claimed_scope", Json.arr outsideJson.toArray)]]
      IO.println s!"{p.id}: PROVED {counts[0]!}, DIFFERENT {counts[1]!}, EXCLUDED {counts[2]!}, outside claimed scope {outside}, UNSUPPORTED {counts[3]!}"
  let t1 ← IO.monoMsNow
  -- Theorems, the manifest and the report modules, from one list of records.
  let mut proved : Array Proved := #[]
  let mut n := 0
  for c in cases do
    if c.out.verdict == .proved then
      let module := s!"Gen.Proofs.{Binding.camel c.family}{n % chunks}"
      proved := proved.push { name := s!"{c.pair}_{n}", pair := c.pair, shape := c.shape, module }
      n := n + 1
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
  IO.FS.writeFile (System.FilePath.mk leanDir / "Gen" / "Manifest.lean") <|
    "-- Generated by `lake exe l5-claims`. Do not edit.\nimport Llvmlean\n\n" ++
    "/-- The proof-gate manifest rows (`theorems.json`), from the records of the theorems. -/\n" ++
    "def Gen.Manifest.rows : List Llvmlean.Cases.ManifestRow := " ++
    Cases.listLean (proved.toList.map (·.row.lean)) ++ "\n"
  let reportCases := cases.toList.map fun c => ({ pair := c.pair, shape := c.shape, verdict := c.out.verdict } : Cases.ReportCase)
  IO.FS.writeFile (System.FilePath.mk leanDir / "Gen" / "Report.lean") <|
    "-- Generated by `lake exe l5-claims`. Do not edit.\nimport Llvmlean\n\n" ++
    "/-- The evaluated cases of the report (`l5-report.json`). -/\n" ++
    "def Gen.Report.cases : List Llvmlean.Cases.ReportCase := " ++
    Cases.listLean (reportCases.map (·.lean)) ++ "\n\n" ++
    "/-- The scope constant's source, per pair. -/\n" ++
    "def Gen.Report.scopeSources : List String := " ++
    Cases.listLean ((plans.flatMap (·.pairs)).map fun _ => scopeSource.quote) ++ "\n"
  let manifest := Json.mkObj [("schema", "quickproof/proof-gate-manifest/v1"),
    ("theorems", Json.arr (proved.map (·.json)))]
  IO.FS.writeFile (System.FilePath.mk leanDir / "theorems.json") (manifest.pretty ++ "\n")
  let report := Json.mkObj [("schema", "llvmlean/l5-report/v1"),
    ("device", Json.mkObj [("file", Binding.deviceFile), ("sha256", deviceSha),
      ("device_id", dev.deviceId), ("chip", dev.chip), ("gpu_family", dev.gpuFamily),
      ("driver_version", dev.driverVersion), ("max_threads_per_group", (deviceMax : Json)),
      ("max_threads_per_group_provenance", "metal")]),
    ("bindings", Json.arr (plans.map fun pl =>
      Json.mkObj [("family", pl.family), ("file", pl.file), ("sha256", (files.lookup pl.file).getD ""),
        ("homology_family", pl.homologyFamily), ("source", pl.source), ("source_sha256", pl.sourceSha)]).toArray),
    ("pairs", Json.arr pairsJson.toArray),
    ("skipped_entries", Json.arr (plans.flatMap fun pl => pl.skipped.map fun (k, w) =>
      Json.mkObj [("entry", k), ("why", w)]).toArray),
    ("refused_variants", Json.arr refused.toArray),
    ("eval_ms_total", ((t1 - t0 : Nat) : Json)),
    ("cases", Json.arr (cases.map fun c => Json.mkObj [
      ("pair", c.pair), ("family", c.family), ("shape", shapeJson c.shape),
      ("verdict", c.out.verdict.name), ("detail", c.out.detail), ("binding", c.out.entry),
      ("host_lsize", match c.out.hostLsize with | some b => (b : Json) | none => Json.null),
      ("eval_ms", (c.ms : Json))]))]
  IO.FS.writeFile (System.FilePath.mk leanDir / "l5-report.json") (report.pretty ++ "\n")
  IO.println s!"cases run: {cases.size}; eval {t1 - t0} ms; {proved.size} theorems in {modules.length} modules"
  -- Each distinct reason once, with its count and first shape (every case is in the report).
  let mut reasons : Array (String × Nat × Shape) := #[]
  for c in cases do
    if c.out.verdict != .proved then
      let key := s!"{c.out.verdict.name} [{c.pair}: {c.out.entry}]: {c.out.detail}"
      match reasons.findIdx? (·.1 == key) with
      | some i => reasons := reasons.modify i fun (k, cnt, s) => (k, cnt + 1, s)
      | none => reasons := reasons.push (key, 1, c.shape)
  for (k, cnt, s) in reasons do
    IO.println s!"{cnt} x {k} (first at {s.fields})"
  return 0
