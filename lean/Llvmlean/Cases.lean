/-
  Stage 2 of the claim generator, as library code: the spread of shapes (computed from the
  kernels, the binding and the pair's `lsize` bound), the pair's claimed scope, the verdict of
  one case, and the records the generated report modules are written from. A case outside the
  claimed scope gets no verdict; one inside the pair's launch region (`launchRegion`) is still
  run, and its outcome is kept as information.

  Verdicts (QS refines MLX):
  - EXCLUDED: MLX's run fails, or a binding precondition is false at the shape;
  - DIFFERENT: MLX's run succeeds and QS's fails, or both succeed and the claim's check fails
    (with the first differing cell, the operand path and both instructions);
  - PROVED: the claim's check holds (the generator emits the theorem);
  - UNSUPPORTED: a construct outside the interpreter or the binding vocabulary, named.
-/
import Llvmlean.Binding
import Llvmlean.Diff

namespace Llvmlean.Cases

open Binding
open Llvmlean.Expr (Ex)

/-! ## The spread -/

/-- Integer constants that are operands of an integer instruction (`icmp`, `select` and every
    integer binary operation) in `f`. One-bit constants are left out. -/
def intConsts (f : Func) : List Nat :=
  let ints (os : List Opnd) := os.filterMap fun
    | .int w v => if w > 1 then some v else none
    | _ => none
  (f.blocks.toList.flatMap (·.insts.toList)).flatMap fun (_, i) => match i with
    | .icmp _ _ a b => ints [a, b]
    | .select _ _ a b => ints [a, b]
    | .ibin _ _ _ a b => ints [a, b]
    | _ => []

def dedup (xs : List Nat) : List Nat := (xs.foldl (fun acc x => if acc.contains x then acc else acc ++ [x]) []).mergeSort

/-- `c - 1`, `c` and `c + 1` for each constant. -/
def around (cs : List Nat) : List Nat := dedup (cs.flatMap fun c => (if c > 0 then [c - 1] else []) ++ [c, c + 1])

/-- Powers of two up to `max`. -/
def pow2Upto (max : Nat) : List Nat := (List.range 64).map (2 ^ ·) |>.filter (· ≤ max)

/-- What the spread is built from. -/
structure SpreadInput where
  /-- Constants of both kernels of the pair. -/
  consts : List Nat
  /-- Integer literals of the binding's domains (the boundaries between MLX kernels). -/
  domainLits : List Nat := []
  /-- Upper bound of `lsize` (`lsizeBound`). -/
  lsizeMax : Nat
  /-- Bound of the base points' `H`: one above the scope constant. -/
  hCap : Nat
  /-- Powers of two of `H` go up to this: four times the largest constant the kernels and the
      domains compare against. It is also the upper bound of `H`. -/
  hPowMax : Nat := 0
  /-- Upper bound of `M`. -/
  mCap : Nat
  /-- Launch alignment and the element alignment of the aligned buffer. -/
  align : Nat
  elemAlign : Nat
  deriving Repr

/-- Legal values of each parameter, as candidates: the smallest legal values, the neighbours of
    the kernels' constants and of the domain boundaries, and powers of two up to the `lsize`
    bound (for `H`, up to `hPowMax`), each within its bound. `tgid` is filtered against `M` per
    shape. `has_weight` takes only 0 and 1: the kernels and the binding test it as a boolean
    (`p.has_weight != 0`), so other values repeat the case of 1. -/
def candidates (si : SpreadInput) (param : String) : List Nat :=
  let pool := around (si.consts ++ si.domainLits) ++ pow2Upto si.lsizeMax
  match param with
  | "H" => dedup ([1] ++ pool ++ pow2Upto si.hPowMax) |>.filter fun v => 1 ≤ v && v ≤ max si.hCap si.hPowMax
  | "M" => dedup ([1] ++ pool) |>.filter fun v => 1 ≤ v && v ≤ si.mCap
  | "lsize" => dedup ([1] ++ pool) |>.filter fun v => 1 ≤ v && v ≤ si.lsizeMax
  | "tgid" => dedup ([0] ++ pool ++ (List.range si.mCap)) |>.filter (· < si.mCap)
  | "has_weight" => [0, 1]
  | "x_align" => (List.range (si.align / max si.elemAlign 1)).map (· * si.elemAlign)
  | _ => []

/-- A deterministic pseudo-random sequence (64-bit xorshift). -/
def xorshift (x : Nat) : Nat :=
  let m := 2 ^ 64
  let x := (x ^^^ (x <<< 13)) % m
  let x := x ^^^ (x >>> 7)
  (x ^^^ (x <<< 17)) % m

/-- `n` shapes drawn from the candidates with seed `seed`. -/
def sample (si : SpreadInput) (seed n : Nat) : List Shape := Id.run do
  let mut x := seed
  let mut out : List Shape := []
  for _ in List.range n do
    let mut s : Shape := default
    for p in Shape.fieldNames do
      x := xorshift x
      let cs := if p == "tgid" then (candidates si p).filter (· < s.M) else candidates si p
      s := s.set p (cs.getD (x % max cs.length 1) 0)
    out := out ++ [s]
  pure out

/-- One parameter at a time around `base`: every candidate of every parameter. `H` is varied
    twice: with the base's `lsize`, and with the host's `lsize` for that `H` (`host`, the
    binding's `lsize_expr`) when it is a candidate. Shapes with `tgid ≥ M` are left out (the
    binding's `tgid_bound`). -/
def oneAtATime (si : SpreadInput) (host : Shape → Option Nat) (base : Shape) : List Shape :=
  let varied := Shape.fieldNames.flatMap fun p => (candidates si p).flatMap fun v =>
    let s := base.set p v
    let coupled := match p, host s with
      | "H", some l => if (candidates si "lsize").contains l then [{ s with lsize := l }] else []
      | _, _ => []
    s :: coupled
  varied.filter fun s => s.tgid < s.M

def dedupShapes (ss : List Shape) : List Shape :=
  ss.foldl (fun acc s => if acc.contains s then acc else acc ++ [s]) []

/-! ## Evaluating binding expressions at a shape -/

/-- What binding trees read besides the shape: the scope constant. -/
structure Consts where
  scopeLimit : Nat
  deriving Repr

/-- Names a tree may read at a shape: `p.<shape field>`, `scope_limit`, and a builtin of the
    entry: a QS argument its builtin rows name (`names`, `Binding.builtinNames`) whose role has
    a shape field (`Binding.builtinField`). Any other name is refused. -/
def env (k : Consts) (names : List (String × Bind)) (s : Shape) : Expr.Env := fun n =>
  match n.splitOn "." with
  | [_, f] => match s.get? f with
    | some v => pure (.int v)
    | none => throw s!"UNSUPPORTED: `{n}` has no integer value at a shape"
  | _ =>
    if n == "scope_limit" then pure (.int k.scopeLimit) else
    match names.lookup n >>= builtinField >>= s.get? with
    | some v => pure (.int v)
    | none => throw s!"UNSUPPORTED: name `{n}` in a binding tree"

/-- `disjoint` where no launch is at hand (domains, `lsize_expr`). -/
def noDisjoint : Expr.Disjoint := fun _ => throw "UNSUPPORTED: disjoint outside a precondition"

/-- Address ranges of the named buffers of a launch are pairwise disjoint. -/
def disjointIn (p : LaunchPlan) (l : Launch FT) (names : List String) : Except String Bool := do
  let ranges ← names.mapM fun n => match p.named.lookup n >>= (l.regions[·]?) with
    | some r => pure (r.base, r.base + r.cells.size)
    | none => throw s!"UNSUPPORTED: disjoint names `{n}`, not a bound buffer"
  pure <| ranges.zipIdx.all fun ((a, b), i) => ranges.zipIdx.all fun ((c, d), j) => i == j || b ≤ c || d ≤ a

/-! ## One case -/

inductive Verdict where
  | proved
  | different
  | excluded
  | unsupported
  deriving DecidableEq, Repr, Inhabited

def Verdict.name : Verdict → String
  | .proved => "PROVED"
  | .different => "DIFFERENT"
  | .excluded => "EXCLUDED"
  | .unsupported => "UNSUPPORTED"

structure Outcome where
  verdict : Verdict
  detail : String
  /-- The binding entry and variant that applied, if one did. -/
  entry : String := ""
  /-- The shape's `lsize` is the binding's `lsize_expr` (the host's dispatch). -/
  hostLsize : Option Bool := none

/-- An interpreter failure that names a construct the interpreter does not model. -/
def isUnsupportedErr (e : Err) : Bool :=
  (e.msg.splitOn "not modelled").length > 1 || (e.msg.splitOn "unsupported").length > 1

/-- The slots `writableBuffers` compares, in its order: the device buffers of the launch. -/
def writableSlots {F : Type} (l : Launch F) : List Nat :=
  (List.range l.regions.size).filter fun i => (l.regions[i]?.map (·.space)) == some 1

/-- The kernel argument bound to buffer slot `slot`, by its `air.arg_name`. -/
def slotName (f : Func) (slot : Nat) : String :=
  let idx := (List.range f.binds.size).find? fun i => match (f.binds[i]? : Option Bind) with
    | some (.buffer s _ _) => s == slot
    | _ => false
  match idx.bind (f.argNames[·]?) with
  | some n => s!"{n} (slot {slot})"
  | none => s!"slot {slot}"

/-- Text on one line, runs of white space collapsed (a `repr` may break lines). -/
def oneLine (s : String) : String :=
  String.ofList (s.toList.foldl (fun (acc : Array Char) c =>
    let c := if c.isWhitespace then ' ' else c
    if c == ' ' && acc.back? == some ' ' then acc else acc.push c) #[]).toList

/-- The first difference of two runs over the buffers `sameBuffers` compares, as text: the
    buffer and element, the operand path, and both instructions. `elem` is the element size. -/
def differenceText (f g : Func) (lf lg : Launch FT) (elem : Nat) : Option String :=
  let sf := writableSlots lf
  let sg := writableSlots lg
  if sf.length != sg.length then some s!"{sf.length} writable buffers against {sg.length}" else
  (Diff.firstDifference f g lf lg (sf.zip sg)).map fun r => oneLine <| match r with
    | .cell r off (.term p a b) =>
      s!"buffer {slotName f r} element {off / max elem 1} (byte {off}), operand path {p}: {Diff.describeNode f a} against {Diff.describeNode g b}"
    | .cell r off (.shape a b) =>
      s!"buffer {slotName f r} element {off / max elem 1} (byte {off}): {a} against {b}"
    | r => r.toString f g

def errText (f : Func) (e : Err) : String :=
  let loc := (e.loc.map fun l => s!" at {Diff.describe f l}").getD ""
  let th := (e.tid.map fun t => s!" (thread {t})").getD ""
  s!"{e.msg}{loc}{th}"

/-- The generated definitions of one pair that a case runs: the claim's own functions. -/
structure Runner where
  qsFunc : Func
  mlxFunc : Func
  qsLaunch : Shape → Launch FT
  mlxLaunch : Shape → Launch FT
  check : Func → Func → Launch FT → Launch FT → Bool

/-- The domain of a binding variant, if it parsed. -/
def domainOf : Except Refused Variant → Option Ex
  | .ok v => some v.domain
  | .error r => r.domain

/-- The builtin names of a binding variant's entry. -/
def builtinsOf : Except Refused Variant → List (String × Bind)
  | .ok v => v.builtins
  | .error r => r.builtins

/-- Where the shape lies against the pair's claimed scope (the union of its entries' domains):
    `true` when a domain holds, `false` when every domain evaluates to false, and a failure,
    naming the domain, when one does not evaluate (an unknown name, a division by zero). -/
def scopeOf (p : PairPlan) (k : Consts) (s : Shape) : Except String Bool := do
  let mut inside := false
  for v in p.variants do
    let some d := domainOf v | throw s!"UNSUPPORTED: `{entryOf v}` has no domain"
    match Expr.evalBool (env k (builtinsOf v) s) noDisjoint d with
    | .ok b => inside := inside || b
    | .error m => throw s!"UNSUPPORTED: domain {d.text} of `{entryOf v}` does not evaluate: {m}"
  pure inside

/-- The shape is a case of the pair: unless every domain evaluates to false. A domain that fails
    to evaluate makes the shape a case, and the case UNSUPPORTED (`run`); it is never counted
    outside the claimed scope. -/
def inScope (p : PairPlan) (k : Consts) (s : Shape) : Bool :=
  match scopeOf p k s with
  | .ok false => false
  | _ => true

/-- A domain without its atoms that read a builtin of the entry (`names`): the conjuncts of an
    `and` that read one are dropped, and a domain that is such an atom alone holds. What is left
    reads the shape's binding fields only. -/
def dropBuiltinAtoms (names : List (String × Bind)) (d : Ex) : Ex :=
  let readsBuiltin (e : Ex) : Bool := (Expr.names e).any fun n => (names.lookup n).isSome
  match d with
  | .and xs => .and (xs.filter (!readsBuiltin ·))
  | e => if readsBuiltin e then .and [] else e

/-- The pair's launch region: its entries' domains without their builtin atoms
    (`dropBuiltinAtoms`), so the region a binding's launch covers whatever its builtins are. A
    case outside the claimed scope but inside this region is run for information; the spread
    picks base points and host launches in it. -/
def launchRegion (p : PairPlan) : PairPlan :=
  { p with variants := p.variants.map fun
      | .ok v => .ok { v with domain := dropBuiltinAtoms v.builtins v.domain }
      | .error r => .error { r with domain := r.domain.map (dropBuiltinAtoms r.builtins) } }

/-- The `lsize` bound of a pair: the minimum of the device's maximum threads per threadgroup
    and the kernels' declared limits (`air.max_work_group_size`), with its source. -/
def lsizeBound (deviceMax : Nat) (qs mlx : Func) : Nat × String :=
  let declared (side : String) (f : Func) : List (Nat × String) :=
    match f.maxThreads with
    | some m => [(m, s!"{side} air.max_work_group_size {m}")]
    | none => []
  let all := (deviceMax, s!"device max_threads_per_group {deviceMax}") :: declared "QS" qs ++ declared "MLX" mlx
  let b := all.foldl (fun m (v, _) => min m v) deviceMax
  let undeclared := (if qs.maxThreads.isNone then ["QS"] else []) ++ (if mlx.maxThreads.isNone then ["MLX"] else [])
  let note := if undeclared.isEmpty then "" else s!"; no declared limit: {", ".intercalate undeclared}"
  (b, s!"min of {", ".intercalate (all.map (·.2))}{note}")

/-- The variant that applies at `s`: the pair's entries whose domain holds (exactly one), then
    its resolved variants whose shape preconditions hold (exactly one). -/
def pick (p : PairPlan) (k : Consts) (s : Shape) : Except String Variant := do
  let ev (names : List (String × Bind)) (e : Ex) := (Expr.evalBool (env k names s) noDisjoint e).mapError fun m =>
    s!"UNSUPPORTED: {e.text} does not evaluate: {m}"
  let mut hits : List (String × List (Except Refused Variant)) := []
  for v in p.variants do
    let (key, dom) := match v with
      | .ok v => (v.entry, some v.domain)
      | .error r => (r.entry, r.domain)
    let some d := dom | continue
    if (← ev (builtinsOf v) d) then
      hits := match hits.find? (·.1 == key) with
        | some _ => hits.map fun (k, vs) => if k == key then (k, vs ++ [v]) else (k, vs)
        | none => hits ++ [(key, [v])]
  match hits with
  | [] => throw "UNSUPPORTED: no binding domain holds at this shape"
  | [(key, vs)] =>
    let mut chosen : List Variant := []
    for v in vs do
      if let .ok v := v then
        if (← v.select.allM (ev v.builtins)) then chosen := chosen ++ [v]
    match chosen with
    | [v] => pure v
    | [] =>
      let reasons := vs.filterMap fun | .error r => some s!"{r.variant}: {r.reason}" | .ok _ => none
      throw s!"UNSUPPORTED: no variant of `{key}` applies{if reasons.isEmpty then "" else s!" ({"; ".intercalate reasons})"}"
    | _ => throw s!"UNSUPPORTED: two variants of `{key}` apply"
  | _ => throw s!"UNSUPPORTED: binding domains overlap ({", ".intercalate (hits.map (·.1))})"

/-- The element count of a float buffer at a shape (the product of its count's shape fields). -/
def floatCount (s : Shape) : Fill → Option Nat
  | .floats _ _ cnt _ _ => some (cnt.foldl (fun n f => n * (s.get? f).getD 0) 1)
  | _ => none

/-- The constant buffers of a variant fit its case: each `const_buffer.len` is at most the
    element count of the case's float buffers (`M * H` for a row-sliced buffer), the region a
    `const_buffer` stands in for. A larger one fails, naming both. -/
def constBuffersFit (v : Variant) (s : Shape) : Except String Unit := do
  let fills := v.qsPlan.fills.toList ++ v.mlxPlan.fills.toList
  let cap := (fills.filterMap (floatCount s)).foldl max 0
  for f in fills do
    if let .lit _ _ len _ := f then
      unless len ≤ cap do
        throw s!"UNSUPPORTED: const_buffer len {len} is above {cap}, the element count of the case's float buffers"

/-- The verdict of one case of a pair, at a shape in its claimed scope. -/
def run (p : PairPlan) (k : Consts) (pair : Runner) (s : Shape) : Outcome :=
  let picked : Except String Variant := do
    unless ← scopeOf p k s do throw "UNSUPPORTED: the shape is outside the claimed scope"
    let v ← pick p k s
    constBuffersFit v s
    pure v
  match picked with
  | .error m => { verdict := .unsupported, detail := m }
  | .ok v =>
    let entry := s!"{v.entry}/{v.variant}"
    let e := env k v.builtins s
    let ql := pair.qsLaunch s
    let ml := pair.mlxLaunch s
    let mf := pair.mlxFunc
    let host := (Expr.evalNat e noDisjoint v.lsizeExpr).toOption.map (· == s.lsize)
    let base : Outcome := { verdict := .unsupported, detail := "", entry, hostLsize := host }
    let dis (names : List String) : Except String Bool := do
      pure ((← disjointIn v.qsPlan ql names) && (← disjointIn v.mlxPlan ml names))
    let pre := (v.tgidBound :: v.checks).findSome? fun c =>
      match Expr.evalBool e dis c with
      | .ok true => none
      | .ok false => some (Verdict.excluded, s!"binding precondition false: {c.text}")
      | .error m => some (Verdict.unsupported, s!"precondition {c.text}: {m}")
    if let some (vd, d) := pre then { base with verdict := vd, detail := d }
    else if mf.name != v.mlx.func.name then
      { base with detail := s!"UNSUPPORTED: generated mlxFunc gives {mf.name}, the binding {v.mlx.func.name}" }
    else if pair.check pair.qsFunc mf ql ml then { base with verdict := .proved, detail := "check holds" }
    else
      match runFree mf ml, runFree pair.qsFunc ql with
      | .error me, _ =>
        if isUnsupportedErr me then { base with detail := s!"MLX: {errText mf me}" }
        else { base with verdict := .excluded, detail := s!"MLX run fails: {errText mf me}" }
      | .ok _, .error qe =>
        if isUnsupportedErr qe then { base with detail := s!"QS: {errText pair.qsFunc qe}" }
        else { base with verdict := .different, detail := s!"QS run fails: {errText pair.qsFunc qe}" }
      | .ok _, .ok _ =>
        let elem := match v.qsPlan.fills.toList.findSome? fun | .floats _ t .. => some t | _ => none with
          | some t => t.ty.size.getD 1
          | none => 1
        match differenceText pair.qsFunc mf ql ml elem with
        | some d => { base with verdict := .different, detail := d }
        | none => { base with verdict := .different, detail := "the check fails, but the free terms are equal" }

/-! ## The generated report modules

`l5-claims` writes `Gen/Manifest.lean` and `Gen/Report.lean` from the same records it writes the
theorems, `theorems.json` and `l5-report.json` from; the tests import them. -/

/-- One row of the proof-gate manifest: a generated theorem and its module. -/
structure ManifestRow where
  name : String
  module : String
  deriving Repr, BEq, Inhabited

/-- One evaluated case of the report. -/
structure ReportCase where
  pair : String
  shape : Shape
  verdict : Verdict
  deriving Repr, BEq, Inhabited

/-- The constructor of a verdict, as Lean text. -/
def Verdict.lean : Verdict → String
  | .proved => ".proved"
  | .different => ".different"
  | .excluded => ".excluded"
  | .unsupported => ".unsupported"

/-- A shape as a Lean structure instance (its fields in declaration order, Nat literals). -/
def shapeLean (s : Shape) : String :=
  "{ " ++ ", ".intercalate (s.fields.map fun (n, v) => s!"{n} := {v}") ++ " }"

def ManifestRow.lean (r : ManifestRow) : String :=
  "{ name := " ++ r.name.quote ++ ", module := " ++ r.module.quote ++ " }"

def ReportCase.lean (c : ReportCase) : String :=
  "{ pair := " ++ c.pair.quote ++ ", shape := " ++ shapeLean c.shape ++ ", verdict := " ++ c.verdict.lean ++ " }"

/-- A list of values as a Lean list literal, one element per line. -/
def listLean (xs : List String) : String :=
  if xs.isEmpty then "[]" else "[\n  " ++ ",\n  ".intercalate xs ++ "]"

end Llvmlean.Cases
