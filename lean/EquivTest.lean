/-
  Tests of the equivalence checker on tiny hand-built kernels: `check_sound` turns a kernel-evaluated
  `check` into a proof of `PairEquivClaim` for every value model.
-/
import Llvmlean.Equiv

open Llvmlean Llvmlean.Equiv

namespace EquivTest

/-- `%0` = x, `%1` = y, `%2` = out (device f32 buffers at slots 0, 1, 2), `%3` = tid. -/
def params : Array Param := #[{ ty := .ptr 1 }, { ty := .ptr 1 }, { ty := .ptr 1 }, { ty := .int 32 }]

def kernel (name : String) (insts : Array (Option Nat × Inst)) : Func where
  name := name
  layout := Layout.llvmDefault
  params := params
  binds := #[.buffer 0 1 .read, .buffer 1 1 .read, .buffer 2 1 .readWrite, .tid]
  globals := #[]
  regNames := (Array.range 11).map fun i => s!"%{i}"
  blocks := #[{ label := "%e", term := .retVoid, insts }]

/-- out[tid] = x[tid] + y[tid]. -/
def addXY : Func := kernel "addXY" #[
  (some 4, .cast .zext (.int 32) (.int 64) (.reg 3)),
  (some 5, .gep true .f32 (.reg 0) [(.int 64, .reg 4)]),
  (some 6, .load .f32 (.reg 5) 4),
  (some 7, .gep true .f32 (.reg 1) [(.int 64, .reg 4)]),
  (some 8, .load .f32 (.reg 7) 4),
  (some 9, .fbin .fadd .f32 (.reg 6) (.reg 8)),
  (some 10, .gep true .f32 (.reg 2) [(.int 64, .reg 4)]),
  (none, .store .f32 (.reg 9) (.reg 10) 4)]

/-- The same computation with other SSA numbers and the two independent loads in the other order. -/
def addXYReordered : Func := kernel "addXYReordered" #[
  (some 4, .cast .zext (.int 32) (.int 64) (.reg 3)),
  (some 7, .gep true .f32 (.reg 1) [(.int 64, .reg 4)]),
  (some 5, .load .f32 (.reg 7) 4),
  (some 8, .gep true .f32 (.reg 0) [(.int 64, .reg 4)]),
  (some 6, .load .f32 (.reg 8) 4),
  (some 10, .fbin .fadd .f32 (.reg 6) (.reg 5)),
  (some 9, .gep true .f32 (.reg 2) [(.int 64, .reg 4)]),
  (none, .store .f32 (.reg 10) (.reg 9) 4)]

/-- out[tid] = y[tid] + x[tid]: the fadd operands swapped. -/
def addYX : Func := kernel "addYX" #[
  (some 4, .cast .zext (.int 32) (.int 64) (.reg 3)),
  (some 5, .gep true .f32 (.reg 0) [(.int 64, .reg 4)]),
  (some 6, .load .f32 (.reg 5) 4),
  (some 7, .gep true .f32 (.reg 1) [(.int 64, .reg 4)]),
  (some 8, .load .f32 (.reg 7) 4),
  (some 9, .fbin .fadd .f32 (.reg 8) (.reg 6)),
  (some 10, .gep true .f32 (.reg 2) [(.int 64, .reg 4)]),
  (none, .store .f32 (.reg 9) (.reg 10) 4)]

/-- Three f32 buffers of `n` elements at slots 0, 1, 2: inputs 0 (x), 1 (y), 2 (out's initial
    contents); `n` threads. -/
def launch (n : Nat) : Launch FT where
  lsize := n
  tgid := 0
  regions := #[floatRegion 1 0x1000 n .f32 (FT.input 0), floatRegion 1 0x2000 n .f32 (FT.input 1),
    floatRegion 1 0x3000 n .f32 (FT.input 2)]

/-- Renumbering registers and reordering independent loads preserves the result in every model. -/
theorem addXY_reordered : PairEquivClaim addXY addXYReordered (launch 2) (launch 2) :=
  check_sound _ _ _ _ (by decide +kernel)

-- Float addition is not assumed commutative: swapped operands are a different term.
#guard !check addXY addYX (launch 2) (launch 2)
#guard check addXY addXYReordered (launch 2) (launch 2)

end EquivTest
