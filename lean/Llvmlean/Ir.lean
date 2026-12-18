/-
  Syntax of the accepted LLVM IR subset. `translate.zig` prints one LLVM function as one `Func`;
  each constructor stands for exactly one LLVM construct with the same operands, types and flags.
  There is no constructor for fast-math flags, unknown instructions or unknown callees.
-/
namespace Llvmlean

/-- Floating-point formats. -/
inductive FTy where
  | bf16
  | f32
  deriving DecidableEq, Repr, Inhabited

inductive Ty where
  | int (w : Nat)
  | bf16
  | f32
  /-- Address space: 0 private, 1 device, 2 constant, 3 threadgroup. -/
  | ptr (space : Nat)
  | vec (n : Nat) (elem : Ty)
  | arr (n : Nat) (elem : Ty)
  /-- A non-packed struct (a named `%struct.X = type { ... }`, printed inline). -/
  | struct (fields : List Ty)
  deriving Repr, Inhabited

mutual
def Ty.decEq : (a b : Ty) → Decidable (a = b)
  | .int a, .int b => if h : a = b then isTrue (h ▸ rfl) else isFalse (fun e => by injection e; contradiction)
  | .bf16, .bf16 => isTrue rfl
  | .f32, .f32 => isTrue rfl
  | .ptr a, .ptr b => if h : a = b then isTrue (h ▸ rfl) else isFalse (fun e => by injection e; contradiction)
  | .vec n a, .vec m b =>
    if h : n = m then match Ty.decEq a b with
      | isTrue h' => isTrue (by subst h; subst h'; rfl)
      | isFalse h' => isFalse (fun e => by injection e; contradiction)
    else isFalse (fun e => by injection e; contradiction)
  | .arr n a, .arr m b =>
    if h : n = m then match Ty.decEq a b with
      | isTrue h' => isTrue (by subst h; subst h'; rfl)
      | isFalse h' => isFalse (fun e => by injection e; contradiction)
    else isFalse (fun e => by injection e; contradiction)
  | .struct as, .struct bs => match Ty.decEqList as bs with
    | isTrue h => isTrue (h ▸ rfl)
    | isFalse h => isFalse (fun e => by injection e; contradiction)
  | .int _, .bf16 | .int _, .f32 | .int _, .ptr _ | .int _, .vec .. | .int _, .arr .. | .int _, .struct _
  | .bf16, .int _ | .bf16, .f32 | .bf16, .ptr _ | .bf16, .vec .. | .bf16, .arr .. | .bf16, .struct _
  | .f32, .int _ | .f32, .bf16 | .f32, .ptr _ | .f32, .vec .. | .f32, .arr .. | .f32, .struct _
  | .ptr _, .int _ | .ptr _, .bf16 | .ptr _, .f32 | .ptr _, .vec .. | .ptr _, .arr .. | .ptr _, .struct _
  | .vec .., .int _ | .vec .., .bf16 | .vec .., .f32 | .vec .., .ptr _ | .vec .., .arr .. | .vec .., .struct _
  | .arr .., .int _ | .arr .., .bf16 | .arr .., .f32 | .arr .., .ptr _ | .arr .., .vec .. | .arr .., .struct _
  | .struct _, .int _ | .struct _, .bf16 | .struct _, .f32 | .struct _, .ptr _ | .struct _, .vec ..
  | .struct _, .arr .. => isFalse (fun e => by cases e)

def Ty.decEqList : (as bs : List Ty) → Decidable (as = bs)
  | [], [] => isTrue rfl
  | [], _ :: _ => isFalse (by intro e; cases e)
  | _ :: _, [] => isFalse (by intro e; cases e)
  | a :: as, b :: bs =>
    match Ty.decEq a b, Ty.decEqList as bs with
    | isTrue h1, isTrue h2 => isTrue (by subst h1; subst h2; rfl)
    | isFalse h1, _ => isFalse (by intro e; injection e with e1; exact h1 e1)
    | _, isFalse h2 => isFalse (by intro e; injection e with _ e2; exact h2 e2)
end

instance : DecidableEq Ty := Ty.decEq

inductive Opnd where
  /-- A parameter or an instruction result, numbered densely in definition order. -/
  | reg (i : Nat)
  /-- A threadgroup global, by its index in `Func.globals`. -/
  | glob (i : Nat)
  /-- An integer constant of width `w`, as an unsigned value below `2 ^ w`. -/
  | int (w v : Nat)
  /-- A floating-point constant, as its bit pattern. -/
  | flt (t : FTy) (bits : Nat)
  | zero (t : Ty)
  | poison (t : Ty)
  /-- `undef`. The interpreter refines it to poison, which fails wherever it is observed. -/
  | undef (t : Ty)
  deriving DecidableEq, Repr, Inhabited

inductive IBin where
  | add | sub | mul | shl | lshr | ashr | and | or | xor | udiv | urem | sdiv | srem
  deriving DecidableEq, Repr

inductive IPred where
  | eq | ne | ugt | uge | ult | ule | sgt | sge | slt | sle
  deriving DecidableEq, Repr

inductive FBin where
  | fadd | fsub | fmul | fdiv
  deriving DecidableEq, Repr

inductive CastOp where
  | zext | sext | trunc | fpext | fptrunc | uitofp | sitofp | ptrtoint
  /-- Pointer to pointer in one address space only (typed-pointer IR). -/
  | bitcast
  deriving DecidableEq, Repr

/-- Poison-generating flags of integer instructions. -/
structure IntFlags where
  nuw : Bool := false
  nsw : Bool := false
  exact : Bool := false
  deriving DecidableEq, Repr

/-- Called primitives: Apple GPU primitives and `llvm.fmuladd`. Float models treat them as opaque. -/
inductive Prim where
  | simdSum (t : FTy)
  | simdBroadcast (t : FTy)
  | rsqrt (t : FTy)
  /-- `llvm.fmuladd`: the compiler may fuse it or not, so it is its own operation. -/
  | fmuladd (t : FTy)
  /-- `air.wg.barrier(flags, scope, ...)`; the interpreter accepts only the observed `(2, 5, 1)`. -/
  | wgBarrier
  /-- `air.convert.f.f32.u.i32`: `float(uint)`, the same value as `uitofp i32 to float`. -/
  | convertF32U32
  /-- `llvm.lifetime.start/end` on a private (`alloca`) object. -/
  | lifetimeStart
  | lifetimeEnd
  deriving DecidableEq, Repr

inductive Inst where
  | ibin (op : IBin) (fl : IntFlags) (w : Nat) (a b : Opnd)
  | icmp (p : IPred) (t : Ty) (a b : Opnd)
  | fbin (op : FBin) (t : FTy) (a b : Opnd)
  | fneg (t : FTy) (a : Opnd)
  | cast (op : CastOp) (src dst : Ty) (a : Opnd)
  | select (t : Ty) (c a b : Opnd)
  /-- Incoming values with their predecessor block indices. -/
  | phi (t : Ty) (inc : List (Opnd × Nat))
  | load (t : Ty) (p : Opnd) (align : Nat)
  | store (t : Ty) (v p : Opnd) (align : Nat)
  | gep (inbounds : Bool) (src : Ty) (base : Opnd) (idx : List (Ty × Opnd))
  | extract (vt : Ty) (v i : Opnd)
  | insert (vt : Ty) (v x i : Opnd)
  | call (p : Prim) (args : List Opnd)
  /-- `freeze`: the interpreter fails on a poison operand. -/
  | freeze (t : Ty) (a : Opnd)
  /-- A private object of type `t`, one per thread and per execution. -/
  | alloca (t : Ty) (align : Nat)
  deriving DecidableEq, Repr

inductive Term where
  | br (b : Nat)
  | condbr (c : Opnd) (t f : Nat)
  | retVoid
  | unreachable
  deriving DecidableEq, Repr

structure Block where
  label : String
  /-- Each instruction with the register it defines, if any. -/
  insts : Array (Option Nat × Inst)
  term : Term
  deriving Repr

structure Param where
  ty : Ty
  align : Option Nat := none
  deref : Option Nat := none
  readonly : Bool := false
  writeonly : Bool := false
  nocapture : Bool := false
  deriving Repr

inductive Access where
  | read
  | write
  | readWrite
  deriving DecidableEq, Repr

/-- What a kernel parameter is bound to, from the function's `!air.kernel` metadata. Builtins are
    the scalar `uint` forms; the threadgroup is one-dimensional. -/
inductive Bind where
  /-- `[[buffer(slot)]]` in address space `space`. -/
  | buffer (slot space : Nat) (access : Access)
  /-- `threadgroup_position_in_grid` -/
  | tgid
  /-- `thread_index_in_threadgroup` or `thread_position_in_threadgroup` -/
  | tid
  /-- `threads_per_threadgroup` -/
  | lsize
  /-- `thread_index_in_simdgroup` -/
  | lane
  /-- `simdgroup_index_in_threadgroup` -/
  | sgi
  deriving DecidableEq, Repr

structure Global where
  name : String
  ty : Ty
  space : Nat
  align : Nat
  deriving Repr

/-- The module's `target datalayout`, as tables of ABI alignments (bytes) by bit width, and
    pointer sizes and alignments (bytes) by address space. -/
structure Layout where
  ints : List (Nat × Nat)
  floats : List (Nat × Nat)
  vecs : List (Nat × Nat)
  /-- (address space, size, ABI alignment) -/
  ptrs : List (Nat × Nat × Nat)
  deriving Repr, Inhabited

/-- A member of a struct argument, from `air.struct_type_info`: byte offset, size in bytes,
    element count (0 for a scalar member, else an array of `count` elements of `size` bytes),
    type name and member name. -/
structure Field where
  offset : Nat
  size : Nat
  count : Nat
  ty : String
  name : String
  deriving DecidableEq, Repr

structure Func where
  name : String
  layout : Layout
  params : Array Param
  /-- One per parameter, read from `!air.kernel`. -/
  binds : Array Bind
  /-- One per parameter, from `!air.kernel`: `air.arg_name`. -/
  argNames : Array String := #[]
  /-- One per parameter: `air.arg_type_name` (the pointee's name for a buffer). -/
  argTypes : Array String := #[]
  /-- One per parameter: the `air.struct_type_info` members, `[]` for a non-struct argument. -/
  argFields : Array (List Field) := #[]
  /-- The kernel's declared maximum threads per threadgroup (`air.max_work_group_size`), if
      its `!air.kernel` entry declares one. -/
  maxThreads : Option Nat := none
  globals : Array Global
  /-- Source names of the registers, for reports. -/
  regNames : Array String
  blocks : Array Block
  deriving Repr

end Llvmlean
