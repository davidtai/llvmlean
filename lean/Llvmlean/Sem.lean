/-
  Interpreter for `Func`: one threadgroup of a kernel.

  Integers are concrete and follow LLVM exactly, including poison-generating flags. Float values
  live in a `FloatModel`: a carrier `F` and monadic operations. `Free` is the model whose values are
  terms (`FT`). Every float operation and every rounding point (`fpext`, `fptrunc`) is a node, so
  two kernels give equal terms only if they do the same operations in the same order with the same
  rounding points. Apple primitives are opaque operations of the model.

  The interpreter fails rather than guess. A run that returns a memory is a run in which LLVM has
  no undefined behaviour along the path taken: no poison stored, branched on or used as an
  address, no out-of-bounds or misaligned access, no read of uninitialized threadgroup memory,
  no data race between threads, and every barrier and simdgroup collective reached uniformly.
-/
import Llvmlean.Ir

namespace Llvmlean

/-- Position of an instruction: block index and index within the block. -/
structure InstLoc where
  blk : Nat
  pc : Nat
  deriving DecidableEq, Repr, Inhabited

/-- The operation at the root of a float term. -/
inductive Head where
  /-- Element `idx` of input `buf` (scalars use index 0). -/
  | input (buf idx : Nat)
  | lit (t : FTy) (bits : Nat)
  | bin (op : FBin) (t : FTy)
  | neg (t : FTy)
  | ext (src dst : FTy)
  | trunc (src dst : FTy)
  | ofUInt (t : FTy) (w n : Nat)
  | ofSInt (t : FTy) (w n : Nat)
  /-- A pure primitive call (`rsqrt`, `fmuladd`). -/
  | call (p : Prim)
  /-- `active` has one entry per lane (32, in lane order): `true` for an active lane. The arguments
      are the values of the active lanes only, in lane order. -/
  | simdSum (t : FTy) (active : List Bool)
  /-- `simd_broadcast` from lane `lane`; `active` and the arguments as for `simdSum`. -/
  | simdBroadcast (t : FTy) (lane : Nat) (active : List Bool)
  deriving DecidableEq, Repr, Inhabited

/-- A float value as a term over the kernel inputs. -/
inductive FT where
  | node (h : Head) (args : List FT)
  deriving Repr, Inhabited

mutual
def FT.decEq : (a b : FT) → Decidable (a = b)
  | .node h as, .node h' bs =>
    if hh : h = h' then
      match FT.decEqList as bs with
      | isTrue ha => isTrue (by subst hh; subst ha; rfl)
      | isFalse ha => isFalse (by intro e; injection e with _ e2; exact ha e2)
    else isFalse (by intro e; injection e with e1; exact hh e1)

def FT.decEqList : (as bs : List FT) → Decidable (as = bs)
  | [], [] => isTrue rfl
  | [], _ :: _ => isFalse (by intro e; cases e)
  | _ :: _, [] => isFalse (by intro e; cases e)
  | a :: as, b :: bs =>
    match FT.decEq a b, FT.decEqList as bs with
    | isTrue h1, isTrue h2 => isTrue (by subst h1; subst h2; rfl)
    | isFalse h1, _ => isFalse (by intro e; injection e with e1; exact h1 e1)
    | _, isFalse h2 => isFalse (by intro e; injection e with _ e2; exact h2 e2)
end

instance : DecidableEq FT := FT.decEq

/-- Float operations. `loc` is the instruction that performs the operation; value models ignore it. -/
structure FloatModel (m : Type → Type) (F : Type) where
  lit : FTy → Nat → m F
  bin : InstLoc → FBin → FTy → F → F → m F
  neg : InstLoc → FTy → F → m F
  ext : InstLoc → FTy → FTy → F → m F
  trunc : InstLoc → FTy → FTy → F → m F
  ofUInt : InstLoc → FTy → Nat → Nat → m F
  ofSInt : InstLoc → FTy → Nat → Nat → m F
  /-- `rsqrt` (one argument) or `fmuladd` (three). -/
  call : InstLoc → Prim → List F → m F
  simdSum : InstLoc → FTy → List (Option F) → m F
  simdBroadcast : InstLoc → FTy → List (Option F) → Nat → m F

/-- The model whose values are the terms themselves. -/
def Free : FloatModel Id FT where
  lit t b := pure (.node (.lit t b) [])
  bin _ op t a b := pure (.node (.bin op t) [a, b])
  neg _ t a := pure (.node (.neg t) [a])
  ext _ s d a := pure (.node (.ext s d) [a])
  trunc _ s d a := pure (.node (.trunc s d) [a])
  ofUInt _ t w n := pure (.node (.ofUInt t w n) [])
  ofSInt _ t w n := pure (.node (.ofSInt t w n) [])
  call _ p xs := pure (.node (.call p) xs)
  simdSum _ t lanes := pure (.node (.simdSum t (lanes.map Option.isSome)) (lanes.filterMap id))
  simdBroadcast _ t lanes k := pure (.node (.simdBroadcast t k (lanes.map Option.isSome)) (lanes.filterMap id))

def FT.input (buf idx : Nat) : FT := .node (.input buf idx) []

inductive Val (F : Type) where
  | int (w v : Nat)
  | flt (t : FTy) (x : F)
  /-- Byte offset `off` into memory region `r`. -/
  | ptr (r : Nat) (off : Int)
  | vec (xs : List (Val F))
  | poison
  deriving Repr, BEq, Inhabited

def FTy.ty : FTy → Ty
  | .bf16 => .bf16
  | .f32 => .f32

def Ty.fty : Ty → Option FTy
  | .bf16 => some .bf16
  | .f32 => some .f32
  | _ => none

/-- Store size in bytes of a type a load or store can access: byte-sized integers, `bfloat`,
    `float`, and vectors of them (elements packed). Other types have no store size here. -/
def Ty.size : Ty → Option Nat
  | .int w => if w % 8 == 0 && w > 0 then some (w / 8) else none
  | .bf16 => some 2
  | .f32 => some 4
  | .vec n t => match t with
    | .int _ | .bf16 | .f32 => t.size.map (n * ·)
    | _ => none
  | _ => none

def roundUp (x a : Nat) : Nat := if a == 0 then x else (x + a - 1) / a * a

/-- Smallest power of two that is at least `n` (for `n` below 2^64). -/
def nextPow2 (n : Nat) : Nat := ((List.range 65).map (2 ^ ·) |>.find? (· ≥ n)).getD n

/-- Smallest entry with key above `w`, if any, else the largest entry. -/
def nearestAbove (tbl : List (Nat × Nat)) (w : Nat) : Option Nat :=
  let pick (better : Nat → Nat → Bool) (es : List (Nat × Nat)) :=
    es.foldl (fun acc e => match acc with
      | none => some e
      | some b => if better e.1 b.1 then some e else some b) none
  match pick (· < ·) (tbl.filter (·.1 > w)) with
  | some (_, a) => some a
  | none => (pick (· > ·) tbl).map (·.2)

namespace Layout

mutual
/-- ABI alignment in bytes, by LLVM's rules: an exact entry; for integers otherwise the next
    larger integer entry, else the largest; for vectors otherwise the size rounded up to a power
    of two. Floats need an exact entry. A (non-packed) struct takes its largest field's. -/
def align (L : Layout) : Ty → Option Nat
  | .int w => match L.ints.find? (·.1 == w) with
    | some (_, a) => some a
    | none => nearestAbove L.ints w
  | .bf16 => (L.floats.find? (·.1 == 16)).map (·.2)
  | .f32 => (L.floats.find? (·.1 == 32)).map (·.2)
  | .ptr s => ((L.ptrs.find? (·.1 == s)).orElse fun _ => L.ptrs.find? (·.1 == 0)).map (·.2.2)
  | .vec n t => (Ty.size (.vec n t)).map fun bytes =>
    ((L.vecs.find? (·.1 == 8 * bytes)).map (·.2)).getD (nextPow2 bytes)
  | .arr _ t => L.align t
  | .struct fs => L.alignList fs

def alignList (L : Layout) : List Ty → Option Nat
  | [] => some 1
  | t :: ts => do pure (max (← L.align t) (← L.alignList ts))
end

mutual
/-- LLVM's alloc size: the store size rounded up to the ABI alignment; arrays are `n` elements of
    the element's alloc size; a struct is its fields, each at its ABI alignment, padded to the
    struct's alignment. This is the stride of `getelementptr` and the size of a global. -/
def allocSize (L : Layout) : Ty → Option Nat
  | .arr n t => (L.allocSize t).map (n * ·)
  | .ptr s => ((L.ptrs.find? (·.1 == s)).orElse fun _ => L.ptrs.find? (·.1 == 0)).map (·.2.1)
  | .struct fs => do pure (roundUp (← L.layoutEnd fs 0) (← L.alignList fs))
  | t => do
    let s ← t.size
    let a ← L.align t
    pure (roundUp s a)

/-- End offset of fields `fs` laid out from byte `off`. -/
def layoutEnd (L : Layout) : List Ty → Nat → Option Nat
  | [], off => some off
  | t :: ts, off => do L.layoutEnd ts (roundUp off (← L.align t) + (← L.allocSize t))
end

/-- Byte offset and type of field `k` of a struct with fields `fs`, laid out from `off`. -/
def fieldOffset (L : Layout) : List Ty → Nat → Nat → Option (Nat × Ty)
  | [], _, _ => none
  | t :: _, 0, off => do pure (roundUp off (← L.align t), t)
  | t :: ts, k + 1, off => do L.fieldOffset ts k (roundUp off (← L.align t) + (← L.allocSize t))

/-- LLVM's default data layout, which a module's `target datalayout` overrides. -/
def llvmDefault : Layout where
  ints := [(1, 1), (8, 1), (16, 2), (32, 4), (64, 4)]
  floats := [(16, 2), (32, 4), (64, 8), (128, 16)]
  vecs := [(64, 8), (128, 16)]
  ptrs := [(0, 8, 8)]

end Layout

section
variable {F : Type}

mutual
def Val.hasTy : Val F → Ty → Bool
  | .poison, _ => true
  | .int w _, .int w' => w == w'
  | .flt .bf16 _, .bf16 => true
  | .flt .f32 _, .f32 => true
  | .ptr .., .ptr _ => true
  | .vec xs, .vec n t => xs.length == n && Val.allTy xs t
  | _, _ => false

def Val.allTy : List (Val F) → Ty → Bool
  | [], _ => true
  | x :: xs, t => x.hasTy t && Val.allTy xs t
end

mutual
/-- True if the value is or contains poison. -/
def Val.hasPoison : Val F → Bool
  | .poison => true
  | .vec xs => Val.anyPoison xs
  | _ => false

def Val.anyPoison : List (Val F) → Bool
  | [] => false
  | x :: xs => x.hasPoison || Val.anyPoison xs
end

def sgn (w v : Nat) : Int := if v < 2 ^ (w - 1) then v else (v : Int) - (2 ^ w : Nat)

def wrap (w : Nat) (x : Int) : Nat := (x % ((2 ^ w : Nat) : Int)).toNat

def inSigned (w : Nat) (x : Int) : Bool := -((2 ^ (w - 1) : Nat) : Int) ≤ x && x < ((2 ^ (w - 1) : Nat) : Int)

def evalIBin (op : IBin) (fl : IntFlags) (w a b : Nat) : Except String (Val F) :=
  let m := 2 ^ w
  let sa := sgn w a
  let sb := sgn w b
  let res (poisoned : Bool) (r : Nat) : Except String (Val F) := pure (if poisoned then .poison else .int w r)
  match op with
  | .add => res ((fl.nuw && a + b ≥ m) || (fl.nsw && !inSigned w (sa + sb))) ((a + b) % m)
  | .sub => res ((fl.nuw && a < b) || (fl.nsw && !inSigned w (sa - sb))) (wrap w ((a : Int) - b))
  | .mul => res ((fl.nuw && a * b ≥ m) || (fl.nsw && !inSigned w (sa * sb))) ((a * b) % m)
  | .shl =>
    if b ≥ w then pure .poison else
    let r := (a * 2 ^ b) % m
    res ((fl.nuw && a * 2 ^ b ≥ m) || (fl.nsw && sgn w r != sa * (2 ^ b : Nat))) r
  | .lshr => if b ≥ w then pure .poison else res (fl.exact && a % 2 ^ b != 0) (a / 2 ^ b)
  | .ashr => if b ≥ w then pure .poison else res (fl.exact && a % 2 ^ b != 0) (wrap w (Int.ediv sa (2 ^ b : Nat)))
  | .and => res false (a &&& b)
  | .or => res false (a ||| b)
  | .xor => res false (a ^^^ b)
  | .udiv => if b == 0 then throw "udiv by zero" else res (fl.exact && a % b != 0) (a / b)
  | .urem => if b == 0 then throw "urem by zero" else res false (a % b)
  | .sdiv =>
    if b == 0 || (sb == -1 && !inSigned w (-sa)) then throw "sdiv by zero or overflow"
    else res (fl.exact && Int.tmod sa sb != 0) (wrap w (Int.tdiv sa sb))
  | .srem =>
    if b == 0 || (sb == -1 && !inSigned w (-sa)) then throw "srem by zero or overflow"
    else res false (wrap w (Int.tmod sa sb))

def evalICmp (p : IPred) (w a b : Nat) : Val F :=
  let r : Bool := match p with
    | .eq => a == b
    | .ne => a != b
    | .ugt => decide (a > b)
    | .uge => decide (a ≥ b)
    | .ult => decide (a < b)
    | .ule => decide (a ≤ b)
    | .sgt => decide (sgn w a > sgn w b)
    | .sge => decide (sgn w a ≥ sgn w b)
    | .slt => decide (sgn w a < sgn w b)
    | .sle => decide (sgn w a ≤ sgn w b)
  .int 1 (if r then 1 else 0)

def poisonOf : Ty → Val F
  | .vec n _ => .vec (List.replicate n .poison)
  | _ => .poison

end

inductive Cell (F : Type) where
  | empty
  /-- A byte inside a value that starts at a lower offset. -/
  | cont
  | val (t : Ty) (v : Val F)
  deriving Repr, Inhabited, BEq

structure Region (F : Type) where
  space : Nat
  /-- Address of byte 0. -/
  base : Nat
  cells : Array (Cell F)
  readonly : Bool
  /-- A `writeonly` parameter: loads fail. -/
  writeonly : Bool := false
  /-- `ptrtoint` is refused (threadgroup memory, or a `captures(none)` parameter). -/
  noAddr : Bool
  /-- Per value start byte, in the current phase: the writing thread and the reading threads. -/
  writer : Array (Option Nat)
  readers : Array (List Nat)
  deriving Repr, Inhabited

def Region.new {F : Type} (space base : Nat) (cells : Array (Cell F)) (readonly : Bool := false) : Region F :=
  { space, base, cells, readonly, noAddr := false,
    writer := Array.replicate cells.size none, readers := Array.replicate cells.size [] }

abbrev Mem (F : Type) := Array (Region F)

/-- Errors carry the thread and the instruction when known. -/
structure Err where
  msg : String
  tid : Option Nat := none
  loc : Option InstLoc := none
  deriving Repr

section
variable {F : Type}

/-- Byte offsets and scalar types of the cells a load or store of `t` touches. -/
def cellsOf (t : Ty) : Except String (List (Nat × Ty)) :=
  match t with
  | .vec n e => match e.size with
    | some s => pure ((List.range n).map fun i => (i * s, e))
    | none => throw "vector of an unsized type"
  | .int _ | .bf16 | .f32 => pure [(0, t)]
  | _ => throw "load or store of an unsupported type"

def Region.noteRead (r : Region F) (pos tid : Nat) : Except String (Region F) :=
  match r.writer[pos]? with
  | some (some w) => if w != tid then throw s!"data race: thread {tid} reads byte {pos} written by thread {w}" else pure r
  | _ =>
    let rs := r.readers[pos]?.getD []
    pure { r with readers := r.readers.set! pos (if rs.contains tid then rs else tid :: rs) }

def Region.noteWrite (r : Region F) (pos tid : Nat) : Except String (Region F) :=
  match r.writer[pos]? with
  | some (some w) => if w != tid then throw s!"data race: threads {w} and {tid} write byte {pos}" else pure r
  | _ =>
    if (r.readers[pos]?.getD []).any (· != tid) then throw s!"data race: thread {tid} writes byte {pos} read by another thread"
    else pure { r with writer := r.writer.set! pos (some tid) }

/-- Checks bounds and alignment of an access of `size` bytes at `p`. -/
def access (mem : Mem F) (p : Val F) (size align : Nat) : Except String (Nat × Region F × Nat) :=
  match p with
  | .ptr r off =>
    match mem[r]? with
    | none => throw "access through a dangling pointer"
    | some reg =>
      if off < 0 || off + size > reg.cells.size then throw s!"out-of-bounds access at byte {off} of region {r}"
      else
        let o := off.toNat
        if align == 0 || (reg.base + o) % align != 0 then throw s!"misaligned access at byte {o} of region {r}"
        else pure (r, reg, o)
  | .poison => throw "access through a poison pointer"
  | _ => throw "access through a non-pointer"

def load (mem : Mem F) (tid : Nat) (t : Ty) (p : Val F) (align : Nat) : Except String (Mem F × Val F) := do
  let some size := t.size | throw "load of an unsized type"
  let (r, reg, o) ← access mem p size align
  if reg.writeonly then throw s!"load from write-only region {r}"
  let parts ← cellsOf t
  let mut reg := reg
  let mut vals : List (Val F) := []
  for (d, e) in parts do
    match reg.cells[o + d]? with
    | some (.val e' v) =>
      if e' != e then throw s!"load of {repr e} from a cell holding {repr e'}"
      reg ← reg.noteRead (o + d) tid
      vals := vals ++ [v]
    | some .empty => throw s!"read of uninitialized memory at byte {o + d} of region {r}"
    | _ => throw s!"load that splits a stored value at byte {o + d} of region {r}"
  let v ← match t, vals with
    | .vec .., _ => pure (Val.vec vals)
    | _, [x] => pure x
    | _, _ => throw "scalar load touched more than one cell"
  pure (mem.set! r reg, v)

def store (mem : Mem F) (tid : Nat) (t : Ty) (v p : Val F) (align : Nat) : Except String (Mem F) := do
  if !v.hasTy t then throw "stored value does not have the stored type"
  if v.hasPoison then throw "store of poison"
  let some size := t.size | throw "store of an unsized type"
  let (r, reg, o) ← access mem p size align
  if reg.readonly then throw s!"store to read-only region {r}"
  let parts ← cellsOf t
  let elems := match v with
    | .vec xs => xs
    | x => [x]
  let mut reg := reg
  for ((d, e), x) in parts.zip elems do
    let some s := e.size | throw "store of an unsized element"
    let pos := o + d
    let fresh := (List.range s).all fun k => match reg.cells[pos + k]? with
      | some .empty => true
      | _ => false
    let same := match reg.cells[pos]? with
      | some (.val e' _) => e' == e
      | _ => false
    if !fresh && !same then throw s!"store that splits a stored value at byte {pos} of region {r}"
    reg ← reg.noteWrite pos tid
    let mut cells := reg.cells.set! pos (.val e x)
    for k in List.range (s - 1) do
      cells := cells.set! (pos + k + 1) .cont
    reg := { reg with cells }
  pure (mem.set! r reg)

/-- Byte offset added by a `getelementptr`, or `none` for poison. Strides are LLVM alloc sizes
    under the module's data layout (so `<3 x float>` steps by 16, not 12). -/
def gepOffset (L : Layout) (src : Ty) (idx : List (Ty × Val F)) : Except String (Option Int) := do
  let mut ty := src
  let mut total : Int := 0
  let mut first := true
  for (ity, v) in idx do
    if !v.hasTy ity then throw "getelementptr index does not have its type"
    let i ← match v with
      | .int w x => pure (some (sgn w x))
      | .poison => pure none
      | _ => throw "non-integer getelementptr index"
    let some i := i | return none
    match first, ty with
    | false, .struct fs =>
      -- A struct field: its offset under the data layout.
      let some (off, fty) := (if i < 0 then none else L.fieldOffset fs i.toNat 0) | throw "struct field index out of range"
      total := total + off
      ty := fty
    | _, _ =>
      let elem ← if first then pure ty else match ty with
        | .arr _ e | .vec _ e => pure e
        | _ => throw "getelementptr into a non-aggregate"
      let some s := L.allocSize elem | throw "getelementptr over a type the data layout does not size"
      total := total + i * s
      ty := elem
    first := false
  pure (some total)

end

inductive Status (F : Type) where
  | run
  /-- Waiting at a simdgroup collective. -/
  | coll (dest : Option Nat) (p : Prim) (args : List (Val F))
  /-- Waiting at a threadgroup barrier with these memory flags. -/
  | bar (flags : Nat)
  | done
  deriving Repr, Inhabited

structure Thread (F : Type) where
  tid : Nat
  blk : Nat
  pc : Nat
  regs : Array (Option (Val F))
  status : Status F
  /-- The barrier and collective sites this thread has reached. A second arrival at one site
      fails (see `execInst`), so a site identifies its dynamic instance. -/
  arrivals : List (Nat × Nat) := []
  deriving Repr, Inhabited
structure Ctx where
  f : Func
  /-- Region index of `f.globals[0]`. -/
  globBase : Nat

section
variable {m : Type → Type} [Monad m] {F : Type} (M : FloatModel m F)

/-- Lifts a pure check into the interpreter monad. -/
def liftE {α} (e : Except String α) : ExceptT String m α := ExceptT.mk (pure e)

def zeroOf : Ty → ExceptT String m (Val F)
  | .int w => pure (.int w 0)
  | .bf16 => do pure (.flt .bf16 (← M.lit .bf16 0))
  | .f32 => do pure (.flt .f32 (← M.lit .f32 0))
  | .vec n t => do
    let z ← zeroOf t
    pure (.vec (List.replicate n z))
  | _ => throw "zeroinitializer of an unsupported type"

def evalOpnd (c : Ctx) (regs : Array (Option (Val F))) : Opnd → ExceptT String m (Val F)
  | .reg i => match regs[i]? with
    | some (some v) => pure v
    | _ => throw s!"use of {c.f.regNames[i]?.getD (toString i)} before its definition"
  | .glob g => if g < c.f.globals.size then pure (.ptr (c.globBase + g) 0) else throw "unknown global"
  | .int w v => pure (.int w v)
  | .flt t b => do pure (.flt t (← M.lit t b))
  | .zero t => zeroOf M t
  | .poison t => pure (poisonOf t)
  | .undef t => pure (poisonOf t)

def evalCast (mem : Mem F) (loc : InstLoc) (op : CastOp) (src dst : Ty) (v : Val F) :
    ExceptT String m (Val F) :=
  if !v.hasTy src then throw "cast operand does not have the source type" else
  match v with
  | .poison => pure .poison
  | _ =>
  match op, src, dst, v with
  | .zext, .int w1, .int w2, .int _ a =>
    if w2 ≤ w1 then throw "zext must widen"
    else pure (.int w2 a)
  | .sext, .int w1, .int w2, .int _ a =>
    if w2 ≤ w1 then throw "sext must widen" else pure (.int w2 (wrap w2 (sgn w1 a)))
  | .trunc, .int w1, .int w2, .int _ a =>
    if w2 ≥ w1 then throw "trunc must narrow" else
    pure (.int w2 (a % 2 ^ w2))
  | .fpext, .bf16, .f32, .flt .bf16 x => do pure (.flt .f32 (← M.ext loc .bf16 .f32 x))
  | .fptrunc, .f32, .bf16, .flt .f32 x => do pure (.flt .bf16 (← M.trunc loc .f32 .bf16 x))
  | .uitofp, .int w, d, .int _ a =>
    match d.fty with
    | some t => do pure (.flt t (← M.ofUInt loc t w a))
    | none => throw "uitofp to a non-float type"
  | .sitofp, .int w, d, .int _ a =>
    match d.fty with
    | some t => do pure (.flt t (← M.ofSInt loc t w a))
    | none => throw "sitofp to a non-float type"
  | .bitcast, .ptr s1, .ptr s2, .ptr r off =>
    if s1 == s2 then pure (.ptr r off) else throw "bitcast across address spaces"
  | .ptrtoint, .ptr _, .int w, .ptr r off =>
    match mem[r]? with
    | some reg =>
      if reg.noAddr then throw "ptrtoint of a pointer whose address is not modelled"
      else pure (.int w (wrap w ((reg.base : Int) + off)))
    | none => throw "ptrtoint of a dangling pointer"
  | _, _, _, _ => throw "unsupported or ill-typed cast"

def Thread.set (th : Thread F) (d : Option Nat) (v : Val F) : Thread F :=
  match d with
  | some i => { th with regs := th.regs.set! i (some v) }
  | none => th

/-- Enters block `target`, evaluating its leading phis against the block the thread came from. -/
def enterBlock (c : Ctx) (th : Thread F) (target : Nat) : ExceptT String m (Thread F) := do
  let some b := c.f.blocks[target]? | throw s!"branch to unknown block {target}"
  let phis := b.insts.toList.takeWhile fun (_, i) => match i with
    | .phi .. => true
    | _ => false
  let mut vals : List (Option Nat × Val F) := []
  for (d, i) in phis do
    match i with
    | .phi t inc =>
      match inc.find? (·.2 == th.blk) with
      | some (o, _) =>
        let v ← evalOpnd M c th.regs o
        if !v.hasTy t then throw "phi value does not have the phi type"
        vals := vals ++ [(d, v)]
      | none => throw s!"phi in {b.label} has no value for the predecessor {th.blk}"
    | _ => pure ()
  let th := vals.foldl (fun th (d, v) => th.set d v) th
  pure { th with blk := target, pc := phis.length }

def needFloat (t : FTy) : Val F → Except String F
  | .flt t' x => if t' == t then pure x else throw "float operand of the wrong format"
  | .poison => throw "poison passed to a primitive"
  | _ => throw "non-float operand"

def execInst (c : Ctx) (mem : Mem F) (th : Thread F) (d : Option Nat) (i : Inst) :
    ExceptT String m (Mem F × Thread F) := do
  let loc : InstLoc := { blk := th.blk, pc := th.pc }
  let ev := evalOpnd M c th.regs
  let next (v : Val F) : ExceptT String m (Mem F × Thread F) := pure (mem, { th.set d v with pc := th.pc + 1 })
  match i with
  | .ibin op fl w a b =>
    match ← ev a, ← ev b with
    | .int w1 x, .int w2 y => if w1 == w && w2 == w then next (← liftE (evalIBin op fl w x y)) else throw "integer width mismatch"
    | _, .poison =>
      match op with
      | .udiv | .urem | .sdiv | .srem => throw "division by poison"
      | _ => next .poison
    | .poison, .int _ y =>
      -- A poison dividend may be any value, so a divisor that can trap is undefined behaviour.
      match op with
      | .udiv | .urem => if y == 0 then throw "division by zero" else next .poison
      | .sdiv | .srem => if y == 0 || y == 2 ^ w - 1 then throw "signed division by zero or -1" else next .poison
      | _ => next .poison
    | .poison, _ => next .poison
    | _, _ => throw "integer operation on non-integers"
  | .icmp p t a b =>
    match t, ← ev a, ← ev b with
    | .int w, .int w1 x, .int w2 y => if w1 == w && w2 == w then next (evalICmp p w x y) else throw "icmp width mismatch"
    | _, .poison, _ | _, _, .poison => next .poison
    | _, _, _ => throw "icmp on non-integers"
  | .fbin op t a b =>
    match ← ev a, ← ev b with
    | .flt t1 x, .flt t2 y => if t1 == t && t2 == t then next (.flt t (← M.bin loc op t x y)) else throw "float format mismatch"
    | .poison, _ | _, .poison => next .poison
    | _, _ => throw "float operation on non-floats"
  | .fneg t a =>
    match ← ev a with
    | .flt t1 x => if t1 == t then next (.flt t (← M.neg loc t x)) else throw "float format mismatch"
    | .poison => next .poison
    | _ => throw "fneg of a non-float"
  | .cast op src dst a => next (← evalCast M mem loc op src dst (← ev a))
  | .select t cnd a b =>
    let x ← ev a
    let y ← ev b
    if !x.hasTy t || !y.hasTy t then throw "select arm does not have the select type"
    match ← ev cnd with
    | .int 1 1 => next x
    | .int 1 0 => next y
    | .poison => next (poisonOf t)
    | _ => throw "select on a non-i1 condition"
  | .phi .. => throw "phi after the start of its block"
  | .load t p al =>
    let (mem, v) ← liftE (load mem th.tid t (← ev p) al)
    pure (mem, { th.set d v with pc := th.pc + 1 })
  | .store t v p al =>
    let mem ← liftE (store mem th.tid t (← ev v) (← ev p) al)
    pure (mem, { th with pc := th.pc + 1 })
  | .gep inb src base idx =>
    let idxv ← idx.mapM fun (t, o) => do pure (t, ← ev o)
    match ← ev base with
    | .ptr r off =>
      match ← liftE (gepOffset c.f.layout src idxv) with
      | none => next .poison
      | some delta =>
        let off' := off + delta
        let size := (mem[r]?.map (·.cells.size)).getD 0
        let outside (o : Int) : Bool := o < 0 || o > size
        if inb && (outside off || outside off') then next .poison else next (.ptr r off')
    | .poison => next .poison
    | _ => throw "getelementptr on a non-pointer"
  | .extract vt v ix =>
    let x ← ev v
    if !x.hasTy vt then throw "extractelement operand does not have its type"
    match x, ← ev ix with
    | .vec xs, .int _ k => next (xs[k]?.getD .poison)
    | _, .poison => next .poison
    | _, _ => throw "extractelement on a non-vector"
  | .insert vt v e ix =>
    let x ← ev v
    let y ← ev e
    if !x.hasTy vt then throw "insertelement operand does not have its type"
    match x, ← ev ix with
    | .vec xs, .int _ k => next (if k < xs.length then .vec (xs.set k y) else poisonOf vt)
    | _, .poison => next (poisonOf vt)
    | _, _ => throw "insertelement on a non-vector"
  | .call p args =>
    let vs ← args.mapM ev
    match p, vs with
    | .rsqrt t, [x] => next (.flt t (← M.call loc p [← liftE (needFloat t x)]))
    | .fmuladd t, [x, y, z] =>
      let xs ← liftE ([x, y, z].mapM (needFloat t))
      next (.flt t (← M.call loc p xs))
    | .convertF32U32, [.int 32 n] => next (.flt .f32 (← M.ofUInt loc .f32 32 n))
    | .convertF32U32, [.poison] => next .poison
    | .lifetimeStart, [.int 64 _, .ptr r 0] | .lifetimeEnd, [.int 64 _, .ptr r 0] =>
      -- Before start and after end the object has no value: its cells become uninitialized.
      match mem[r]? with
      | some reg =>
        if reg.space != 0 then throw "lifetime marker on a non-private object"
        else pure (mem.set! r { reg with cells := reg.cells.map fun _ => .empty }, { th with pc := th.pc + 1 })
      | none => throw "lifetime marker on a dangling pointer"
    -- Threads meet at a barrier or collective by dynamic instance. Counting arrivals per site
    -- cannot tell a lane that skipped one loop iteration's collective (inactive there under SIMT)
    -- from one that reached it, so a site reached twice by one thread fails instead.
    | .wgBarrier, _ | .simdSum _, [_] | .simdBroadcast _, [_, _] =>
      let site := (th.blk, th.pc)
      if th.arrivals.contains site then throw "barrier or collective reached twice by one thread (inside a loop): not modelled"
      let th := { th with arrivals := site :: th.arrivals }
      match p, vs with
      -- The only barrier form observed in AIR: threadgroup memory flags (2), scope arguments (5, 1).
      | .wgBarrier, [.int 32 2, .int 32 5, .int 32 1] => pure (mem, { th with status := .bar 2 })
      | .wgBarrier, _ => throw "barrier arguments other than (2, 5, 1) are not modelled"
      | _, _ => pure (mem, { th with status := .coll d p vs })
    | _, _ => throw "primitive called with the wrong arguments"
  | .freeze t a =>
    let v ← ev a
    if !v.hasTy t then throw "freeze operand does not have its type"
    if v.hasPoison then throw "freeze of poison is not modelled"
    next v
  | .alloca t al =>
    let some size := c.f.layout.allocSize t | throw "alloca of a type the data layout does not size"
    if al == 0 then throw "alloca without alignment"
    let reg : Region F := { Region.new 0 0 (Array.replicate size .empty) with noAddr := true }
    pure (mem.push reg, { th.set d (.ptr mem.size 0) with pc := th.pc + 1 })

def execTerm (c : Ctx) (th : Thread F) : Term → ExceptT String m (Thread F)
  | .br b => enterBlock M c th b
  | .condbr cnd t f => do
    match ← evalOpnd M c th.regs cnd with
    | .int 1 1 => enterBlock M c th t
    | .int 1 0 => enterBlock M c th f
    | .poison => throw "branch on poison"
    | _ => throw "branch on a non-i1 value"
  | .retVoid => pure { th with status := .done }
  | .unreachable => throw "reached unreachable"

/-- Runs a step, attaching the thread and instruction to any error. -/
def located {α} (tid : Nat) (loc : InstLoc) (x : ExceptT String m α) : ExceptT Err m α :=
  ExceptT.mk do
    match ← x.run with
    | .ok a => pure (.ok a)
    | .error msg => pure (.error { msg, tid := some tid, loc := some loc })

/-- Runs one thread until it finishes or waits at a barrier or collective. -/
def runThread (c : Ctx) : Nat → Mem F → Thread F → ExceptT Err m (Mem F × Thread F)
  | 0, _, th => throw { msg := "out of fuel", tid := some th.tid }
  | fuel + 1, mem, th =>
    match th.status with
    | .run => do
      let some b := c.f.blocks[th.blk]? | throw { msg := "unknown block", tid := some th.tid }
      let loc : InstLoc := { blk := th.blk, pc := th.pc }
      match b.insts[th.pc]? with
      | some (d, i) =>
        let (mem, th) ← located th.tid loc (execInst M c mem th d i)
        runThread c fuel mem th
      | none =>
        let th ← located th.tid loc (execTerm M c th b.term)
        runThread c fuel mem th
    | _ => pure (mem, th)

def Thread.loc (th : Thread F) : InstLoc := { blk := th.blk, pc := th.pc }

def Status.isDone : Status F → Bool
  | .done => true
  | _ => false

/-- Resolves every simdgroup whose active lanes all wait at the same collective. -/
def resolveSimd (ths : Array (Thread F)) : ExceptT Err m (Option (Array (Thread F))) := do
  let n := ths.size
  let mut out := ths
  let mut progressed := false
  for g in List.range ((n + 31) / 32) do
    let lanes := (List.range 32).filterMap fun l => if 32 * g + l < n then some (32 * g + l) else none
    let live := lanes.filter fun t => !ths[t]!.status.isDone
    let waiting := live.filter fun t => match ths[t]!.status with
      | .coll .. => true
      | _ => false
    if waiting.isEmpty then continue
    let t0 := ths[waiting.head!]!
    let fail (msg : String) : Err := { msg := s!"simdgroup {g}: {msg}", tid := some t0.tid, loc := some t0.loc }
    if waiting.length != live.length then throw (fail "collective not reached by every active lane")
    let .coll _ p _ := t0.status | continue
    for t in waiting do
      match ths[t]!.status with
      | .coll _ p' _ => if p' != p || ths[t]!.loc != t0.loc then throw (fail "lanes wait at different collectives")
      | _ => pure ()
    let laneArg (k : Nat) : Except String (Option F) :=
      if 32 * g + k < n then
        match ths[32 * g + k]!.status with
        | .coll _ _ (x :: _) => match p with
          | .simdSum t | .simdBroadcast t => some <$> needFloat t x
          | _ => throw "unknown collective"
        | _ => pure none
      else pure none
    let vals ← match (List.range 32).mapM laneArg with
      | .ok v => pure v
      | .error e => throw (fail e)
    -- Equiv.resolveSimd_map splits this match by arm position: reorder both together.
    let res ← match p with
      | .simdSum t => do pure (Val.flt t (← M.simdSum t0.loc t vals))
      | .simdBroadcast t =>
        let ks := waiting.map fun t => match ths[t]!.status with
          | .coll _ _ [_, .int 16 k] => some k
          | _ => none
        match ks.head? with
        | some (some k) =>
          if ks.any (· != some k) then throw (fail "broadcast lane is not uniform")
          else if (vals[k]?.join).isNone then throw (fail "broadcast from an inactive lane")
          else do pure (Val.flt t (← M.simdBroadcast t0.loc t vals k))
        | _ => throw (fail "broadcast lane is not an i16 value")
      | _ => throw (fail "unknown collective")
    for t in waiting do
      match out[t]!.status with
      | .coll d _ _ => out := out.set! t { out[t]!.set d res with status := .run, pc := out[t]!.pc + 1 }
      | _ => pure ()
    progressed := true
  pure (if progressed then some out else none)

/-- Releases a barrier that every thread reached at the same point; ends the memory phase. -/
def resolveBarrier (mem : Mem F) (ths : Array (Thread F)) : ExceptT Err m (Mem F × Array (Thread F)) := do
  let some t0 := ths[0]? | throw { msg := "empty threadgroup" }
  let .bar flags := t0.status | throw { msg := "deadlock: threads wait at different points", tid := some t0.tid, loc := some t0.loc }
  for th in ths do
    match th.status with
    | .bar f => if f != flags || th.loc != t0.loc then throw { msg := "threads wait at different barriers", tid := some th.tid, loc := some th.loc }
    | _ => throw { msg := "barrier not reached by every thread", tid := some th.tid, loc := some t0.loc }
  let clear (r : Region F) : Region F :=
    if (r.space == 3 && flags &&& 2 != 0) || (r.space == 1 && flags &&& 1 != 0) then
      { r with writer := Array.replicate r.cells.size none, readers := Array.replicate r.cells.size [] }
    else r
  pure (mem.map clear, ths.map fun th => { th with status := .run, pc := th.pc + 1 })

def runGroup (c : Ctx) (fuel : Nat) : Nat → Mem F → Array (Thread F) → ExceptT Err m (Mem F)
  | 0, _, _ => throw { msg := "threadgroup ran out of fuel" }
  | rounds + 1, mem, ths => do
    let mut mem := mem
    let mut out : Array (Thread F) := #[]
    for th in ths do
      let (m', t) ← runThread M c fuel mem th
      mem := m'
      out := out.push t
    if out.all (·.status.isDone) then return mem
    match ← resolveSimd M out with
    | some ths' => runGroup c fuel rounds mem ths'
    | none =>
      let (mem', ths') ← resolveBarrier mem out
      runGroup c fuel rounds mem' ths'

end

structure Launch (F : Type) where
  lsize : Nat
  tgid : Nat
  /-- The buffer bound at each `[[buffer(slot)]]`, indexed by slot. -/
  regions : Array (Region F)

/-- Runs one threadgroup and returns the final memory: launch regions first, then globals.
    Parameters are bound from `f.binds` (the `!air.kernel` metadata). -/
def run {m : Type → Type} [Monad m] {F : Type} (M : FloatModel m F) (f : Func) (l : Launch F)
    (fuel : Nat := 1000000) (rounds : Nat := 1000) : ExceptT Err m (Mem F) := do
  let bad (msg : String) : Err := { msg }
  if f.params.size != f.binds.size then throw (bad "parameter count does not match the kernel metadata")
  let mut regions := l.regions
  let mut used : List Nat := []
  for (p, b) in f.params.toList.zip f.binds.toList do
    match b, p.ty with
    | .buffer slot space access, .ptr s =>
      let some reg := regions[slot]? | throw (bad s!"no buffer bound at slot {slot}")
      if used.contains slot then throw (bad s!"two parameters bound to slot {slot}")
      used := slot :: used
      if space != s || reg.space != s then throw (bad s!"buffer at slot {slot} is not in address space {s}")
      if access == .write then throw (bad s!"write-only buffer at slot {slot} is not modelled")
      if let some al := p.align then if reg.base % al != 0 then throw (bad s!"buffer at slot {slot} breaks the align attribute")
      if let some n := p.deref then if reg.cells.size < n then throw (bad s!"buffer at slot {slot} breaks the dereferenceable attribute")
      regions := regions.set! slot { reg with
        readonly := reg.readonly || p.readonly || s == 2 || access == .read,
        writeonly := reg.writeonly || p.writeonly,
        noAddr := reg.noAddr || p.nocapture }
    | .buffer .., _ => throw (bad "buffer bound to a non-pointer parameter")
    | _, .int 32 => pure ()
    | _, _ => throw (bad "builtin bound to a non-i32 parameter")
  let globBase := regions.size
  for g in f.globals do
    if g.space != 3 then throw (bad "global outside threadgroup memory")
    let some size := f.layout.allocSize g.ty | throw (bad "global of a type the data layout does not size")
    regions := regions.push { Region.new 3 0 (Array.replicate size .empty) with noAddr := true }
  let c : Ctx := { f, globBase }
  let argVal (tid : Nat) : Bind → Val F
    | .buffer slot _ _ => .ptr slot 0
    | .tgid => .int 32 l.tgid
    | .tid => .int 32 tid
    | .lsize => .int 32 l.lsize
    | .lane => .int 32 (tid % 32)
    | .sgi => .int 32 (tid / 32)
  let nregs := f.regNames.size
  let ths := (Array.range l.lsize).map fun tid =>
    let regs : Array (Option (Val F)) := (Array.range nregs).map fun i => (f.binds[i]?).map (argVal tid)
    { tid, blk := 0, pc := 0, regs, status := .run : Thread F }
  runGroup M c fuel rounds regions ths

/-- `run` under the free model: output values are terms. -/
def runFree (f : Func) (l : Launch FT) : Except Err (Mem FT) := (run Free f l).run

/-- Final contents of every writable buffer of a launch: the device buffers, in launch order.
    Constant buffers are read-only. Comparing these (not only `out`) shows a write to an input. -/
def writableBuffers {F : Type} (mem : Mem F) (l : Launch F) : List (List (Cell F)) :=
  ((mem.toList.take l.regions.size).filter (·.space == 1)).map (·.cells.toList)

/-- Both runs succeed and leave every writable buffer with equal contents. -/
def sameBuffers {F : Type} [BEq F] (a b : Except Err (List (List (Cell F)))) : Bool :=
  match a, b with
  | .ok x, .ok y => x == y
  | _, _ => false

/-- Region of `n` float elements of format `t`; element `i` holds `x i`. -/
def floatRegion {F : Type} (space base n : Nat) (t : FTy) (x : Nat → F) : Region F :=
  let s := (t.ty.size).getD 1
  let cells := (Array.range (n * s)).map fun b =>
    if b % s == 0 then Cell.val t.ty (.flt t (x (b / s))) else Cell.cont
  Region.new space base cells

/-- Region holding the given scalar values at the given byte offsets. -/
def scalarRegion {F : Type} (space base size : Nat) (vals : List (Nat × Ty × Val F)) : Region F :=
  let cells := vals.foldl (fun cs (o, t, v) =>
    let s := (t.size).getD 1
    let cs := cs.set! o (.val t v)
    (List.range (s - 1)).foldl (fun cs k => cs.set! (o + k + 1) .cont) cs) (Array.replicate size Cell.empty)
  Region.new space base cells

/-- The float values in region `r`, one per element; `none` where a cell holds no float. -/
def readFloats {F : Type} (mem : Mem F) (r : Nat) (t : FTy) : List (Option F) :=
  match mem[r]? with
  | none => []
  | some reg =>
    let s := (t.ty.size).getD 1
    (List.range (reg.cells.size / s)).map fun i => match reg.cells[i * s]? with
      | some (.val _ (.flt t' x)) => if t' == t then some x else none
      | _ => none

/-- Index and values of the first position where two lists differ. -/
def firstDiff {α} [BEq α] : List α → List α → Option (Nat × Option α × Option α)
  | [], [] => none
  | x :: xs, y :: ys => if x == y then (firstDiff xs ys).map fun (i, a, b) => (i + 1, a, b) else some (0, some x, some y)
  | x :: _, [] => some (0, some x, none)
  | [], y :: _ => some (0, none, some y)

end Llvmlean
