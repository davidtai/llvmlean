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
  deriving DecidableEq, Repr, Inhabited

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
  deriving DecidableEq, Repr

/-- Poison-generating flags of integer instructions. -/
structure IntFlags where
  nuw : Bool := false
  nsw : Bool := false
  exact : Bool := false
  disjoint : Bool := false
  nneg : Bool := false
  samesign : Bool := false
  deriving DecidableEq, Repr

/-- Called primitives: Apple GPU primitives and `llvm.fmuladd`. Float models treat them as opaque. -/
inductive Prim where
  | simdSum (t : FTy)
  | simdBroadcast (t : FTy)
  | rsqrt (t : FTy)
  /-- `llvm.fmuladd`: the compiler may fuse it or not, so it is its own operation. -/
  | fmuladd (t : FTy)
  | wgBarrier
  deriving DecidableEq, Repr

inductive Inst where
  | ibin (op : IBin) (fl : IntFlags) (w : Nat) (a b : Opnd)
  | icmp (p : IPred) (fl : IntFlags) (t : Ty) (a b : Opnd)
  | fbin (op : FBin) (t : FTy) (a b : Opnd)
  | fneg (t : FTy) (a : Opnd)
  | cast (op : CastOp) (fl : IntFlags) (src dst : Ty) (a : Opnd)
  | select (t : Ty) (c a b : Opnd)
  /-- Incoming values with their predecessor block indices. -/
  | phi (t : Ty) (inc : List (Opnd × Nat))
  | load (t : Ty) (p : Opnd) (align : Nat)
  | store (t : Ty) (v p : Opnd) (align : Nat)
  | gep (inbounds nuw : Bool) (src : Ty) (base : Opnd) (idx : List (Ty × Opnd))
  | extract (vt : Ty) (v i : Opnd)
  | insert (vt : Ty) (v x i : Opnd)
  | call (p : Prim) (args : List Opnd)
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

structure Func where
  name : String
  params : Array Param
  /-- One per parameter, read from `!air.kernel`. -/
  binds : Array Bind
  globals : Array Global
  /-- Source names of the registers, for reports. -/
  regNames : Array String
  blocks : Array Block
  deriving Repr

end Llvmlean
