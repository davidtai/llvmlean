/-
  The claim vocabulary shared by the generator, the generated modules and the proof gate: the op
  families, the integer launch shape and its one renderer, what a pair claim compares, and the
  pieces a generated launch is built from. The claim constant itself (`PairClaim`) lives in the
  generated module `Gen.Pairs`, because it names the generated kernels.
-/
import Lean.Elab.Command
import Llvmlean.Sem

namespace Llvmlean

/-- Op families, named exactly as the ledger's `op_family` strings. -/
inductive OpFamily where
  | rms_norm
  deriving DecidableEq, Repr, Inhabited

/-- Every family, in declaration order. -/
def OpFamily.all : List OpFamily := [.rms_norm]

/-- The ledger name: the constructor's own name, read from its `Repr`. -/
def OpFamily.name (f : OpFamily) : String :=
  ((reprStr f).splitOn ".").getLast!

/-- The integer launch shape of one claim. Both kernels of a pair run at the same shape. -/
structure Shape where
  /-- Row length (`p.H`). -/
  H : Nat
  /-- Rows (`p.M`). -/
  M : Nat
  /-- Threads in the threadgroup. -/
  lsize : Nat
  /-- The threadgroup's position in the grid (the row it normalizes). -/
  tgid : Nat
  /-- `p.has_weight`. -/
  has_weight : Nat
  /-- Base address of `x` modulo the launch alignment. -/
  x_align : Nat
  deriving DecidableEq, Repr, Inhabited

/-- Each field's name and value, in declaration order (checked below against the structure). -/
def Shape.fields (s : Shape) : List (String × Nat) :=
  [("H", s.H), ("M", s.M), ("lsize", s.lsize), ("tgid", s.tgid), ("has_weight", s.has_weight),
   ("x_align", s.x_align)]

/-- The field names, in declaration order. -/
def Shape.fieldNames : List String := (default : Shape).fields.map (·.1)

open Lean in
run_cmd do
  let names := (getStructureFields (← getEnv) ``Shape).toList.map (·.toString)
  unless names == Shape.fieldNames do
    throwError "Shape.fields does not list the fields of Shape in declaration order: {names}"

/-- The one renderer of a shape: `H=256,M=1,lsize=64,tgid=0,has_weight=1,x_align=0`. -/
def Shape.render (s : Shape) : String :=
  ",".intercalate (s.fields.map fun (n, v) => s!"{n}={v}")

/-- The value of field `n`. -/
def Shape.get? (s : Shape) (n : String) : Option Nat := s.fields.lookup n

/-- Sets field `n` (other names leave the shape unchanged). -/
def Shape.set (s : Shape) (n : String) (v : Nat) : Shape :=
  match n with
  | "H" => { s with H := v }
  | "M" => { s with M := v }
  | "lsize" => { s with lsize := v }
  | "tgid" => { s with tgid := v }
  | "has_weight" => { s with has_weight := v }
  | "x_align" => { s with x_align := v }
  | _ => s

-- `set` and `get?` agree with `fields` on every field.
#guard Shape.fieldNames.all fun n =>
  ((default : Shape).set n 7).get? n == some 7 &&
    (Shape.fieldNames.filter (· != n)).all fun m => ((default : Shape).set n 7).get? m == some 0

/-- Final contents of every writable buffer after a run under the free model. -/
def buffers (f : Func) (l : Launch FT) : Except Err (List (List (Cell FT))) :=
  (runFree f l).map (writableBuffers · l)

/-- The kernel of a shape outside every binding domain: its run fails, so no claim holds there. -/
def noKernel : Func where
  name := "no binding domain holds"
  layout := Layout.llvmDefault
  params := #[]
  binds := #[.tid]
  globals := #[]
  regNames := #[]
  blocks := #[]

/-- The launch of a shape that no binding variant admits: it binds no buffer, so a run fails. -/
def noLaunch (s : Shape) : Launch FT := { lsize := s.lsize, tgid := s.tgid, regions := #[] }

/-- Base addresses for regions of the given byte sizes, placed in order from address `a`: each
    region starts at the first address at or after the previous region's end that is congruent
    to its misalignment modulo `a`. The regions are disjoint. -/
def placeBases (a : Nat) (regions : List (Nat × Nat)) : List Nat :=
  (regions.foldl (fun (cur, acc) (size, mis) =>
    let base := roundUp cur a + mis
    (base + size, acc ++ [base])) (a, ([] : List Nat))).2

/-- A `uint` (32-bit) scalar as the host writes it. -/
def uint32 (v : Nat) : Val FT := .int 32 (v % 2 ^ 32)

/-- A float literal region of `n` elements. -/
def litRegion (space base n : Nat) (t : FTy) (bits : Nat) : Region FT :=
  floatRegion space base n t fun _ => .node (.lit t bits) []

end Llvmlean
