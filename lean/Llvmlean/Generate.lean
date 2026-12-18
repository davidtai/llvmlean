/-
  Stage 1 of the claim generator: writes the Lean text of `Gen.Pairs` from resolved binding
  plans (`Binding.Plan`). The text defines the kernel pairs (`Pair`, one constructor per pair,
  named by its pair id) and their families (`Pair.family`, a literal list), and per pair the QS
  kernel (`qsFunc`), the one MLX kernel (`mlxFunc`), both launches (`qsLaunch`, `mlxLaunch`) as
  functions of the shape, and the claims `PairClaim` (every value model) and `LawfulPairClaim`
  (every lawful value model). Every number in the text comes from the binding, the kernels'
  metadata or the shape.
-/
import Llvmlean.Binding

namespace Llvmlean.Generate

open Binding
open Llvmlean.Expr (Ex)

/-- The module that defines `PairEquivClaim`, `check` and `check_sound`. -/
def equivModule : String := "Llvmlean.Equiv"

/-- The claim constant a `PairClaim` unfolds to. -/
def equivClaim : String := "Llvmlean.Equiv.PairEquivClaim"

/-- The proof of one generated theorem: `check` run compiled, then `check_sound`. -/
def proofTerm : String := "Llvmlean.Equiv.check_sound _ _ _ _ (by native_decide)"

/-- The claim constant of the generated theorems. -/
def pairClaim : String := "Gen.Pairs.PairClaim"

/-- The module that defines `LawfulPairEquivClaim`, `check_law` and `check_sound_lawful`. -/
def lawfulModule : String := "Llvmlean.Lawful"

/-- The claim constant a `LawfulPairClaim` unfolds to. -/
def lawfulEquivClaim : String := "Llvmlean.Lawful.LawfulPairEquivClaim"

/-- The proof of one generated lawful theorem: `check_law` run compiled, then
    `check_sound_lawful`. -/
def lawfulProofTerm : String := "Llvmlean.Lawful.check_sound_lawful _ _ _ _ (by native_decide)"

/-- The claim constant of the generated lawful theorems (cases `check` fails and `check_law`
    proves). -/
def lawfulPairClaim : String := "Gen.Pairs.LawfulPairClaim"

/-- `p.<field>` as Lean text over the shape `s`, and `scope_limit` as its value. -/
def fieldLean (limit : Nat) (n : String) : Except String String :=
  if n == "scope_limit" then pure (toString limit) else
  match n.splitOn "." with
  | [_, f] => if Shape.fieldNames.contains f then pure s!"s.{f}" else throw s!"`{n}` is not a shape field"
  | _ => throw s!"`{n}` is not `p.<field>`"

def ftyLean : FTy → String
  | .bf16 => ".bf16"
  | .f32 => ".f32"

def tyLean : Ty → String
  | .int w => s!"(.int {w})"
  | .bf16 => ".bf16"
  | .f32 => ".f32"
  | t => s!"({repr t})"

def svalLean : SVal → String
  | .shape f => s!"uint32 s.{f}"
  | .lit n => s!"uint32 {n}"
  | .input t id => s!"(.flt {ftyLean t} (FT.input {id} 0))"

def countLean (c : List String) : String := " * ".intercalate (c.map (s!"s.{·}"))

def elemSize (t : FTy) : Nat := t.ty.size.getD 0

/-- Size in bytes and misalignment of a fill, as Lean text. -/
def placeLean : Fill → String
  | .floats _ t c _ mis =>
    let m := match mis with
      | some f => "s." ++ f
      | none => "0"
    s!"({countLean c} * {elemSize t}, {m})"
  | .lit _ t len _ => s!"({len * elemSize t}, 0)"
  | .scalars _ size _ => s!"({size}, 0)"

def regionLean (k : Nat) : Fill → String
  | .floats sp t c id _ => s!"floatRegion {sp} (b.getD {k} 0) ({countLean c}) {ftyLean t} (FT.input {id})"
  | .lit sp t len bits => s!"litRegion {sp} (b.getD {k} 0) {len} {ftyLean t} {bits}"
  | .scalars sp size vals =>
    let vs := ", ".intercalate (vals.map fun (o, t, v) => s!"({o}, {tyLean t}, {svalLean v})")
    s!"scalarRegion {sp} (b.getD {k} 0) {size} [{vs}]"

/-- One launch as a definition over the shape. -/
def launchDef (name doc : String) (align : Nat) (p : LaunchPlan) : String :=
  let fills := p.fills.toList.zipIdx
  let places := ", ".intercalate (fills.map fun (f, _) => placeLean f)
  let regions := ",\n    ".intercalate (fills.map fun (f, k) => regionLean k f)
  s!"/-- {doc} -/
def {name} (s : Shape) : Launch FT :=
  let b := placeBases {align} [{places}]
  \{ lsize := s.lsize, tgid := s.tgid, regions := #[
    {regions}] }
"

def ident (s : String) : String := String.ofList (s.toList.map fun c => if c.isAlphanum then c else '_')

/-- The Lean condition of an expression over the shape, or a failure naming it. -/
def condLean (limit : Nat) (e : Ex) : Except String String := Expr.toLean (fieldLean limit) e

def conj (cs : List String) : String := if cs.isEmpty then "true" else " && ".intercalate cs

def resolvedOf (vs : List (Except Refused Variant)) : List Variant :=
  vs.filterMap fun | .ok v => some v | .error _ => none

/-- What a variant's launches are: its selection and both launch plans, as text. -/
def Variant.signature (v : Variant) : String :=
  s!"{v.variant}|{v.select.map Expr.Ex.text}|{repr v.qsPlan}|{repr v.mlxPlan}"

/-- The variant chain of a pair: one launch per variant when every entry of the pair gives each
    variant the same launch; else the entries are told apart by their domains. Returns the launch
    definitions and the two chains. -/
def pairLaunches (limit align : Nat) (p : PairPlan) : Except String (List String × String × String) := do
  let vs := resolvedOf p.variants
  let names := vs.foldl (fun acc v => if acc.contains v.variant then acc else acc ++ [v.variant]) []
  let uniform := names.all fun n =>
    ((vs.filter (·.variant == n)).map Variant.signature).eraseDups.length == 1
  let mut defs : List String := []
  let launches (vs : List Variant) (tag : String) : Except String (List String × String × String) := do
    let mut ds : List String := []
    let mut q := ""
    let mut m := ""
    for v in vs do
      let sel ← v.select.mapM (condLean limit)
      let nm := s!"{p.id}_{tag}{ident v.variant}"
      let doc := s!"binding entry `{v.entry}`, variant `{v.variant}`"
      ds := ds ++ [launchDef s!"qsLaunch_{nm}" s!"QS launch, {doc}." align v.qsPlan,
                   launchDef s!"mlxLaunch_{nm}" s!"MLX launch ({v.mlx.func.name}), {doc}." align v.mlxPlan]
      q := q ++ s!"if {conj sel} then qsLaunch_{nm} s else "
      m := m ++ s!"if {conj sel} then mlxLaunch_{nm} s else "
    pure (ds, q ++ "noLaunch s", m ++ "noLaunch s")
  if uniform then
    let firsts := names.filterMap fun n => vs.find? (·.variant == n)
    let (ds, q, m) ← launches firsts ""
    defs := defs ++ ds
    pure (defs, q, m)
  else
    -- Entries with different launches for one variant: the launch follows the entries' domains.
    let entries := vs.foldl (fun acc v => if acc.contains v.entry then acc else acc ++ [v.entry]) []
    let mut q := ""
    let mut m := ""
    for (e, ei) in entries.zipIdx do
      let evs := vs.filter (·.entry == e)
      let some v0 := evs.head? | continue
      let dl ← condLean limit v0.domain
      let (ds, eq, em) ← launches evs s!"{ei}_"
      defs := defs ++ ds
      q := q ++ s!"if {dl} then ({eq})\n    else "
      m := m ++ s!"if {dl} then ({em})\n    else "
    pure (defs, q ++ "noLaunch s", m ++ "noLaunch s")

/-- The source text of `Gen.Pairs` for the given plans. Pair ids that `Binding.checkPairIds`
    refuses (a duplicate, or one that does not start with a letter) refuse the module. -/
def pairsModule (plans : List Plan) (kernelModule : String) : Except String String := do
  checkPairIds ((plans.flatMap (·.pairs)).map (·.id))
  let mut ctors : List String := []
  let mut fams : List String := []
  let mut qsArms : List String := []
  let mut mlxArms : List String := []
  let mut qsLArms : List String := []
  let mut mlxLArms : List String := []
  let mut defs : List String := []
  for plan in plans do
    for p in plan.pairs do
      let c := p.id
      ctors := ctors ++ [c]
      fams := fams ++ [s!"(.{c}, \"{p.family}\")"]
      qsArms := qsArms ++ [s!"  | .{c} => {p.qs.leanName}"]
      mlxArms := mlxArms ++ [s!"  | .{c} => {p.mlx.leanName}"]
      for v in p.variants do
        if let .error r := v then
          defs := defs ++ [s!"-- UNSUPPORTED: binding entry `{r.entry}`, variant `{r.variant}`: {r.reason}\n"]
      let (ds, q, m) ← pairLaunches plan.scopeLimit plan.align p
      defs := defs ++ ds
      qsLArms := qsLArms ++ [s!"  | .{c}, s =>\n    {q}"]
      mlxLArms := mlxLArms ++ [s!"  | .{c}, s =>\n    {m}"]
  let nl := "\n"
  let ctorText := nl.intercalate (ctors.map ("  | " ++ ·))
  let famText := ",\n   ".intercalate fams
  let defsText := nl.intercalate defs
  let qsText := nl.intercalate qsArms
  let mlxText := nl.intercalate mlxArms
  let qsLText := nl.intercalate qsLArms
  let mlxLText := nl.intercalate mlxLArms
  pure s!"-- Generated by `lake exe l5-pairs` from the launch bindings in `pairs/` and the kernels'
-- `!air.kernel` metadata. Do not edit.
import Llvmlean
import {equivModule}
import {lawfulModule}
import {kernelModule}

namespace Gen.Pairs

open Llvmlean

/-- The kernel pairs: one constructor per pair, named by its pair id
    (`<qs kernel>__<mlx AIR function name>`). -/
inductive Pair where
{ctorText}
  deriving DecidableEq, Repr

/-- The family of every pair (the binding file it comes from), each pair once. -/
def Pair.family : List (Pair × String) :=
  [{famText}]

{defsText}
/-- The QS kernel of each pair. -/
def qsFunc : Pair → Func
{qsText}

/-- The one MLX kernel of each pair. -/
def mlxFunc : Pair → Func
{mlxText}

/-- The QS launch of a pair at a shape: the binding variant by its shape preconditions. -/
def qsLaunch : Pair → Shape → Launch FT
{qsLText}

/-- The MLX launch of a pair at a shape: the binding variant by its shape preconditions. -/
def mlxLaunch : Pair → Shape → Launch FT
{mlxLText}

/-- The claim of a pair at a shape: its QS kernel and its MLX kernel, launched at the same
    shape, leave equal writable buffers in every value model. -/
def PairClaim (p : Pair) (s : Shape) : Prop :=
  {equivClaim} (qsFunc p) (mlxFunc p) (qsLaunch p s) (mlxLaunch p s)

/-- The lawful claim of a pair at a shape: the same kernels and launches leave equal writable
    buffers in every lawful value model (`Llvmlean.Lawful.LawfulModel`). -/
def LawfulPairClaim (p : Pair) (s : Shape) : Prop :=
  {lawfulEquivClaim} (qsFunc p) (mlxFunc p) (qsLaunch p s) (mlxLaunch p s)

end Gen.Pairs
"

end Llvmlean.Generate
