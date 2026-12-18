/-
  The typed inputs of the claim generator. Producers write Lean source that builds these values
  (Quicksilver's `homology/generate.py` writes a binding export, `quickdevice probe --lean` a
  device profile); the Lean compiler is the only reader. A missing, duplicate or unknown field
  and an unknown constructor are compile errors. Names are string literals inside the values,
  floats are exact bit patterns (so `-0.0` keeps its sign), and naturals are Nat literals.

  Each kind of input states its schema (`exportSchema`, `deviceSchema`); the module that
  imports the vendored inputs checks both at compile time (`Vendored`).
-/
import Llvmlean.Expr

namespace Llvmlean.Binding

open Llvmlean.Expr (Ex)

/-- The schema of a binding export module. -/
def exportSchema : String := "quicksilver/homology-binding-lean/v1"

/-- The schema of a device profile module. -/
def deviceSchema : String := "quickdevice/probe-lean/v1"

/-- A float literal as its exact bit pattern in its format. -/
inductive FloatBits where
  | bf16 (bits : UInt16)
  | f32 (bits : UInt32)
  deriving DecidableEq, Repr, Inhabited

/-- One builtin row of an entry: the role, and the QS and MLX argument that have it (`none`:
    the kernel has no argument with that role). -/
structure BuiltinRow where
  role : String
  qsParam : Option String
  mlxParam : Option String
  deriving Repr, BEq, Inhabited

/-- How an MLX buffer argument is bound. -/
inductive BufferBinding where
  /-- The QS buffer `qsParam`, sliced per row by `rowSlice` (if any). -/
  | qs (qsParam : String) (rowSlice : Option Ex)
  /-- A constant buffer of `len` elements holding `value`; the QS argument `qsUnusedParam`
      (if any) is bound to it and unused by the variant. -/
  | const (value : FloatBits) (len : Nat) (qsUnusedParam : Option String)
  deriving Repr, BEq, Inhabited

/-- One variant of an entry: MLX buffer and scalar arguments by name, and preconditions. -/
structure VariantSpec where
  buffers : List (String × BufferBinding)
  scalars : List (String × Ex)
  preconditions : List Ex
  deriving Repr, BEq, Inhabited

structure LaunchGrid where
  threadgroupDims : String
  lsizeExpr : Ex
  tgidBound : Ex
  deriving Repr, BEq, Inhabited

/-- One binding entry: a QS kernel, the MLX kernel it is paired with, the domain, the launch
    grid, the builtin rows and the variants by name. -/
structure Entry where
  qsKernel : String
  mlxKernel : String
  mlxHostName : String
  domain : Ex
  launchGrid : LaunchGrid
  builtins : List BuiltinRow
  variants : List (String × VariantSpec)
  deriving Repr, BEq, Inhabited

/-- One binding export: the binding file it was made from (`targets/bindings/<family>.json`) and
    that file's sha256, the homology family, and the entries by key. -/
structure Export where
  schema : String
  source : String
  sourceSha256 : String
  family : String
  entries : List (String × Entry)
  deriving Repr, BEq, Inhabited

/-- Where a device fact comes from (quickdevice's provenance). -/
inductive Origin where
  | missing
  | host
  | metal
  | catalog
  | derived
  | declared
  | user
  | project
  | environment
  | explicit
  deriving DecidableEq, Repr, Inhabited

/-- A device profile: the device identity and its maximum threads per threadgroup, with where
    that number comes from. -/
structure Device where
  schema : String
  deviceId : String
  chip : String
  gpuFamily : String
  driverVersion : String
  maxThreadsPerGroup : Nat
  maxThreadsPerGroupOrigin : Origin
  deriving Repr, BEq, Inhabited

end Llvmlean.Binding
