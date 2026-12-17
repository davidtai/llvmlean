/-
  Tests of the interpreter rules on small hand-built functions.
-/
import Llvmlean

open Llvmlean

namespace SemTest

def isErr {α} : Except String α → Bool
  | .error _ => true
  | .ok _ => false

def okIs (r : Except String Val) (v : Val) : Bool :=
  match r with
  | .ok x => x == v
  | .error _ => false

-- Integer poison flags and undefined behaviour.
#guard okIs (evalIBin .add { nuw := true } 8 200 100) .poison
#guard okIs (evalIBin .add {} 8 200 100) (.int 8 44)
#guard okIs (evalIBin .add { nsw := true } 8 100 100) .poison
#guard okIs (evalIBin .sub { nuw := true } 8 1 2) .poison
#guard okIs (evalIBin .shl {} 8 1 8) .poison
#guard okIs (evalIBin .shl { nuw := true } 8 0x81 1) .poison
#guard okIs (evalIBin .ashr {} 8 0x80 1) (.int 8 0xC0)
#guard okIs (evalIBin .lshr { exact := true } 8 3 1) .poison
#guard okIs (evalIBin .or { disjoint := true } 8 1 3) .poison
#guard okIs (evalIBin .or { disjoint := true } 8 1 2) (.int 8 3)
#guard isErr (evalIBin .udiv {} 8 1 0)
#guard isErr (evalIBin .sdiv {} 8 0x80 0xFF)
#guard okIs (evalIBin .srem {} 8 0xF9 2) (.int 8 0xFF)
#guard evalICmp .slt {} 8 0xFF 0 == .int 1 1
#guard evalICmp .ult {} 8 0xFF 0 == .int 1 0
#guard evalICmp .ult { samesign := true } 8 0xFF 0 == .poison

/-- Parameters: `%0` = out (device f32 buffer), `%1` = tid. -/
def params : Array Param := #[{ ty := .ptr 1 }, { ty := .int 32 }]

def launch (n : Nat) : Launch where
  lsize := n
  tgid := 0
  regions := #[floatRegion 1 0x1000 0 64 .f32]
  args := #[.buf 0, .tid]

def tgGlobal : Array Global := #[{ name := "@tg", ty := .arr 32 .f32, space := 3, align := 4 }]

/-- Every thread writes its tid-th element: out[tid] = x[tid] + x[tid]. -/
def perThread : Func where
  name := "perThread"
  params := params
  globals := #[]
  regNames := #["%0", "%1", "%2", "%3", "%4", "%5"]
  blocks := #[{ label := "%e", term := .retVoid, insts := #[
    (some 2, .cast .zext {} (.int 32) (.int 64) (.reg 1)),
    (some 3, .gep true true .f32 (.reg 0) [(.int 64, .reg 2)]),
    (some 4, .load .f32 (.reg 3) 4),
    (some 5, .fbin .fadd .f32 (.reg 4) (.reg 4)),
    (none, .store .f32 (.reg 5) (.reg 3) 4)] }]

#guard match run perThread (launch 4) with
  | .ok mem => (readFloats mem 0 .f32).take 5 ==
      [some (.bin .fadd .f32 (.input 0 0) (.input 0 0)), some (.bin .fadd .f32 (.input 0 1) (.input 0 1)),
       some (.bin .fadd .f32 (.input 0 2) (.input 0 2)), some (.bin .fadd .f32 (.input 0 3) (.input 0 3)),
       some (.input 0 4)]
  | .error _ => false

/-- Every thread writes element 0: a data race. -/
def race : Func := { perThread with blocks := #[{ label := "%e", term := .retVoid, insts := #[
  (none, .store .f32 (.flt .f32 0) (.reg 0) 4)] }] }

#guard isErr (run race (launch 2))
#guard !isErr (run race (launch 1))

/-- Reads threadgroup memory before any write. -/
def uninit : Func := { perThread with globals := tgGlobal, blocks := #[{ label := "%e", term := .retVoid, insts := #[
  (some 2, .load .f32 (.glob 0) 4)] }] }

#guard isErr (run uninit (launch 1))

/-- Only thread 0 reaches the barrier. -/
def divergentBarrier : Func := { perThread with blocks := #[
  { label := "%e", insts := #[(some 2, .icmp .eq {} (.int 32) (.reg 1) (.int 32 0))], term := .condbr (.reg 2) 1 2 },
  { label := "%b", insts := #[(none, .call .wgBarrier [.int 32 2])], term := .br 2 },
  { label := "%r", insts := #[], term := .retVoid }] }

#guard isErr (run divergentBarrier (launch 2))
#guard !isErr (run divergentBarrier (launch 1))

/-- Each thread stores to threadgroup memory, a barrier ends the phase, then thread 0 reads
    every slot and adds the first two; out[0] holds the sum. Without the barrier it is a race. -/
def phased (withBarrier : Bool) : Func :=
  let store : Array (Option Nat × Inst) := #[
    (some 2, .cast .zext {} (.int 32) (.int 64) (.reg 1)),
    (some 3, .gep true true .f32 (.glob 0) [(.int 64, .reg 2)]),
    (some 4, .cast .uitofp {} (.int 32) .f32 (.reg 1)),
    (none, .store .f32 (.reg 4) (.reg 3) 4)]
  let bar : Array (Option Nat × Inst) := if withBarrier then #[(none, .call .wgBarrier [.int 32 2])] else #[]
  { perThread with
    globals := tgGlobal
    regNames := #["%0", "%1", "%2", "%3", "%4", "%5", "%6", "%7", "%8", "%9"]
    blocks := #[
      { label := "%e", insts := store ++ bar ++ #[(some 5, .icmp .eq {} (.int 32) (.reg 1) (.int 32 0))],
        term := .condbr (.reg 5) 1 2 },
      { label := "%t0", term := .br 2, insts := #[
        (some 6, .load .f32 (.glob 0) 4),
        (some 7, .gep true true .f32 (.glob 0) [(.int 64, .int 64 1)]),
        (some 8, .load .f32 (.reg 7) 4),
        (some 9, .fbin .fadd .f32 (.reg 6) (.reg 8)),
        (none, .store .f32 (.reg 9) (.reg 0) 4)] },
      { label := "%r", insts := #[], term := .retVoid }] }

#guard match run (phased true) (launch 2) with
  | .ok mem => (readFloats mem 0 .f32).head? == some (some (.bin .fadd .f32 (.ofUInt .f32 32 0) (.ofUInt .f32 32 1)))
  | .error _ => false
#guard isErr (run (phased false) (launch 2))

/-- `simd_sum` over the active lanes, written to out[63] by thread 32 (lane 0 of simdgroup 1).
    With 40 threads the second simdgroup has 8 active lanes; lanes 8..31 are `none`.
    Writing out[0] instead would race with thread 0, which reads it. -/
def simdSum : Func := { perThread with
  regNames := #["%0", "%1", "%2", "%3", "%4", "%5", "%6", "%7"]
  blocks := #[
    { label := "%e", term := .condbr (.reg 6) 1 2, insts := #[
      (some 2, .cast .zext {} (.int 32) (.int 64) (.reg 1)),
      (some 3, .gep true true .f32 (.reg 0) [(.int 64, .reg 2)]),
      (some 4, .load .f32 (.reg 3) 4),
      (some 5, .call (.simdSum .f32) [.reg 4]),
      (some 6, .icmp .eq {} (.int 32) (.reg 1) (.int 32 32))] },
    { label := "%w", term := .br 2, insts := #[
      (some 7, .gep true true .f32 (.reg 0) [(.int 64, .int 64 63)]),
      (none, .store .f32 (.reg 5) (.reg 7) 4)] },
    { label := "%r", insts := #[], term := .retVoid }] }

#guard match run simdSum (launch 40) with
  | .ok mem => (readFloats mem 0 .f32)[63]? == some (some (.simdSum .f32
      ((List.range 32).map fun l => if l < 8 then some (.input 0 (32 + l)) else none)))
  | .error _ => false

-- Poison: a branch on poison and a store of poison fail.
def branchPoison : Func := { perThread with blocks := #[
  { label := "%e", insts := #[], term := .condbr (.poison (.int 1)) 0 0 }] }
#guard isErr (run branchPoison (launch 1))

def storePoison : Func := { perThread with blocks := #[{ label := "%e", term := .retVoid, insts := #[
  (none, .store .f32 (.poison .f32) (.reg 0) 4)] }] }
#guard isErr (run storePoison (launch 1))

-- A misaligned access and a store to a constant buffer fail.
def misaligned : Func := { perThread with blocks := #[{ label := "%e", term := .retVoid, insts := #[
  (some 2, .gep true true (.int 8) (.reg 0) [(.int 64, .int 64 2)]),
  (some 3, .load .f32 (.reg 2) 4)] }] }
#guard isErr (run misaligned (launch 1))

def constStore : Func := { perThread with params := #[{ ty := .ptr 2 }, { ty := .int 32 }], blocks := #[
  { label := "%e", term := .retVoid, insts := #[(none, .store .f32 (.flt .f32 0) (.reg 0) 4)] }] }
#guard isErr (run constStore { launch 1 with regions := #[floatRegion 2 0x1000 0 4 .f32] })

end SemTest
