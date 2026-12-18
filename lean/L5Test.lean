/-
  Tests of the claim generator. Each rule has a test, and a mutation that must change its
  result: the shape renderer, the device limit reader, float literals of a `const_buffer`, the
  binding expression language, spread extraction, the launch-value vocabulary, the verdict and
  location of a mutated kernel, and the agreement of `theorems.json` with the generated
  theorems' types.
-/
import Llvmlean
import Gen.Pairs
import Gen.Proofs.All

open Llvmlean

namespace L5Test

/-! ## The shape renderer and the family names -/

def s0 : Shape := { H := 256, M := 1, lsize := 64, tgid := 0, has_weight := 1, x_align := 0 }

#guard s0.render == "H=256,M=1,lsize=64,tgid=0,has_weight=1,x_align=0"
#guard (s0.set "x_align" 2).render != s0.render
#guard OpFamily.rms_norm.name == "rms_norm"

/-! ## The device limit: only `.max_threads_per_group = <n>,` lines, all equal -/

#guard (Binding.deviceMaxThreads "  .{\n        .max_threads_per_group = 1024,\n  },\n").toOption == some 1024
#guard (Binding.deviceMaxThreads "        .max_threads_per_group = 1024\n").toOption == none
#guard (Binding.deviceMaxThreads "        .max_threads_per_group = 0x400,\n").toOption == none
#guard (Binding.deviceMaxThreads ".max_threads_per_group = 1024,\n.max_threads_per_group = 512,\n").toOption == none
#guard (Binding.deviceMaxThreads "        .shared_mem_kb = 32,\n").toOption == none

/-! ## `const_buffer` values: exact bit patterns or nothing -/

#guard Binding.floatBits .bf16 ⟨10, 1⟩ == some 0x3F80
#guard Binding.floatBits .f32 ⟨10, 1⟩ == some 0x3F800000
#guard Binding.floatBits .bf16 ⟨-2, 0⟩ == some 0xC000
#guard Binding.floatBits .bf16 ⟨5, 1⟩ == some 0x3F00
#guard Binding.floatBits .bf16 ⟨1, 1⟩ == none
#guard Binding.floatBits .bf16 ⟨0, 0⟩ == some 0

/-! ## Binding expressions -/

def evalAt (src : String) (h : Nat) : Option Nat := do
  let e ← (Expr.parse src).toOption
  (Expr.evalNat (Cases.env 1024 { s0 with H := h }) Cases.noDisjoint e).toOption

def lsizeExpr := "min(max(32 * ceil(p.H / 128), 32), 1024)"
#guard evalAt lsizeExpr 256 == some 64
#guard evalAt lsizeExpr 200 == some 64
#guard evalAt lsizeExpr 129 == some 64
#guard evalAt lsizeExpr 128 == some 32
#guard evalAt lsizeExpr 4352 == some 1024
#guard evalAt "p.H / 128" 256 == some 2
#guard evalAt "p.H / 128" 200 == none
#guard (Expr.parse "p.H <= 4096 && (p.H % 4 == 0)").toOption.map (Expr.toLean Generate.fieldLean · |>.toOption)
  == some (some "((decide (s.H <= 4096)) && ((s.H % 4) == 0))")
#guard (Expr.parse "p.H - 1 > 0").toOption.map (Expr.toLean Generate.fieldLean · |>.toOption) == some none
#guard (Expr.parse "p.H >").toOption.isNone
#guard (Expr.parse "p.H > 4096 4097").toOption.isNone

/-! ## Spread extraction: integer instruction constants, and their neighbours -/

def constFunc (i : Inst) : Func where
  name := "k"
  layout := Layout.llvmDefault
  params := #[{ ty := .int 32 }, { ty := .ptr 1 }]
  binds := #[.tid, .buffer 0 1 .readWrite]
  globals := #[]
  regNames := #["%0", "%1", "%2"]
  blocks := #[{ label := "%e", term := .retVoid, insts := #[(some 2, i)] }]

#guard Cases.around (Cases.intConsts (constFunc (.icmp .ult (.int 32) (.reg 0) (.int 32 37)))) == [36, 37, 38]
#guard Cases.around (Cases.intConsts (constFunc (.icmp .ult (.int 32) (.reg 0) (.int 32 40)))) == [39, 40, 41]
#guard Cases.intConsts (constFunc (.ibin .urem {} 32 (.reg 0) (.int 32 5))) == [5]
#guard Cases.intConsts (constFunc (.select (.int 32) (.int 1 1) (.int 32 3) (.reg 0))) == [3]
-- One-bit constants and address arithmetic are not shape constants.
#guard Cases.intConsts (constFunc (.icmp .eq (.int 1) (.reg 0) (.int 1 1))) == []
#guard Cases.intConsts (constFunc (.gep true .f32 (.reg 1) [(.int 64, .int 64 9)])) == []
#guard Cases.around [0] == [0, 1]

/-! ## The launch-value vocabulary, on the vendored binding -/

def resolveText (text : String) : IO Binding.Plan := do
  let j ← IO.ofExcept (Lean.Json.parse text)
  IO.ofExcept (Binding.resolve .rms_norm j Gen.kernels)

def refusals (p : Binding.Plan) : List String :=
  p.variants.filterMap fun | .error r => some r.reason | .ok _ => none

def contains (s sub : String) : Bool := (s.splitOn sub).length > 1

/-- Resolving `text` with `old` replaced by `new` refuses every variant that used it, naming
    `want`. -/
def expectRefused (text old new want : String) : IO Unit := do
  unless contains text old do throw (IO.userError s!"`{old}` is not in the binding")
  let rs := refusals (← resolveText (text.replace old new))
  unless !rs.isEmpty && rs.all (contains · want) do
    throw (IO.userError s!"replacing `{old}` by `{new}`: expected every refusal to name `{want}`, got {rs}")

#eval show IO Unit from do
  let text ← IO.FS.readFile "pairs/rms_norm.json"
  let base ← resolveText text
  unless (refusals base).isEmpty do throw (IO.userError s!"the vendored binding has refusals: {refusals base}")
  unless base.variants.length == 6 && base.skipped.length == 4 do
    throw (IO.userError s!"expected 6 variants and 4 skipped entries, got {base.variants.length}, {base.skipped.length}")
  -- A scalar outside the vocabulary.
  expectRefused text "\"axis_size\": {\"expr\": \"p.H\"}" "\"axis_size\": {\"expr\": \"p.H + 1\"}"
    "UNSUPPORTED: scalar expression `p.H + 1`"
  -- A struct member the metadata does not have.
  expectRefused text "\"eps\": {\"expr\": \"p.eps\"}" "\"eps\": {\"expr\": \"p.epsilon\"}"
    "UNSUPPORTED: scalar expression `p.epsilon`"
  -- A binding argument the MLX metadata does not have.
  expectRefused text "\"w_stride\": {\"expr\": \"1\"}" "\"w_strides\": {\"expr\": \"1\"}"
    "binding argument `w_strides` is not an MLX argument"
  -- A QS argument name the metadata does not have.
  expectRefused text "\"out\": {\"qs_param\": \"out\"" "\"out\": {\"qs_param\": \"y\""
    "QS argument `out` has no binding"
  -- A builtin the kernel does not have under that name.
  expectRefused text "\"qs_param\": \"tgid\", \"mlx_param\": \"gid\"" "\"qs_param\": \"tgid\", \"mlx_param\": \"group\""
    "MLX argument `group` is not in the metadata"
  -- A const_buffer value that bf16 cannot hold exactly.
  let rs := refusals (← resolveText (text.replace "\"value\": 1.0" "\"value\": 0.1"))
  unless rs.length == 3 && rs.all (contains · "const_buffer value") do
    throw (IO.userError s!"const_buffer 0.1: {rs}")

/-! ## A mutated QS kernel is DIFFERENT, at the mutated instruction -/

/-- `f` with the operands of every `fmul` with two different operands swapped, and the
    locations of the swapped instructions. -/
def swapFmul (f : Func) : Func × List InstLoc :=
  let (blocks, locs) := f.blocks.toList.zipIdx.foldl (fun (bs, ls) (b, bi) =>
    let (insts, ls) := b.insts.toList.zipIdx.foldl (fun (is, ls) ((d, i), pc) =>
      match i with
      | .fbin .fmul t x y => if x != y then (is ++ [(d, .fbin .fmul t y x)], ls ++ [{ blk := bi, pc }]) else (is ++ [(d, i)], ls)
      | _ => (is ++ [(d, i)], ls)) ([], ls)
    (bs ++ [{ b with insts := insts.toArray }], ls)) ([], [])
  ({ f with blocks := blocks.toArray }, locs)

def mutated := swapFmul (qsFunc .rms_norm)

/-- Locations of the nodes from the root of `t` along `path` (the root first). -/
def pathLocs : Diff.LT → List Nat → List (Option InstLoc)
  | .node _ l _, [] => [l]
  | .node _ l args, i :: p => match args[i]? with
    | some a => l :: pathLocs a p
    | none => [l]

/-- The first difference of the mutated QS kernel against MLX at `s` lies at or below a swapped
    `fmul`. -/
def atSwapped (s : Shape) : Bool :=
  let (f, locs) := mutated
  let ql := qsLaunch .rms_norm s
  let ml := mlxLaunch .rms_norm s
  let cmp := (Cases.writableSlots ql).zip (Cases.writableSlots ml)
  match Diff.firstDifference f (mlxFunc .rms_norm s) ql ml cmp with
  | some (.cell slot off (.term path _ _)) =>
    match (run Diff.Traced f ql.trace).run with
    | .ok mem => match mem[slot]? >>= (·.cells[off]?) with
      | some (.val _ (.flt _ t)) => (pathLocs t path).any fun l => l.any (locs.contains ·)
      | _ => false
    | .error _ => false
  | _ => false

#guard Equiv.check (qsFunc .rms_norm) (mlxFunc .rms_norm s0) (qsLaunch .rms_norm s0) (mlxLaunch .rms_norm s0)
#guard !mutated.2.isEmpty
#guard !Equiv.check mutated.1 (mlxFunc .rms_norm s0) (qsLaunch .rms_norm s0) (mlxLaunch .rms_norm s0)
#guard atSwapped s0

-- The traced model erases to the free model.
#guard match (run Diff.Traced (qsFunc .rms_norm) (qsLaunch .rms_norm s0).trace).run, runFree (qsFunc .rms_norm) (qsLaunch .rms_norm s0) with
  | .ok a, .ok b => a.size == b.size && (a.toList.zip b.toList).all fun (r, r') =>
      r.cells.toList.map (fun | .val _ (.flt _ x) => some x.erase | _ => none) ==
      r'.cells.toList.map (fun | .val _ (.flt _ x) => some x | _ => none)
  | _, _ => false

#eval show IO Unit from do
  let plan ← resolveText (← IO.FS.readFile "pairs/rms_norm.json")
  let pair (f : Func) : Cases.Pair :=
    { qsFunc := f, mlxFunc := mlxFunc .rms_norm, qsLaunch := qsLaunch .rms_norm, mlxLaunch := mlxLaunch .rms_norm, check := Equiv.check }
  let o := Cases.run plan 1024 (pair (qsFunc .rms_norm)) s0
  unless o.verdict == .proved do throw (IO.userError s!"original: {o.verdict.name} {o.detail}")
  let m := Cases.run plan 1024 (pair mutated.1) s0
  unless m.verdict == .different && contains m.detail "operand path" do
    throw (IO.userError s!"mutated: {m.verdict.name} {m.detail}")
  -- A shape outside every domain, or inside two, is UNSUPPORTED, not a verdict on the kernels.
  let text ← IO.FS.readFile "pairs/rms_norm.json"
  let gap ← resolveText (text.replace "\"domain\": \"p.H > 4096\"" "\"domain\": \"p.H > 5000\"")
  let g := Cases.run gap 1024 (pair (qsFunc .rms_norm)) { s0 with H := 4500 }
  unless g.verdict == .unsupported && contains g.detail "no binding domain holds" do
    throw (IO.userError s!"gap: {g.verdict.name} {g.detail}")
  let overlap ← resolveText (text.replace "\"domain\": \"p.H > 4096\"" "\"domain\": \"p.H > 0\"")
  let o := Cases.run overlap 1024 (pair (qsFunc .rms_norm)) s0
  unless o.verdict == .unsupported && contains o.detail "binding domains overlap" do
    throw (IO.userError s!"overlap: {o.verdict.name} {o.detail}")
  -- A false precondition excludes the case.
  let pre ← resolveText (text.replace "threadgroup_dim_y == 1 &&" "threadgroup_dim_y == 2 &&")
  let p := Cases.run pre 1024 (pair (qsFunc .rms_norm)) s0
  unless p.verdict == .excluded && contains p.detail "threadgroup_dim_y" do
    throw (IO.userError s!"precondition: {p.verdict.name} {p.detail}")
  -- A tgid outside the binding's grid is excluded too.
  let t := Cases.run plan 1024 (pair (qsFunc .rms_norm)) { s0 with tgid := 1 }
  unless t.verdict == .excluded do throw (IO.userError s!"tgid = M: {t.verdict.name} {t.detail}")

/-! ## `theorems.json` agrees with the generated theorems' types -/

open Lean Meta in
/-- A natural-number literal as elaborated (`OfNat.ofNat Nat n _` or a raw literal). -/
def natLit? : Lean.Expr → Option Nat
  | .lit (.natVal n) => some n
  | .app (.app (.app (.const ``OfNat.ofNat _) _) (.lit (.natVal n))) _ => some n
  | _ => none

open Lean Meta in
/-- Problems of a manifest against the environment: each row's theorem has type
    `PairClaim .<op_family> ⟨n₁, …, n₆⟩` with Nat literals whose `Shape.render` is `proved_shape`,
    in module `module`. -/
def manifestProblems (j : Json) : MetaM (List String) := do
  let env ← getEnv
  let rows ← match j.getObjValAs? (Array Json) "theorems" with
    | .ok r => pure r.toList
    | .error e => return [e]
  if rows.isEmpty then return ["no theorems"]
  let mut out : List String := []
  for r in rows do
    let get (k : String) : String := (r.getObjValAs? String k).toOption.getD ""
    let name := get "name"
    let some ci := env.find? (Name.mkSimple name) | out := out ++ [s!"{name}: no such theorem"]; continue
    let ty ← instantiateMVars ci.type
    let args := ty.getAppArgs
    unless ty.getAppFn.constName? == some ``Llvmlean.PairClaim && args.size == 2 do
      out := out ++ [s!"{name}: type is not PairClaim"]; continue
    let fam := match args[0]!.constName? with
      | some n => n.getString!
      | none => ""
    if fam != get "op_family" then out := out ++ [s!"{name}: family {fam} against {get "op_family"}"]
    let sargs := args[1]!.getAppArgs.toList.filterMap natLit?
    match args[1]!.getAppFn.constName?, sargs with
    | some ``Llvmlean.Shape.mk, [h, m, l, t, w, x] =>
      let s : Shape := ⟨h, m, l, t, w, x⟩
      if s.render != get "proved_shape" then out := out ++ [s!"{name}: shape {s.render} against {get "proved_shape"}"]
    | _, _ => out := out ++ [s!"{name}: shape is not six Nat literals"]
    let modName := (env.getModuleIdxFor? ci.name).bind fun i => env.header.moduleNames[i.toNat]?
    if modName.map (·.toString) != some (get "module") then
      out := out ++ [s!"{name}: module {modName} against {get "module"}"]
  pure out

open Lean Meta in
#eval show MetaM Unit from do
  let j ← IO.ofExcept (Json.parse (← IO.FS.readFile "theorems.json"))
  let ps ← manifestProblems j
  unless ps.isEmpty do throwError "theorems.json: {ps}"
  -- Mutations of one row must each be caught.
  let rows := (j.getObjValAs? (Array Json) "theorems").toOption.getD #[]
  let row := rows[0]!
  for (k, v) in [("proved_shape", "H=1,M=1,lsize=1,tgid=0,has_weight=0,x_align=0"), ("op_family", "rms_norm_x"),
                 ("module", "Gen.Pairs"), ("name", "rms_norm_none")] do
    let bad := Json.mkObj [("theorems", Json.arr #[row.setObjVal! k (Json.str v)])]
    if (← manifestProblems bad).isEmpty then throwError "theorems.json mutation {k} := {v} was not caught"

end L5Test
