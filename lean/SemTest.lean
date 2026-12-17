/-
  Tests of the interpreter rules on small hand-built functions, under the free model.
-/
import Llvmlean

open Llvmlean

namespace SemTest

def isErr {ε α} : Except ε α → Bool
  | .error _ => true
  | .ok _ => false

def okIs (r : Except String (Val FT)) (v : Val FT) : Bool :=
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
#guard isErr (evalIBin (F := FT) .udiv {} 8 1 0)
#guard isErr (evalIBin (F := FT) .sdiv {} 8 0x80 0xFF)
#guard okIs (evalIBin .srem {} 8 0xF9 2) (.int 8 0xFF)
#guard evalICmp (F := FT) .slt {} 8 0xFF 0 == .int 1 1
#guard evalICmp (F := FT) .ult {} 8 0xFF 0 == .int 1 0
#guard evalICmp (F := FT) .ult { samesign := true } 8 0xFF 0 == .poison

def x (i : Nat) : FT := FT.input 0 i
def add (a b : FT) : FT := .node (.bin .fadd .f32) [a, b]

/-- Parameters: `%0` = out (device f32 buffer), `%1` = tid. -/
def params : Array Param := #[{ ty := .ptr 1 }, { ty := .int 32 }]

def launch (n : Nat) : Launch FT where
  lsize := n
  tgid := 0
  regions := #[floatRegion 1 0x1000 64 .f32 x]

def tgGlobal : Array Global := #[{ name := "@tg", ty := .arr 32 .f32, space := 3, align := 4 }]

/-- Every thread writes its tid-th element: out[tid] = x[tid] + x[tid]. -/
def perThread : Func where
  name := "perThread"
  params := params
  binds := #[.buffer 0 1 .readWrite, .tid]
  globals := #[]
  regNames := #["%0", "%1", "%2", "%3", "%4", "%5"]
  blocks := #[{ label := "%e", term := .retVoid, insts := #[
    (some 2, .cast .zext {} (.int 32) (.int 64) (.reg 1)),
    (some 3, .gep true true .f32 (.reg 0) [(.int 64, .reg 2)]),
    (some 4, .load .f32 (.reg 3) 4),
    (some 5, .fbin .fadd .f32 (.reg 4) (.reg 4)),
    (none, .store .f32 (.reg 5) (.reg 3) 4)] }]

#guard match runFree perThread (launch 4) with
  | .ok mem => (readFloats mem 0 .f32).take 5 ==
      [some (add (x 0) (x 0)), some (add (x 1) (x 1)), some (add (x 2) (x 2)), some (add (x 3) (x 3)), some (x 4)]
  | .error _ => false

/-- Every thread writes element 0: a data race. -/
def race : Func := { perThread with blocks := #[{ label := "%e", term := .retVoid, insts := #[
  (none, .store .f32 (.flt .f32 0) (.reg 0) 4)] }] }

#guard isErr (runFree race (launch 2))
#guard !isErr (runFree race (launch 1))

-- An error names the thread and the instruction.
#guard match runFree race (launch 2) with
  | .error e => e.tid == some 1 && e.loc == some { blk := 0, pc := 0 }
  | .ok _ => false

/-- Reads threadgroup memory before any write. -/
def uninit : Func := { perThread with globals := tgGlobal, blocks := #[{ label := "%e", term := .retVoid, insts := #[
  (some 2, .load .f32 (.glob 0) 4)] }] }

#guard isErr (runFree uninit (launch 1))

/-- Only thread 0 reaches the barrier. -/
def divergentBarrier : Func := { perThread with blocks := #[
  { label := "%e", insts := #[(some 2, .icmp .eq {} (.int 32) (.reg 1) (.int 32 0))], term := .condbr (.reg 2) 1 2 },
  { label := "%b", insts := #[(none, .call .wgBarrier [.int 32 2, .int 32 5, .int 32 1])], term := .br 2 },
  { label := "%r", insts := #[], term := .retVoid }] }

#guard isErr (runFree divergentBarrier (launch 2))
#guard !isErr (runFree divergentBarrier (launch 1))

/-- Each thread stores to threadgroup memory, a barrier ends the phase, then thread 0 reads
    the first two slots and writes their sum to out[0]. Without the barrier it is a race. -/
def phased (withBarrier : Bool) : Func :=
  let store : Array (Option Nat × Inst) := #[
    (some 2, .cast .zext {} (.int 32) (.int 64) (.reg 1)),
    (some 3, .gep true true .f32 (.glob 0) [(.int 64, .reg 2)]),
    (some 4, .cast .uitofp {} (.int 32) .f32 (.reg 1)),
    (none, .store .f32 (.reg 4) (.reg 3) 4)]
  let bar : Array (Option Nat × Inst) := if withBarrier then #[(none, .call .wgBarrier [.int 32 2, .int 32 5, .int 32 1])] else #[]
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

#guard match runFree (phased true) (launch 2) with
  | .ok mem => (readFloats mem 0 .f32).head? == some (some (add (.node (.ofUInt .f32 32 0) []) (.node (.ofUInt .f32 32 1) [])))
  | .error _ => false
#guard isErr (runFree (phased false) (launch 2))

/-- `simd_sum` over the active lanes, written to out[63] by thread 32 (lane 0 of simdgroup 1).
    With 40 threads the second simdgroup has 8 active lanes; lanes 8..31 are `inactive`.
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

#guard match runFree simdSum (launch 40) with
  | .ok mem => (readFloats mem 0 .f32)[63]? == some (some (.node (.simdSum .f32)
      ((List.range 32).map fun l => if l < 8 then x (32 + l) else .node .inactive [])))
  | .error _ => false

/-- `llvm.fmuladd` is one opaque operation, not a multiply followed by an add. -/
def fmuladd : Func := { perThread with blocks := #[{ label := "%e", term := .retVoid, insts := #[
  (some 2, .cast .zext {} (.int 32) (.int 64) (.reg 1)),
  (some 3, .gep true true .f32 (.reg 0) [(.int 64, .reg 2)]),
  (some 4, .load .f32 (.reg 3) 4),
  (some 5, .call (.fmuladd .f32) [.reg 4, .reg 4, .reg 4]),
  (none, .store .f32 (.reg 5) (.reg 3) 4)] }] }

#guard match runFree fmuladd (launch 1) with
  | .ok mem => (readFloats mem 0 .f32).head? == some (some (.node (.call (.fmuladd .f32)) [x 0, x 0, x 0]))
  | .error _ => false

/-- llvmlean#1 finding 5: `fpext` and `fptrunc` stay nodes; the bf16 value is never the f32 one.
    out_bf16[0] = fptrunc(fpext(in_bf16[0]) * fpext(in_bf16[0])). -/
def casts : Func where
  name := "casts"
  params := #[{ ty := .ptr 1 }, { ty := .ptr 1 }, { ty := .int 32 }]
  binds := #[.buffer 0 1 .read, .buffer 1 1 .readWrite, .tid]
  globals := #[]
  regNames := #["%0", "%1", "%2", "%3", "%4", "%5", "%6"]
  blocks := #[{ label := "%e", term := .retVoid, insts := #[
    (some 3, .load .bf16 (.reg 0) 2),
    (some 4, .cast .fpext {} .bf16 .f32 (.reg 3)),
    (some 5, .fbin .fmul .f32 (.reg 4) (.reg 4)),
    (some 6, .cast .fptrunc {} .f32 .bf16 (.reg 5)),
    (none, .store .bf16 (.reg 6) (.reg 1) 2)] }]

def castsLaunch : Launch FT where
  lsize := 1
  tgid := 0
  regions := #[floatRegion 1 0x1000 1 .bf16 (FT.input 0), floatRegion 1 0x2000 1 .bf16 (FT.input 1)]

#guard match runFree casts castsLaunch with
  | .ok mem =>
    let e : FT := .node (.ext .bf16 .f32) [FT.input 0 0]
    (readFloats mem 1 .bf16).head? == some (some (.node (.trunc .f32 .bf16) [.node (.bin .fmul .f32) [e, e]]))
  | .error _ => false

-- Division with a poison dividend still fails on a divisor that can trap.
def poisonDiv (y : Nat) : Func := { perThread with blocks := #[{ label := "%e", term := .retVoid, insts := #[
  (some 2, .ibin .sdiv {} 32 (.poison (.int 32)) (.int 32 y))] }] }
#guard isErr (runFree (poisonDiv 0) (launch 1))
#guard isErr (runFree (poisonDiv 0xFFFFFFFF) (launch 1))
#guard !isErr (runFree (poisonDiv 2) (launch 1))

/-- Runs `insts` in one thread of `perThread`'s signature (%0 = out f32 buffer, %1 = tid);
    registers 2..9 are free. -/
def body (insts : Array (Option Nat × Inst)) : Func :=
  { perThread with
    regNames := #["%0", "%1", "%2", "%3", "%4", "%5", "%6", "%7", "%8", "%9"]
    blocks := #[{ label := "%e", term := .retVoid, insts }] }

def out0 (f : Func) : Option (Option FT) :=
  match runFree f (launch 1) with
  | .ok mem => (readFloats mem 0 .f32).head?
  | .error _ => none

-- Private memory: an alloca is per thread; a dynamic-index store then load returns the value.
#guard out0 (body #[
  (some 2, .alloca (.arr 4 .f32) 4),
  (some 3, .gep true false (.arr 4 .f32) (.reg 2) [(.int 64, .int 64 0), (.int 64, .int 64 3)]),
  (some 4, .load .f32 (.reg 0) 4),
  (none, .store .f32 (.reg 4) (.reg 3) 4),
  (some 5, .load .f32 (.reg 3) 4),
  (none, .store .f32 (.reg 5) (.reg 0) 4)]) == some (some (x 0))
-- Reading an alloca slot never written, or after lifetime.end, fails.
#guard out0 (body #[
  (some 2, .alloca (.arr 4 .f32) 4),
  (some 3, .load .f32 (.reg 2) 4)]) == none
#guard out0 (body #[
  (some 2, .alloca .f32 4),
  (none, .store .f32 (.flt .f32 0) (.reg 2) 4),
  (some 3, .cast .bitcast {} (.ptr 0) (.ptr 0) (.reg 2)),
  (none, .call .lifetimeEnd [.int 64 4, .reg 3]),
  (some 4, .load .f32 (.reg 2) 4)]) == none
-- An alloca's address is not modelled (ptrtoint fails), so it cannot escape.
#guard out0 (body #[
  (some 2, .alloca .f32 4),
  (some 3, .cast .ptrtoint {} (.ptr 0) (.int 64) (.reg 2))]) == none
-- Struct GEP: field 2 of { i32, float, [2 x bfloat] } is at byte 8; a constant struct buffer.
#guard (fieldOffset [.int 32, .f32, .arr 2 .bf16] 2 0).map (·.1) == some 8
#guard Ty.size (.struct [.int 32, .bf16, .f32]) == some 12
#guard Ty.size (.vec 3 .f32) == none
-- A bitcast across address spaces fails; freeze of poison fails; freeze of a value is the value.
#guard out0 (body #[(some 2, .cast .bitcast {} (.ptr 1) (.ptr 3) (.reg 0))]) == none
#guard out0 (body #[(some 2, .freeze .f32 (.undef .f32))]) == none
#guard out0 (body #[
  (some 4, .load .f32 (.reg 0) 4),
  (some 5, .freeze .f32 (.reg 4)),
  (none, .store .f32 (.reg 5) (.reg 0) 4)]) == some (some (x 0))
-- air.convert.f.f32.u.i32 is the same node as uitofp; only the (2, 5, 1) barrier is accepted.
#guard out0 (body #[
  (some 2, .call .convertF32U32 [.int 32 7]),
  (none, .store .f32 (.reg 2) (.reg 0) 4)]) == some (some (.node (.ofUInt .f32 32 7) []))
#guard out0 (body #[(none, .call .wgBarrier [.int 32 2])]) == none
-- A writeonly parameter cannot be loaded.
#guard isErr (runFree { perThread with params := #[{ ty := .ptr 1, writeonly := true }, { ty := .int 32 }] } (launch 1))

-- Poison: a branch on poison and a store of poison fail.
def branchPoison : Func := { perThread with blocks := #[
  { label := "%e", insts := #[], term := .condbr (.poison (.int 1)) 0 0 }] }
#guard isErr (runFree branchPoison (launch 1))

def storePoison : Func := { perThread with blocks := #[{ label := "%e", term := .retVoid, insts := #[
  (none, .store .f32 (.poison .f32) (.reg 0) 4)] }] }
#guard isErr (runFree storePoison (launch 1))

-- A misaligned access and a store to a constant buffer fail.
def misaligned : Func := { perThread with blocks := #[{ label := "%e", term := .retVoid, insts := #[
  (some 2, .gep true true (.int 8) (.reg 0) [(.int 64, .int 64 2)]),
  (some 3, .load .f32 (.reg 2) 4)] }] }
#guard isErr (runFree misaligned (launch 1))

-- Binding comes from `binds`: a missing slot, two parameters on one slot, an address-space
-- mismatch, a write-only buffer and a binds/params count mismatch all fail; a `.read` buffer
-- is read-only.
#guard isErr (runFree perThread { launch 1 with regions := #[] })
#guard isErr (runFree { perThread with binds := #[.buffer 0 2 .readWrite, .tid] } (launch 1))
#guard isErr (runFree { perThread with binds := #[.buffer 0 1 .write, .tid] } (launch 1))
#guard isErr (runFree { perThread with binds := #[.buffer 0 1 .readWrite] } (launch 1))
#guard isErr (runFree { perThread with binds := #[.buffer 0 1 .read, .tid] } (launch 1))
#guard isErr (runFree { casts with binds := #[.buffer 0 1 .read, .buffer 0 1 .readWrite, .tid] } castsLaunch)
#guard isErr (runFree { perThread with binds := #[.tid, .tid] } (launch 1))

def constStore : Func := { perThread with params := #[{ ty := .ptr 2 }, { ty := .int 32 }], binds := #[.buffer 0 2 .read, .tid], blocks := #[
  { label := "%e", term := .retVoid, insts := #[(none, .store .f32 (.flt .f32 0) (.reg 0) 4)] }] }
#guard isErr (runFree constStore { launch 1 with regions := #[floatRegion 2 0x1000 4 .f32 x] })

end SemTest
