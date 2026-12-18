import Llvmlean.RefModel

open Llvmlean Llvmlean.Ref

/-! Known values. Each is checked by the Lean kernel (`decide +kernel`), which is how a
counterexample's evaluation is checked. -/

private def P : Params := {}

-- 1 / 3 rounds up in binary32.
example : opBin P .fdiv .f32 0x3F800000 0x40400000 = 0x3EAAAAAB := by decide +kernel
-- 1 + 2^-24 is a tie and rounds to even (1).
example : opBin P .fadd .f32 0x3F800000 0x33800000 = 0x3F800000 := by decide +kernel
-- 1 + 3 * 2^-25 rounds up to 1 + 2^-23.
example : opBin P .fadd .f32 0x3F800000 0x33C00000 = 0x3F800001 := by decide +kernel
-- x - x = +0, and -0 + -0 = -0.
example : opBin P .fsub .f32 0x3F800000 0x3F800000 = 0 := by decide +kernel
example : opBin P .fadd .f32 0x80000000 0x80000000 = 0x80000000 := by decide +kernel
-- Overflow goes to infinity.
example : opBin P .fadd .f32 0x7F7FFFFF 0x7F7FFFFF = 0x7F800000 := by decide +kernel
-- Subnormals: min * 0.5 is a tie to 0, min * 0.75 rounds to min; with ftz, min * 1 is +0.
example : opBin P .fmul .f32 0x00000001 0x3F000000 = 0 := by decide +kernel
example : opBin P .fmul .f32 0x00000001 0x3F400000 = 1 := by decide +kernel
example : opBin { ftz := true } .fmul .f32 0x00000001 0x3F800000 = 0 := by decide +kernel
-- inf * 0 and 0 / 0 are the canonical NaN.
example : opBin P .fmul .f32 0x7F800000 0 = 0x7FC00000 := by decide +kernel
example : opBin P .fdiv .f32 0 0 = 0x7FC00000 := by decide +kernel
-- rsqrt is correctly rounded.
example : opCall P (.rsqrt .f32) [0x40800000] = 0x3F000000 := by decide +kernel
example : opCall P (.rsqrt .f32) [0x40000000] = 0x3F3504F3 := by decide +kernel
example : opCall P (.rsqrt .f32) [0x80000000] = 0xFF800000 := by decide +kernel
example : opCall P (.rsqrt .f32) [0xBF800000] = 0x7FC00000 := by decide +kernel
-- fmuladd is fused: (1 + 2^-23)(1 - 2^-24) - 1 = 2^-25 * (2 - 2^-22) exactly; unfused it is 0.
example : opCall P (.fmuladd .f32) [0x3F800001, 0x3F7FFFFF, 0xBF800000] = 0x337FFFFE := by
  decide +kernel
example : opBin P .fsub .f32 (opBin P .fmul .f32 0x3F800001 0x3F7FFFFF) 0x3F800000 = 0 := by
  decide +kernel
-- bf16: f32 -> bf16 ties go to even, and bf16 -> f32 is exact.
example : opConvert P .f32 .bf16 0x3F808000 = 0x3F80 := by decide +kernel
example : opConvert P .f32 .bf16 0x3F818000 = 0x3F82 := by decide +kernel
example : opConvert P .f32 .bf16 0x3F808001 = 0x3F81 := by decide +kernel
example : opConvert P .bf16 .f32 0x3F81 = 0x3F810000 := by decide +kernel
example : opConvert P .f32 .bf16 0x7F7FFFFF = 0x7F80 := by decide +kernel
-- Integer conversions: 2^24 + 1 is a tie to 2^24; i32 -1 is -1.
example : Id.run ((model P).ofUInt ⟨0, 0⟩ .f32 32 16777217) = 0x4B800000 := by decide +kernel
example : Id.run ((model P).ofSInt ⟨0, 0⟩ .f32 32 0xFFFFFFFF) = 0xBF800000 := by decide +kernel
-- simd_sum adds the active lanes left to right: (2^24 + 1) + 1 = 2^24 twice, but 1 + 1 + 2^24
-- is 2^24 + 2.
example : opSimdSum P .f32 [some 0x4B800000, none, some 0x3F800000, some 0x3F800000] = 0x4B800000 := by
  decide +kernel
example : opSimdSum P .f32 [some 0x3F800000, some 0x3F800000, none, some 0x4B800000] = 0x4B800001 := by
  decide +kernel

/-! Differential test against the machine's binary32 arithmetic (round to nearest even, no flush)
on pseudo-random operands. NaN results only need to be NaN on both sides. -/

private def isNaN32 (x : Nat) : Bool := x / 2 ^ 23 % 2 ^ 8 == 255 && x % 2 ^ 23 != 0

private def lcg (s : UInt64) : UInt64 := s * 6364136223846793005 + 1442695040888963407

/-- Operands: half fully random patterns, half with exponents near each other so that additions
    cancel and round. -/
private def operands (n : Nat) : List (Nat × Nat) := Id.run do
  let mut s : UInt64 := 0x2545F4914F6CDD1D
  let mut out := []
  for i in [0:n] do
    s := lcg s
    let a := (s >>> 32).toNat
    s := lcg s
    let b := (s >>> 32).toNat
    let b := if i % 2 == 0 then b else (a &&& 0xFF800000) ^^^ (b % 2 ^ 25)
    out := (a, b) :: out
  return out

private def hw (op : FBin) (a b : Nat) : Nat :=
  let x := Float32.ofBits a.toUInt32
  let y := Float32.ofBits b.toUInt32
  let r := match op with
    | .fadd => x + y
    | .fsub => x - y
    | .fmul => x * y
    | .fdiv => x / y
  r.toBits.toNat

private def mismatches (op : FBin) : List (Nat × Nat × Nat × Nat) :=
  (operands 20000).filterMap fun (a, b) =>
    let r := opBin P op .f32 a b
    let h := hw op a b
    if r == h || (isNaN32 r && isNaN32 h) then none else some (a, b, r, h)

#guard (mismatches .fadd).take 5 == []
#guard (mismatches .fsub).take 5 == []
#guard (mismatches .fmul).take 5 == []
#guard (mismatches .fdiv).take 5 == []

/-! `rsqrt` against an independent exact test: for a positive finite `x`, the result `r` is
correctly rounded iff the true value `1/√x` lies between the midpoints from `r` to its neighbours.
Positive binary32 patterns are ordered like their values, so the neighbours are `r - 1` and
`r + 1`. With `m` the midpoint, `m ≤ 1/√x ⟺ m² · x ≤ 1`. -/

private def posFin (x : Nat) : Option (Nat × Int) :=
  match dec P .f32 x with
  | .fin false m e => if m == 0 then none else some (m, e)
  | _ => none

/-- Compare `m * 2^e` with 1. -/
private def cmp1 (m : Nat) (e : Int) : Ordering :=
  if e ≥ 0 then compare (m * 2 ^ e.toNat) 1 else compare m (2 ^ (-e).toNat)

/-- `((v + w) / 2)² · x` as `(mantissa, exponent)`. -/
private def midSqTimes (v w x : Nat × Int) : Nat × Int :=
  let e0 := min v.2 w.2
  let s := v.1 * 2 ^ (v.2 - e0).toNat + w.1 * 2 ^ (w.2 - e0).toNat
  (s * s * x.1, 2 * (e0 - 1) + x.2)

private def rsqrtOk (x : Nat) : Bool :=
  let r := opCall P (.rsqrt .f32) [x]
  match posFin x, posFin r with
  | some xv, some rv =>
    let below := (posFin (r - 1)).all fun l => let (m, e) := midSqTimes rv l xv; cmp1 m e != .gt
    let above := (posFin (r + 1)).all fun u => let (m, e) := midSqTimes rv u xv; cmp1 m e != .lt
    below && above
  | some _, none => false
  | none, _ => true

#guard ((operands 4000).filter fun (a, b) => !rsqrtOk (a % 2 ^ 31) || !rsqrtOk (b % 2 ^ 23)).take 5
  == []
