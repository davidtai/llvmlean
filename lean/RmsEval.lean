/-
  Evaluates the translated RMSNorm kernels (laptop IR, see `testdata/rms`) on one small shape:
  H = 256, lsize = 64, one row. The launch bindings below follow the kernel signatures; the same
  input ids are used for both kernels so that their output terms can be compared.
  Inputs: 0 = x, 1 = w, 2 = out (initial contents), 3 = eps.
-/
import Llvmlean
import Gen.QsRms
import Gen.MlxRmsSingleRow
import Gen.MlxRmsLooped
import Gen.QsRmsOn
import Gen.MlxRmsSingleRowOn
import Gen.MlxRmsLoopedOn

open Llvmlean

namespace RmsEval

def H := 256
def lsize := 64

def buffer (buf base : Nat) : Region FT := floatRegion 1 base H .bf16 (FT.input buf)
def eps : Val FT := .flt .f32 (FT.input 3 0)

/-- QS `qs_rms_norm_mlx_bf16(x, w, out, params, tgid, tid, lsize, lane, sgi)`.
    `QsRmsNormParams` is `{ M, H, eps, has_weight }`. `xBase` picks the single-pass or looped path. -/
def qsLaunch (xBase : Nat) : Launch FT where
  lsize := lsize
  tgid := 0
  regions := #[buffer 0 xBase, buffer 1 0x2000, buffer 2 0x3000,
    scalarRegion 2 0x4000 16 [(0, .int 32, .int 32 1), (4, .int 32, .int 32 H), (8, .f32, eps), (12, .int 32, .int 32 1)]]
  args := #[.buf 0, .buf 1, .buf 2, .buf 3, .tgid, .tid, .lsize, .lane, .sgi]

/-- MLX `rms_single_row(x, w, out, eps, axis_size, w_stride, gid, lid, simd_lane_id, simd_group_id)`. -/
def mlxSingleLaunch : Launch FT where
  lsize := lsize
  tgid := 0
  regions := #[buffer 0 0x1000, buffer 1 0x2000, buffer 2 0x3000,
    scalarRegion 2 0x4000 4 [(0, .f32, eps)],
    scalarRegion 2 0x5000 4 [(0, .int 32, .int 32 H)],
    scalarRegion 2 0x6000 4 [(0, .int 32, .int 32 1)]]
  args := #[.buf 0, .buf 1, .buf 2, .buf 3, .buf 4, .buf 5, .tgid, .tid, .lane, .sgi]

/-- MLX `rms_looped(..., gid, lid, lsize, simd_lane_id, simd_group_id)`. -/
def mlxLoopedLaunch : Launch FT :=
  { mlxSingleLaunch with args := #[.buf 0, .buf 1, .buf 2, .buf 3, .buf 4, .buf 5, .tgid, .tid, .lsize, .lane, .sgi] }

def output (f : Func) (l : Launch FT) : Except Err (List (Option FT)) :=
  (runFree f l).map fun mem => readFloats mem 2 .bf16

/-- Every output element was written (no element is still its initial input term). -/
def allWritten (out : List (Option FT)) : Bool :=
  out.length == H && out.all fun
    | some (.node (.input 2 _) _) => false
    | some _ => true
    | none => false

def written (r : Except Err (List (Option FT))) : Bool :=
  match r with
  | .ok out => allWritten out
  | .error _ => false

/-- Path (argument indices from the root) to the first pair of differing heads, and the heads. -/
partial def termDiff : FT → FT → Option (List Nat × Head × Head)
  | .node h xs, .node h' ys =>
    if h != h' || xs.length != ys.length then some ([], h, h')
    else
      let rec go (i : Nat) : List FT → List FT → Option (List Nat × Head × Head)
        | x :: xs, y :: ys => match termDiff x y with
          | some (p, a, b) => some (i :: p, a, b)
          | none => go (i + 1) xs ys
        | _, _ => none
      go 0 xs ys

/-- Index of the first differing output element. -/
def diffIndex (a b : Except Err (List (Option FT))) : Option Nat :=
  match a, b with
  | .ok x, .ok y => (firstDiff x y).map (·.1)
  | _, _ => none

def report (a b : Except Err (List (Option FT))) : String :=
  match a, b with
  | .error e, _ => s!"first kernel failed: {repr e}"
  | _, .error e => s!"second kernel failed: {repr e}"
  | .ok x, .ok y =>
    match firstDiff x y with
    | none => "equal terms at every output index"
    | some (i, some (some l), some (some r)) =>
      match termDiff l r with
      | some (path, hl, hr) => s!"first difference at out[{i}], argument path {path}: {repr hl} vs {repr hr}"
      | none => s!"first difference at out[{i}]"
    | some (i, _, _) => s!"first difference at out[{i}]: an element is missing"

def buffers (f : Func) (l : Launch FT) : Except Err (List (List (Cell FT))) :=
  (runFree f l).map (writableBuffers · l)

def same (a b : Except Err (List (Option FT))) : Bool :=
  match a, b with
  | .ok x, .ok y => x == y
  | _, _ => false

/-- The first difference is at `out[i]`, under argument path `path`. -/
def firstDiffAt (a b : Except Err (List (Option FT))) (i : Nat) (path : List Nat) : Bool :=
  match a, b with
  | .ok x, .ok y =>
    match firstDiff x y with
    | some (j, some (some l), some (some r)) => j == i && ((termDiff l r).map (·.1)) == some path
    | _ => false
  | _, _ => false

-- QS takes the single-pass path when x, out and w are 8-byte aligned, the looped path otherwise.
#guard written (output qsRmsNormBf16 (qsLaunch 0x1000))
#guard written (output qsRmsNormBf16 (qsLaunch 0x1002))
#guard written (output mlxRmsSingleRowBf16 mlxSingleLaunch)
#guard written (output mlxRmsLoopedBf16 mlxLoopedLaunch)

-- Contraction off: the QS looped path and MLX rms_looped give equal terms; the single-pass path
-- and rms_single_row differ (fmul operand order).
-- The first difference of the single-pass pair is at out[0], path [1, 0, 0]: in
-- `w * trunc(a * b)`, the first factor is `rsqrt(...)` for QS and `ext(x)` for MLX.
#guard sameBuffers (buffers qsRmsNormBf16 (qsLaunch 0x1002)) (buffers mlxRmsLoopedBf16 mlxLoopedLaunch)
#guard firstDiffAt (output qsRmsNormBf16 (qsLaunch 0x1000)) (output mlxRmsSingleRowBf16 mlxSingleLaunch) 0 [1, 0, 0]
#eval report (output qsRmsNormBf16 (qsLaunch 0x1000)) (output mlxRmsSingleRowBf16 mlxSingleLaunch)

-- Contraction on: llvm.fmuladd is an opaque operation, so on and off differ for each kernel.
#guard written (output qsRmsNormBf16On (qsLaunch 0x1002))
#guard written (output mlxRmsLoopedBf16On mlxLoopedLaunch)
#guard diffIndex (output qsRmsNormBf16On (qsLaunch 0x1002)) (output qsRmsNormBf16 (qsLaunch 0x1002)) == some 0
#guard same (output qsRmsNormBf16On (qsLaunch 0x1002)) (output mlxRmsLoopedBf16On mlxLoopedLaunch)
#guard firstDiffAt (output qsRmsNormBf16On (qsLaunch 0x1000)) (output mlxRmsSingleRowBf16On mlxSingleLaunch) 0 [1, 0, 0]

-- A read of x outside its region fails rather than reading a default value.
#guard !written (output qsRmsNormBf16 { qsLaunch 0x1000 with
  regions := (qsLaunch 0x1000).regions.set! 0 (floatRegion 1 0x1000 (H - 4) .bf16 (FT.input 0)) })

end RmsEval
