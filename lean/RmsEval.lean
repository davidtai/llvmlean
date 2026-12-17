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

open Llvmlean

namespace RmsEval

def H := 256
def lsize := 64

def xRegion (base : Nat) := floatRegion 1 base 0 H .bf16
def wRegion (base : Nat) := floatRegion 1 base 1 H .bf16
def outRegion (base : Nat) := floatRegion 1 base 2 H .bf16
def eps : Val := .flt .f32 (.input 3 0)

/-- QS `qs_rms_norm_mlx_bf16(x, w, out, params, tgid, tid, lsize, lane, sgi)`.
    `QsRmsNormParams` is `{ M, H, eps, has_weight }`. `xBase` picks the single-pass or looped path. -/
def qsLaunch (xBase : Nat) : Launch where
  lsize := lsize
  tgid := 0
  regions := #[xRegion xBase, wRegion 0x2000, outRegion 0x3000,
    scalarRegion 2 0x4000 16 [(0, .int 32, .int 32 1), (4, .int 32, .int 32 H), (8, .f32, eps), (12, .int 32, .int 32 1)]]
  args := #[.buf 0, .buf 1, .buf 2, .buf 3, .tgid, .tid, .lsize, .lane, .sgi]

/-- MLX `rms_single_row(x, w, out, eps, axis_size, w_stride, gid, lid, simd_lane_id, simd_group_id)`. -/
def mlxSingleLaunch : Launch where
  lsize := lsize
  tgid := 0
  regions := #[xRegion 0x1000, wRegion 0x2000, outRegion 0x3000,
    scalarRegion 2 0x4000 4 [(0, .f32, eps)],
    scalarRegion 2 0x5000 4 [(0, .int 32, .int 32 H)],
    scalarRegion 2 0x6000 4 [(0, .int 32, .int 32 1)]]
  args := #[.buf 0, .buf 1, .buf 2, .buf 3, .buf 4, .buf 5, .tgid, .tid, .lane, .sgi]

/-- MLX `rms_looped(..., gid, lid, lsize, simd_lane_id, simd_group_id)`. -/
def mlxLoopedLaunch : Launch :=
  { mlxSingleLaunch with args := #[.buf 0, .buf 1, .buf 2, .buf 3, .buf 4, .buf 5, .tgid, .tid, .lsize, .lane, .sgi] }

def output (f : Func) (l : Launch) : Except String (List (Option FT)) :=
  (run f l).map fun mem => readFloats mem 2 .bf16

/-- Every output element was written (no element is still its initial input term). -/
def allWritten (out : List (Option FT)) : Bool :=
  out.length == H && out.all fun
    | some (.input 2 _) => false
    | some _ => true
    | none => false

def report (a b : Except String (List (Option FT))) : String :=
  match a, b with
  | .error e, _ => s!"first kernel failed: {e}"
  | _, .error e => s!"second kernel failed: {e}"
  | .ok x, .ok y =>
    match firstDiff x y with
    | none => "equal terms at every output index"
    | some (i, l, r) =>
      s!"first difference at out[{i}]:\n  {(toString (repr l)).take 400}\n  {(toString (repr r)).take 400}"

def written (r : Except String (List (Option FT))) : Bool :=
  match r with
  | .ok out => allWritten out
  | .error _ => false

-- QS takes the single-pass path when x, out and w are 8-byte aligned, the looped path otherwise.
#guard written (output qsRmsNormBf16 (qsLaunch 0x1000))
#guard written (output qsRmsNormBf16 (qsLaunch 0x1002))
#guard written (output mlxRmsSingleRowBf16 mlxSingleLaunch)
#guard written (output mlxRmsLoopedBf16 mlxLoopedLaunch)

#eval report (output qsRmsNormBf16 (qsLaunch 0x1000)) (output mlxRmsSingleRowBf16 mlxSingleLaunch)
#eval report (output qsRmsNormBf16 (qsLaunch 0x1002)) (output mlxRmsLoopedBf16 mlxLoopedLaunch)
#eval report (output qsRmsNormBf16 (qsLaunch 0x1000)) (output qsRmsNormBf16 (qsLaunch 0x1002))

-- A read of x outside its region fails rather than reading a default value.
#guard !written (output qsRmsNormBf16 { qsLaunch 0x1000 with regions := (qsLaunch 0x1000).regions.set! 0 (floatRegion 1 0x1000 0 (H - 4) .bf16) })

end RmsEval
