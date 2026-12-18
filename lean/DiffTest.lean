/-
  Tests of the first-difference report on the small functions of `SemTest`.
-/
import SemTest
import Llvmlean.Diff

open Llvmlean Llvmlean.Diff SemTest

namespace DiffTest

/-- The traced run erases to the free run. -/
def erasesToFree (f : Func) (l : Launch FT) (r : Nat) (t : FTy) : Bool :=
  match (run Traced f l.trace).run, runFree f l with
  | .ok a, .ok b => (readFloats a r t).map (·.map LT.erase) == readFloats b r t
  | _, _ => false

#guard erasesToFree perThread (launch 4) 0 .f32
#guard erasesToFree casts castsLaunch 1 .bf16
#guard erasesToFree simdSum (launch 40) 0 .f32
#guard erasesToFree (phased true) (launch 2) 0 .f32

def both : List (Nat × Nat) := [(0, 0), (1, 1)]

-- A function against itself has no difference.
#guard (firstDifference casts casts castsLaunch castsLaunch both).isNone

/-- `casts` with its `fmul` changed to `fadd`. -/
def castsAdd : Func := { casts with blocks := #[{ label := "%e", term := .retVoid, insts := #[
  (some 3, .load .bf16 (.reg 0) 2),
  (some 4, .cast .fpext .bf16 .f32 (.reg 3)),
  (some 5, .fbin .fadd .f32 (.reg 4) (.reg 4)),
  (some 6, .cast .fptrunc .f32 .bf16 (.reg 5)),
  (none, .store .bf16 (.reg 6) (.reg 1) 2)] }] }

-- The difference is in out (region 1) byte 0, operand 0 of the `fptrunc`, made by instruction 2
-- on both sides.
#guard match firstDifference casts castsAdd castsLaunch castsLaunch both with
  | some (.cell 1 0 (.term [0] l r)) =>
    l == { head := .bin .fmul .f32, loc := some { blk := 0, pc := 2 } } &&
    r == { head := .bin .fadd .f32, loc := some { blk := 0, pc := 2 } }
  | _ => false

#guard ((firstDifference casts castsAdd castsLaunch castsLaunch both).map
    (·.toString casts castsAdd)) ==
  some ("region 1 byte 0, operand path [0]: Llvmlean.Head.bin (Llvmlean.FBin.fmul) (Llvmlean.FTy.f32) " ++
    "at casts: %e, instruction 2 (%5) against Llvmlean.Head.bin (Llvmlean.FBin.fadd) " ++
    "(Llvmlean.FTy.f32) at casts: %e, instruction 2 (%5)")

-- Comparing only out misses the extra write to the input; comparing both regions finds it at
-- the root of region 0's first cell: an input leaf against the `fptrunc` at instruction 3.
#guard (firstDifference casts castsAlsoIn castsLaunch castsLaunch [(1, 1)]).isNone
#guard match firstDifference casts castsAlsoIn castsLaunch castsLaunch both with
  | some (.cell 0 0 (.term [] l r)) =>
    l == { head := .input 0 0, loc := none } &&
    r == { head := .trunc .f32 .bf16, loc := some { blk := 0, pc := 3 } }
  | _ => false

-- A failing run is the first difference, with its location.
#guard match firstDifference perThread race (launch 2) (launch 2) [(0, 0)] with
  | some (.failed .right e) => e.loc == some { blk := 0, pc := 0 }
  | _ => false

-- An unwritten output element (its input leaf) against a written one differs at the root.
#guard match firstDifference perThread perThread (launch 4) (launch 3) [(0, 0)] with
  | some (.cell 0 12 (.term [] l r)) => l.head == .bin .fadd .f32 && r.head == .input 0 3
  | _ => false

end DiffTest
