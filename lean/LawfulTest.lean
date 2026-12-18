import Llvmlean.Lawful

/-! The RefModel differential test of the float laws.

The reference model with flush-to-zero (`ftz := true`) is IEEE 754 binary arithmetic as the GPU
does it. Every law field of `LawfulModel` is decided here, as the same `Prop`
(`LawMulOne`, `LawFmaZero`, `LawAddZero`, `LawSimdSumOne`, `LawBroadcast`), on values built only
the way `IsRes` and `NonNeg` build them, from edge and random bit patterns. A law stated too
strongly fails here. It is a test, not a proof: the claim stays "every lawful model". -/

open Llvmlean Llvmlean.Ref Llvmlean.Lawful

namespace LawfulTest

def P : Params := { ftz := true }

/-- The reference model as a value model. -/
def RV : Equiv.ValueModel Nat where
  lit _ b := b
  bin op t a b := opBin P op t a b
  neg t a := opNeg t a
  ext s d a := opConvert P s d a
  trunc s d a := opConvert P s d a
  ofUInt t w n := encode P t.fmt (intNum false w n)
  ofSInt t w n := encode P t.fmt (intNum true w n)
  call p xs := opCall P p xs
  simdSum t lanes := opSimdSum P t lanes
  simdBroadcast t lanes k := opSimdBroadcast t lanes k

def edges : FTy → List Nat
  | .f32 => [0, 0x80000000, 1, 0x80000001, 0x007FFFFF, 0x807FFFFF, 0x00800000, 0x80800000,
      0x00800001, 0x3F800000, 0xBF800000, 0x7F7FFFFF, 0xFF7FFFFF, 0x7F800000, 0xFF800000,
      0x7FC00000, 0xFFC00000, 0x7F800001, 0x40490FDB, 0x1F800000, 0x5F800000, 0x33800000]
  | .bf16 => [0, 0x8000, 1, 0x8001, 0x007F, 0x807F, 0x0080, 0x8080, 0x0081, 0x3F80, 0xBF80,
      0x7F7F, 0xFF7F, 0x7F80, 0xFF80, 0x7FC0, 0xFFC0, 0x7F81, 0x4049, 0x1F80, 0x5F80, 0x3380]

/-- `n` pseudo-random bit patterns of `t` (a fixed linear congruential sequence). -/
def randoms (t : FTy) (n : Nat) : List Nat :=
  let w := 2 * t.fmt.signBit
  (List.range n).map fun i => (1103515245 * (i + 7919) * (i + 17) + 12345) % 2147483648 * 2 % w

def inputs (t : FTy) : List Nat := edges t ++ randoms t 24

/-- Values `IsRes` holds of: every arithmetic op on the inputs, and the regular literals. -/
def resValues (t : FTy) : List Nat :=
  let xs := inputs t
  let bins := xs.flatMap fun a => xs.flatMap fun b =>
    [FBin.fadd, .fsub, .fmul, .fdiv].map fun op => RV.bin op t a b
  let rs := xs.map fun a => RV.call (.rsqrt t) [a]
  let fmas := xs.flatMap fun a => (randoms t 6).flatMap fun b => (edges t).map fun c =>
    RV.call (.fmuladd t) [a, b, c]
  let sums := xs.flatMap fun a => (edges t).map fun b => RV.simdSum t [some a, none, some b]
  let lits := xs.filter (litRegular t ·)
  bins ++ rs ++ fmas ++ sums ++ lits

/-- f32 subnormals: an `fptrunc` to bf16 rounds them into the bf16 subnormal range (bf16 and f32
    have the same exponent range, so only these do). -/
def f32Subnormals : List Nat :=
  [1, 0x00012345, 0x003FFFFF, 0x00400000, 0x007F0000, 0x007F7FFF, 0x80000001, 0x80400000, 0x807F0000]

/-- `IsRes` values of bf16 built by `IsRes.trunc`: `fptrunc` f32 to bf16 of the f32 edge and
    random values and of f32 subnormals. -/
def truncValues : List Nat :=
  (inputs .f32 ++ f32Subnormals).map (RV.trunc .f32 .bf16)

/-- bf16 bits that are subnormal (exponent 0, fraction not 0). -/
def bf16Subnormal (b : Nat) : Bool := b % 0x8000 != 0 && b % 0x8000 < 0x80

-- Without FTZ, an f32 subnormal truncates to a bf16 subnormal, on which x * 1.0 = x would fail;
-- the FTZ model flushes it to ±0 (the device's behaviour, probe caveat:float_law_l1_fptrunc_bf16).
#guard bf16Subnormal (Ref.opConvert {} .f32 .bf16 0x00400000)
#guard (f32Subnormals.map (RV.trunc .f32 .bf16)).all (· % 0x8000 == 0)
#guard !truncValues.any bf16Subnormal

/-- Values `IsRes` and `NonNeg` both hold of, built by `NonNeg`'s constructors to depth 2. -/
def nonNegValues (t : FTy) : List Nat :=
  let base := (inputs t).filter (litNonNeg t ·)
  let xs := inputs t
  let step (vs : List Nat) : List Nat :=
    vs ++ vs.flatMap (fun a => xs.map fun x => RV.call (.fmuladd t) [x, x, a])
      ++ vs.flatMap (fun a => base.flatMap fun b => [RV.bin .fadd t a b, RV.bin .fmul t a b])
      ++ vs.map (fun a => RV.simdSum t [some a, some (RV.lit t 0), none])
  step (step base) |>.eraseDups

def fail (law : String) (t : FTy) (detail : String) : String := s!"{law} fails on {repr t}: {detail}"

def failures (t : FTy) : List String := Id.run do
  let mut out := []
  -- L1 in both operand orders (`LawMulOne` is the conjunction of x * 1.0 and 1.0 * x).
  for x in resValues t do
    unless decide (LawMulOne RV t x) do out := out ++ [fail "L1 mul_one" t s!"x = {x}"]
  -- L1 on fptrunc results (f32 to bf16), both orders.
  if t == .bf16 then
    for x in truncValues do
      unless decide (LawMulOne RV t x) do out := out ++ [fail "L1 mul_one on fptrunc" t s!"x = {x}"]
  for a in nonNegValues t do
    unless decide (LawFmaZero RV t a) do out := out ++ [fail "L2 fma_zero" t s!"a = {a}"]
    unless decide (LawAddZero RV t a) do out := out ++ [fail "L3 add_zero" t s!"a = {a}"]
  -- L4: lane i holds a; the other lanes are +0 or inactive, for several masks.
  for a in nonNegValues t |>.take 40 do
    for i in [0, 1, 5, 31] do
      for mask in [0, 1, 2] do
        let lanes := (List.range 32).map fun j =>
          if j == i then some a else if (mask == 1 && j % 2 == 1) || (mask == 2 && j > 7) then none
          else some (RV.lit t 0)
        unless decide (OnlyLane RV t lanes i a) do out := out ++ [fail "L4 setup" t s!"lane {i}"]
        unless decide (LawSimdSumOne RV t lanes a) do
          out := out ++ [fail "L4 simd_sum_one" t s!"a = {a}, lane {i}, mask {mask}"]
  -- L5: broadcast from every active lane.
  let vals := inputs t
  let lanes := (List.range 32).map fun j => if j % 3 == 2 then none else some (vals.getD j 0)
  for k in List.range 32 do
    match lanes[k]? with
    | some (some v) =>
      unless decide (LawBroadcast RV t lanes k v) do out := out ++ [fail "L5 broadcast" t s!"lane {k}"]
    | _ => pure ()
  return out

/-- Negative controls: without the side conditions the laws are false in IEEE with FTZ, so the
    test would catch a law stated too strongly. -/
def controls : List String :=
  [ -- L1 on a raw subnormal input (not an op result): FTZ gives +0.
    (decide (LawMulOne RV .f32 1), "L1 holds for a raw subnormal"),
    -- each order alone, so the conjunction does not hide an order that would hold.
    (decide (RV.bin .fmul .f32 1 (RV.lit .f32 0x3F800000) = 1), "L1 (x * 1.0) holds for a raw subnormal"),
    (decide (RV.bin .fmul .f32 (RV.lit .f32 0x3F800000) 1 = 1), "L1 (1.0 * x) holds for a raw subnormal"),
    -- L3 and L2 on -0 (not NonNeg): -0 + +0 = +0.
    (decide (LawAddZero RV .f32 0x80000000), "L3 holds for -0"),
    (decide (LawFmaZero RV .f32 0x80000000), "L2 holds for -0"),
    -- L4 with two non-zero lanes.
    (decide (LawSimdSumOne RV .f32 [some 0x3F800000, some 0x3F800000] 0x3F800000), "L4 holds with two lanes") ]
  |>.filterMap fun (holds, what) => if holds then some s!"control: {what}" else none

#eval do
  let fs := failures .f32 ++ failures .bf16 ++ controls
  unless fs.isEmpty do throw (IO.userError (String.intercalate "\n" (fs.take 20)))
  IO.println s!"float laws hold on {(resValues .f32).length + (resValues .bf16).length} op results, {truncValues.length} fptrunc results and {(nonNegValues .f32).length + (nonNegValues .bf16).length} non-negative values; controls fail as expected"

end LawfulTest
