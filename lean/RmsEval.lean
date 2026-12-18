/-
  Evaluates the RMSNorm kernels compiled to AIR (`testdata/air`, Apple metal 32023.921) on fixed
  shapes, one row. Parameters are bound by each kernel's `!air.kernel` metadata; a launch gives
  the buffer at each `[[buffer(slot)]]`. The same input ids are used for both kernels so that
  their output terms can be compared. Inputs: 0 = x, 1 = w, 2 = out (initial contents), 3 = eps.
  `lsize` follows the host binding: min(max(32 * ceil(H / 128), 32), 1024).
-/
import Llvmlean
import Gen.QsRms
import Gen.MlxRmsSingleRow
import Gen.MlxRmsLooped
import Gen.QsRmsQ
import Gen.MlxRmsSingleRowQ
import Gen.MlxRmsLoopedQ

open Llvmlean

namespace RmsEval

def lsizeFor (H : Nat) : Nat := min (max (32 * ((H + 127) / 128)) 32) 1024

def buffer (H buf base : Nat) : Region FT := floatRegion 1 base H .bf16 (FT.input buf)
def eps : Val FT := .flt .f32 (FT.input 3 0)

/-- QS `qs_rms_norm_mlx_bf16`: buffers x, w, out, params (`{ M, H, eps, has_weight }`).
    `xBase` 8-byte aligned (with H ≤ 4 * lsize, H % 4 = 0) takes the single-pass path. -/
def qsLaunch (H xBase : Nat) : Launch FT where
  lsize := lsizeFor H
  tgid := 0
  regions := #[buffer H 0 xBase, buffer H 1 0x20000, buffer H 2 0x40000,
    scalarRegion 2 0x60000 16 [(0, .int 32, .int 32 1), (4, .int 32, .int 32 H), (8, .f32, eps), (12, .int 32, .int 32 1)]]

/-- MLX `rms_single_row` and `rms_looped`: buffers x, w, out, eps, axis_size, w_stride. -/
def mlxLaunch (H : Nat) : Launch FT where
  lsize := lsizeFor H
  tgid := 0
  regions := #[buffer H 0 0x1000, buffer H 1 0x20000, buffer H 2 0x40000,
    scalarRegion 2 0x60000 4 [(0, .f32, eps)],
    scalarRegion 2 0x61000 4 [(0, .int 32, .int 32 H)],
    scalarRegion 2 0x62000 4 [(0, .int 32, .int 32 1)]]

def output (f : Func) (l : Launch FT) : Except Err (List (Option FT)) :=
  (runFree f l).map fun mem => readFloats mem 2 .bf16

/-- Every output element was written (no element is still its initial input term). -/
def allWritten (H : Nat) (out : List (Option FT)) : Bool :=
  out.length == H && out.all fun
    | some (.node (.input 2 _) _) => false
    | some _ => true
    | none => false

def written (H : Nat) (r : Except Err (List (Option FT))) : Bool :=
  match r with
  | .ok out => allWritten H out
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

def differs (a b : Except Err (List (Option FT))) : Bool :=
  match a, b with
  | .ok x, .ok y => x != y
  | _, _ => false

-- Every equality claim compares all writable buffers (`sameBuffers`), so a write to an input
-- shows up as well as a difference in `out`.

-- H = 256, lsize = 64. The single-pass path (aligned) matches rms_single_row; the looped path
-- (x not 8-byte aligned) matches rms_looped.
#guard written 256 (output qsRmsNormBf16 (qsLaunch 256 0x1000))
#guard written 256 (output qsRmsNormBf16 (qsLaunch 256 0x1002))
#guard written 256 (output mlxRmsSingleRowBf16 (mlxLaunch 256))
#guard written 256 (output mlxRmsLoopedBf16 (mlxLaunch 256))
#guard sameBuffers (buffers qsRmsNormBf16 (qsLaunch 256 0x1000)) (buffers mlxRmsSingleRowBf16 (mlxLaunch 256))
#guard sameBuffers (buffers qsRmsNormBf16 (qsLaunch 256 0x1002)) (buffers mlxRmsLoopedBf16 (mlxLaunch 256))

-- The qsflags compile (Metal 3.2) gives the same terms as the mlxflags compile (Metal 4.1).
#guard sameBuffers (buffers qsRmsNormBf16Q (qsLaunch 256 0x1000)) (buffers qsRmsNormBf16 (qsLaunch 256 0x1000))
#guard sameBuffers (buffers mlxRmsSingleRowBf16Q (mlxLaunch 256)) (buffers mlxRmsSingleRowBf16 (mlxLaunch 256))
#guard sameBuffers (buffers mlxRmsLoopedBf16Q (mlxLaunch 256)) (buffers mlxRmsLoopedBf16 (mlxLaunch 256))

-- H = 200 (H % 128 ≠ 0): MLX rms_single_row adds 0 * 0 for the padding lanes, QS skips them.
#guard differs (output qsRmsNormBf16 (qsLaunch 200 0x1000)) (output mlxRmsSingleRowBf16 (mlxLaunch 200))
#eval report (output qsRmsNormBf16 (qsLaunch 200 0x1000)) (output mlxRmsSingleRowBf16 (mlxLaunch 200))

-- H = 4352 > 4096, lsize = 1024: the QS loop path matches rms_looped.
#guard sameBuffers (buffers qsRmsNormBf16 (qsLaunch 4352 0x1000)) (buffers mlxRmsLoopedBf16 (mlxLaunch 4352))
#guard written 4352 (output mlxRmsLoopedBf16 (mlxLaunch 4352))

-- A read of x outside its region fails rather than reading a default value.
#guard !written 256 (output qsRmsNormBf16 { qsLaunch 256 0x1000 with
  regions := (qsLaunch 256 0x1000).regions.set! 0 (buffer 252 0 0x1000) })

open Llvmlean.Equiv in
/-- The QS looped path and MLX `rms_looped` (H = 256) agree in every value model: `check` runs
    compiled (`native_decide`), and `check_sound` turns it into the claim. Test only: the
    library itself uses no `native_decide`. -/
theorem rmsLoopedEquiv : PairEquivClaim qsRmsNormBf16 mlxRmsLoopedBf16 (qsLaunch 256 0x1002) (mlxLaunch 256) :=
  check_sound _ _ _ _ (by native_decide)

end RmsEval
