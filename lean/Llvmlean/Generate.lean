/-
  Stage 1 of the claim generator: writes the Lean text of `Gen.Pairs` from a resolved binding
  plan (`Binding.Plan`). The text defines, per family, the QS kernel (`qsFunc`), the MLX kernel
  chosen by the binding's domains (`mlxFunc`), both launches (`qsLaunch`, `mlxLaunch`) as
  functions of the shape, and the claim `PairClaim`. Every number in the text comes from the
  binding, the kernels' metadata or the shape.
-/
import Llvmlean.Binding

namespace Llvmlean.Generate

open Binding
open Llvmlean.Expr (Ex)

/-- The module that defines `PairEquivClaim`, `check` and `check_sound`. -/
def equivModule : String := "Llvmlean.Equiv"

/-- The claim constant a `PairClaim` unfolds to, as named inside `namespace Llvmlean`. -/
def equivClaim : String := "Equiv.PairEquivClaim"

/-- The proof of one generated theorem: `check` run compiled, then `check_sound`. -/
def proofTerm : String := "Llvmlean.Equiv.check_sound _ _ _ _ (by native_decide)"

/-- `p.<field>` as Lean text over the shape `s`. -/
def fieldLean (n : String) : Except String String :=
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

/-- The Lean condition of a domain, or a failure naming it. -/
def condLean (e : Ex) : Except String String := Expr.toLean fieldLean e

def conj (cs : List String) : String := if cs.isEmpty then "true" else " && ".intercalate cs

/-- The entries of a plan, each with its variants, in order. -/
def entriesOf (p : Plan) : List (String × List (Except Refused Variant)) :=
  p.variants.foldl (fun acc v =>
    let key := match v with
      | .ok v => v.entry
      | .error r => r.entry
    match acc.getLast? with
    | some (k, vs) => if k == key then acc.dropLast ++ [(k, vs ++ [v])] else acc ++ [(key, [v])]
    | none => [(key, [v])]) []

def entryDomain : List (Except Refused Variant) → Option Ex
  | (.ok v) :: _ => some v.domain
  | (.error r) :: _ => r.domain
  | [] => none

/-- The source text of `Gen.Pairs` for the given plans, and the entries whose domain has no Lean
    rendering (they never apply). -/
def pairsModule (plans : List Plan) (kernelModule : String) : Except String String := do
  let mut qsArms : List String := []
  let mut mlxArms : List String := []
  let mut qsLArms : List String := []
  let mut mlxLArms : List String := []
  let mut defs : List String := []
  for p in plans do
    let fam := p.fam.name
    qsArms := qsArms ++ [s!"  | .{fam} => {p.qs.leanName}"]
    let mut fchain := ""
    let mut qchain := ""
    let mut mchain := ""
    let mut branches : List (String × String × String × String) := []
    for ((entry, vs), ei) in (entriesOf p).zipIdx do
      let some dom := entryDomain vs | continue
      let .ok dl := condLean dom | continue
      let resolved := vs.filterMap fun | .ok v => some v | .error _ => none
      let refused := vs.filterMap fun | .ok _ => none | .error r => some r
      let func := match resolved.head? with
        | some v => v.mlx.leanName
        | none => "noKernel"
      let mut qv := ""
      let mut mv := ""
      for v in resolved do
        let sel ← v.select.mapM fun e => condLean e
        let nm := s!"{ident fam}_{ei}_{ident v.variant}"
        let doc := s!"binding entry `{entry}`, variant `{v.variant}`"
        defs := defs ++ [launchDef s!"qsLaunch_{nm}" s!"QS launch, {doc}." p.align v.qsPlan,
                         launchDef s!"mlxLaunch_{nm}" s!"MLX launch ({v.mlx.func.name}), {doc}." p.align v.mlxPlan]
        qv := qv ++ s!"if {conj sel} then qsLaunch_{nm} s else "
        mv := mv ++ s!"if {conj sel} then mlxLaunch_{nm} s else "
      for r in refused do
        defs := defs ++ [s!"-- UNSUPPORTED: binding entry `{entry}`, variant `{r.variant}`: {r.reason}\n"]
      branches := branches ++ [(dl, func, qv ++ "noLaunch s", mv ++ "noLaunch s")]
    for (dl, func, q, m) in branches do
      fchain := fchain ++ s!"if {dl} then {func}\n    else "
      qchain := qchain ++ s!"if {dl} then ({q})\n    else "
      mchain := mchain ++ s!"if {dl} then ({m})\n    else "
    mlxArms := mlxArms ++ [s!"  | .{fam}, s =>\n    {fchain}noKernel"]
    qsLArms := qsLArms ++ [s!"  | .{fam}, s =>\n    {qchain}noLaunch s"]
    mlxLArms := mlxLArms ++ [s!"  | .{fam}, s =>\n    {mchain}noLaunch s"]
  let nl := "\n"
  let defsText := nl.intercalate defs
  let qsText := nl.intercalate qsArms
  let mlxText := nl.intercalate mlxArms
  let qsLText := nl.intercalate qsLArms
  let mlxLText := nl.intercalate mlxLArms
  pure s!"-- Generated by `lake exe l5-pairs` from the launch bindings in `pairs/` and the kernels'
-- `!air.kernel` metadata. Do not edit.
import Llvmlean
import {equivModule}
import {kernelModule}

namespace Llvmlean

{defsText}
/-- The QS kernel of each family (the binding's `qs_kernel`). -/
def qsFunc : OpFamily → Func
{qsText}

/-- The MLX kernel of each family at a shape, chosen by the binding entries' domains, in order. -/
def mlxFunc : OpFamily → Shape → Func
{mlxText}

/-- The QS launch at a shape: the entry by domain, the variant by its shape preconditions. -/
def qsLaunch : OpFamily → Shape → Launch FT
{qsLText}

/-- The MLX launch at a shape: the entry by domain, the variant by its shape preconditions. -/
def mlxLaunch : OpFamily → Shape → Launch FT
{mlxLText}

/-- The claim of a family at a shape: QS and the MLX kernel the binding names, launched at the
    same shape, leave equal writable buffers in every value model. -/
def PairClaim (fam : OpFamily) (s : Shape) : Prop :=
  {equivClaim} (qsFunc fam) (mlxFunc fam s) (qsLaunch fam s) (mlxLaunch fam s)

end Llvmlean
"

end Llvmlean.Generate
