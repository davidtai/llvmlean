/-
  The first difference between two kernels' runs: a diagnostic for a pair that `check` cannot
  prove equal. It is not part of any proof. If it reports a wrong place, the report is wrong but
  the verdict is not.

  The traced model builds the same terms as `Free`, but every node also records the instruction
  that made it. Erasing the locations gives back exactly the `Free` term.
-/
import Llvmlean.Sem

namespace Llvmlean.Diff

/-- A float term whose nodes record the instruction that made them (`none` for inputs and
    literals). -/
inductive LT where
  | node (h : Head) (loc : Option InstLoc) (args : List LT)
  deriving Repr, Inhabited

def LT.head : LT → Head
  | .node h _ _ => h

def LT.loc : LT → Option InstLoc
  | .node _ l _ => l

mutual
def LT.erase : LT → FT
  | .node h _ as => .node h (LT.eraseList as)

def LT.eraseList : List LT → List FT
  | [] => []
  | a :: as => a.erase :: LT.eraseList as
end

mutual
/-- The `LT` of a term with no locations. -/
def _root_.Llvmlean.FT.trace : FT → LT
  | .node h as => .node h none (FT.traceList as)

def _root_.Llvmlean.FT.traceList : List FT → List LT
  | [] => []
  | a :: as => a.trace :: FT.traceList as
end

/-- `Free` with locations. -/
def Traced : FloatModel Id LT where
  lit t b := pure (.node (.lit t b) none [])
  bin l op t a b := pure (.node (.bin op t) l [a, b])
  neg l t a := pure (.node (.neg t) l [a])
  ext l s d a := pure (.node (.ext s d) l [a])
  trunc l s d a := pure (.node (.trunc s d) l [a])
  ofUInt l t w n := pure (.node (.ofUInt t w n) l [])
  ofSInt l t w n := pure (.node (.ofSInt t w n) l [])
  call l p xs := pure (.node (.call p) l xs)
  simdSum l t lanes := pure (.node (.simdSum t (lanes.map Option.isSome)) l (lanes.filterMap id))
  simdBroadcast l t lanes k :=
    pure (.node (.simdBroadcast t k (lanes.map Option.isSome)) l (lanes.filterMap id))

/-! ## Launches over traced terms -/

def _root_.Llvmlean.Val.trace : Val FT → Val LT
  | .int w v => .int w v
  | .flt t x => .flt t x.trace
  | .ptr r o => .ptr r o
  | .vec xs => .vec (xs.attach.map fun ⟨x, _⟩ => Val.trace x)
  | .poison => .poison

def _root_.Llvmlean.Cell.trace : Cell FT → Cell LT
  | .empty => .empty
  | .cont => .cont
  | .val t v => .val t v.trace

def _root_.Llvmlean.Launch.trace (l : Launch FT) : Launch LT :=
  { l with regions := l.regions.map fun r => { r with cells := r.cells.map Cell.trace } }

/-! ## The walk -/

/-- One side of a difference: the head of the differing node and the instruction that made it. -/
structure Node where
  head : Head
  loc : Option InstLoc
  deriving Repr, BEq

def LT.node? (t : LT) : Node := { head := t.head, loc := t.loc }

mutual
/-- Pre-order, operands left to right: the path (operand indices) to the first pair of nodes with
    different heads or different operand counts, and those two nodes. -/
def walk : LT → LT → Option (List Nat × Node × Node)
  | a@(.node h _ as), b@(.node h' _ bs) =>
    if h != h' || as.length != bs.length then some ([], a.node?, b.node?) else walkList 0 as bs

def walkList : Nat → List LT → List LT → Option (List Nat × Node × Node)
  | i, a :: as, b :: bs => match walk a b with
    | some (p, x, y) => some (i :: p, x, y)
    | none => walkList (i + 1) as bs
  | _, _, _ => none
end

/-- What differs in one memory cell. -/
inductive CellDiff where
  /-- Both cells hold floats of the same type; the terms differ at `path`. -/
  | term (path : List Nat) (left right : Node)
  /-- The cells differ in kind, type or a non-float value (for example a written cell against an
      unwritten one). -/
  | shape (left right : String)
  deriving Repr

private def cellStr : Cell LT → String
  | .empty => "empty"
  | .cont => "cont"
  | .val t (.flt _ x) => s!"{repr t} float {repr x.head}"
  | .val t (.int w v) => s!"{repr t} int i{w} {v}"
  | .val t (.ptr r o) => s!"{repr t} ptr region {r} offset {o}"
  | .val t (.vec _) => s!"{repr t} vector"
  | .val t .poison => s!"{repr t} poison"

private def shape (a b : Cell LT) : Option CellDiff := some (.shape (cellStr a) (cellStr b))

def cellDiff (a b : Cell LT) : Option CellDiff :=
  match a, b with
  | .empty, .empty | .cont, .cont => none
  | .val t (.flt u x), .val t' (.flt u' y) =>
    if t != t' || u != u' then shape a b
    else (walk x y).map fun (p, l, r) => .term p l r
  | .val t (.int w v), .val t' (.int w' v') =>
    if t == t' && w == w' && v == v' then none else shape a b
  | .val t (.ptr r o), .val t' (.ptr r' o') =>
    if t == t' && r == r' && o == o' then none else shape a b
  | .val t .poison, .val t' .poison => if t == t' then none else shape a b
  | _, _ => shape a b

/-- Which kernel of the pair. -/
inductive Side where
  | left
  | right
  deriving Repr, BEq

/-- The first difference between two runs. -/
inductive Report where
  /-- A run failed. When both fail, the left one is reported. -/
  | failed (side : Side) (err : Err)
  /-- The compared region `region` has a different number of cells. -/
  | size (region left right : Nat)
  /-- The first differing cell, by region (in comparison order) and byte offset. -/
  | cell (region offset : Nat) (d : CellDiff)
  deriving Repr

def firstCell (region : Nat) : List (Cell LT) → List (Cell LT) → Nat → Option Report
  | a :: as, b :: bs, off => match cellDiff a b with
    | some d => some (.cell region off d)
    | none => firstCell region as bs (off + 1)
  | _, _, _ => none

/-- The first difference between the two runs' final memories, over the regions `cmp` (indices
    into each launch's memory, compared pairwise). `none` means the compared contents are equal. -/
def firstDifference (f g : Func) (lf lg : Launch FT) (cmp : List (Nat × Nat)) : Option Report :=
  match (run Traced f lf.trace).run, (run Traced g lg.trace).run with
  | .error e, _ => some (.failed .left e)
  | _, .error e => some (.failed .right e)
  | .ok mf, .ok mg => cmp.findSome? fun (rf, rg) =>
    let cf := (mf[rf]?.map (·.cells.toList)).getD []
    let cg := (mg[rg]?.map (·.cells.toList)).getD []
    if cf.length != cg.length then some (.size rf cf.length cg.length)
    else firstCell rf cf cg 0

/-! ## Locations as IR text -/

/-- `block label`, instruction index, and the SSA name the instruction defines. -/
def describe (f : Func) (l : InstLoc) : String :=
  match f.blocks[l.blk]? with
  | none => s!"block {l.blk}, instruction {l.pc}"
  | some b =>
    let name := match b.insts[l.pc]? with
      | some (some r, _) => (f.regNames[r]?).map (s!" ({·})") |>.getD ""
      | _ => ""
    s!"{f.name}: {b.label}, instruction {l.pc}{name}"

def describeNode (f : Func) (n : Node) : String :=
  s!"{repr n.head} at {(n.loc.map (describe f)).getD "an input or literal"}"

def Report.toString (f g : Func) : Report → String
  | .failed .left e => s!"{f.name} failed: {e.msg}{(e.loc.map (s!" at " ++ describe f ·)).getD ""}"
  | .failed .right e => s!"{g.name} failed: {e.msg}{(e.loc.map (s!" at " ++ describe g ·)).getD ""}"
  | .size r a b => s!"region {r}: {a} cells against {b}"
  | .cell r off (.shape a b) => s!"region {r} byte {off}: {a} against {b}"
  | .cell r off (.term p a b) =>
    s!"region {r} byte {off}, operand path {p}: {describeNode f a} against {describeNode g b}"

end Llvmlean.Diff
