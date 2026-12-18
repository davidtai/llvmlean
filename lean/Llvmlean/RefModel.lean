/-
  The reference model: IEEE 754 binary arithmetic on bit patterns, computed with natural numbers
  only, so the Lean kernel can evaluate it.

  It is used only to evaluate counterexamples when two kernels' terms differ. A `proved` result
  never depends on it: `check_sound` quantifies over every value model.

  Choices that IEEE 754 or LLVM leave open, fixed here:
  - Rounding is round-to-nearest, ties to even.
  - Every NaN result is the positive canonical quiet NaN (exponent all ones, top fraction bit set).
  - `fneg` flips the sign bit of any value, NaN included.
  - `llvm.fmuladd` is fused: `a * b + c` with one rounding.
  - `rsqrt` is correctly rounded. `rsqrt(±0) = ±inf`, `rsqrt(+inf) = +0`, and a negative input
    gives NaN.
  - `simd_sum` adds the active lanes left to right, starting from the first active lane. With no
    active lane it gives `+0`.
  - `simd_broadcast` from an inactive lane gives NaN.
  - `ftz` (a parameter, off by default) flushes subnormal inputs and results to zero with their
    sign.
-/
import Llvmlean.Sem

namespace Llvmlean.Ref

/-- A binary interchange format: exponent and stored fraction widths. -/
structure Fmt where
  ebits : Nat
  mbits : Nat

def _root_.Llvmlean.FTy.fmt : FTy → Fmt
  | .bf16 => ⟨8, 7⟩
  | .f32 => ⟨8, 23⟩

structure Params where
  ftz : Bool := false
  deriving DecidableEq, Repr

namespace Fmt

def bias (f : Fmt) : Nat := 2 ^ (f.ebits - 1) - 1
def expMax (f : Fmt) : Nat := 2 ^ f.ebits - 1
def signBit (f : Fmt) : Nat := 2 ^ (f.ebits + f.mbits)
def zero (f : Fmt) (s : Bool) : Nat := if s then f.signBit else 0
def inf (f : Fmt) (s : Bool) : Nat := f.zero s + f.expMax * 2 ^ f.mbits
def qnan (f : Fmt) : Nat := f.expMax * 2 ^ f.mbits + 2 ^ (f.mbits - 1)

end Fmt

/-- A decoded value. `fin s m e` is `(-1)^s * m * 2^e`; `m = 0` is a signed zero. -/
inductive Num where
  | nan
  | inf (s : Bool)
  | fin (s : Bool) (m : Nat) (e : Int)
  deriving DecidableEq, Repr

def decode (P : Params) (f : Fmt) (bits : Nat) : Num :=
  let b := bits % (2 * f.signBit)
  let s := b ≥ f.signBit
  let ex := b / 2 ^ f.mbits % 2 ^ f.ebits
  let fr := b % 2 ^ f.mbits
  if ex == f.expMax then (if fr == 0 then .inf s else .nan)
  else if ex == 0 then
    (if P.ftz then .fin s 0 0 else .fin s fr (1 - (f.bias : Int) - f.mbits))
  else .fin s (fr + 2 ^ f.mbits) ((ex : Int) - f.bias - f.mbits)

/-- Number of bits of `n` (0 for 0). Structural recursion on fuel, so the kernel evaluates it. -/
def bitlen (n : Nat) : Nat := go n n
where
  go : Nat → Nat → Nat
    | 0, _ => 0
    | fuel + 1, n => if n == 0 then 0 else go fuel (n / 2) + 1

/-- `2 ^ e` as a fraction `(num, den)` of natural numbers. -/
def pow2 (e : Int) : Nat × Nat := if e ≥ 0 then (2 ^ e.toNat, 1) else (1, 2 ^ (-e).toNat)

/-- Round `(-1)^s * n / d * 2^e` (with `n > 0`, `d > 0`) to the format. -/
def roundQ (P : Params) (f : Fmt) (s : Bool) (n d : Nat) (e : Int) : Nat :=
  -- `E` is the exponent of the leading bit: `2^E ≤ n / d * 2^e < 2^(E+1)`.
  let k : Int := (bitlen n : Int) - bitlen d
  let (pn, pd) := pow2 k
  let E : Int := (if n * pd < d * pn then k - 1 else k) + e
  let emin : Int := 1 - (f.bias : Int)
  -- `q` is the exponent of the last kept bit.
  let q : Int := max E emin - f.mbits
  let (sn, sd) := pow2 (e - q)
  let num := n * sn
  let den := d * sd
  let keep := num / den
  let rem := num % den
  let up := 2 * rem > den || (2 * rem == den && keep % 2 == 1)
  let M := if up then keep + 1 else keep
  let (M, q) := if M == 2 ^ (f.mbits + 1) then (M / 2, q + 1) else (M, q)
  if M < 2 ^ f.mbits then
    (if P.ftz || M == 0 then f.zero s else f.zero s + M)
  else
    let be : Int := q + f.mbits + f.bias
    if be ≥ f.expMax then f.inf s
    else f.zero s + be.toNat * 2 ^ f.mbits + (M - 2 ^ f.mbits)

/-- Round an exact finite value. -/
def roundFin (P : Params) (f : Fmt) (s : Bool) (m : Nat) (e : Int) : Nat :=
  if m == 0 then f.zero s else roundQ P f s m 1 e

def encode (P : Params) (f : Fmt) : Num → Nat
  | .nan => f.qnan
  | .inf s => f.inf s
  | .fin s m e => roundFin P f s m e

/-- Exact sum of two finite values, rounded once. An exact zero is `-0` only if both are negative. -/
def addFin (P : Params) (f : Fmt) (sa : Bool) (ma : Nat) (ea : Int) (sb : Bool) (mb : Nat)
    (eb : Int) : Nat :=
  let e := min ea eb
  let a : Int := (if sa then -1 else 1) * (ma * 2 ^ (ea - e).toNat : Nat)
  let b : Int := (if sb then -1 else 1) * (mb * 2 ^ (eb - e).toNat : Nat)
  let t := a + b
  if t == 0 then f.zero (sa && sb) else roundQ P f (t < 0) t.natAbs 1 e

def add (P : Params) (f : Fmt) : Num → Num → Nat
  | .nan, _ | _, .nan => f.qnan
  | .inf sa, .inf sb => if sa == sb then f.inf sa else f.qnan
  | .inf sa, _ => f.inf sa
  | _, .inf sb => f.inf sb
  | .fin sa ma ea, .fin sb mb eb => addFin P f sa ma ea sb mb eb

def Num.neg : Num → Num
  | .nan => .nan
  | .inf s => .inf !s
  | .fin s m e => .fin (!s) m e

def Num.isZero : Num → Bool
  | .fin _ 0 _ => true
  | _ => false

def mul (P : Params) (f : Fmt) : Num → Num → Nat
  | .nan, _ | _, .nan => f.qnan
  | .inf sa, b => if b.isZero then f.qnan else f.inf (sa != sign b)
  | a, .inf sb => if a.isZero then f.qnan else f.inf (sign a != sb)
  | .fin sa ma ea, .fin sb mb eb => roundFin P f (sa != sb) (ma * mb) (ea + eb)
where
  sign : Num → Bool
    | .fin s _ _ | .inf s => s
    | .nan => false

def div (P : Params) (f : Fmt) : Num → Num → Nat
  | .nan, _ | _, .nan => f.qnan
  | .inf _, .inf _ => f.qnan
  | .inf sa, .fin sb _ _ => f.inf (sa != sb)
  | .fin sa _ _, .inf sb => f.zero (sa != sb)
  | .fin sa ma ea, .fin sb mb eb =>
    if mb == 0 then (if ma == 0 then f.qnan else f.inf (sa != sb))
    else if ma == 0 then f.zero (sa != sb)
    else roundQ P f (sa != sb) ma mb (ea - eb)

/-- `a * b + c` with one rounding. -/
def fma (P : Params) (f : Fmt) : Num → Num → Num → Nat
  | .nan, _, _ | _, .nan, _ | _, _, .nan => f.qnan
  | a, b, c =>
    match prod a b with
    | none => f.qnan
    | some (.inf sp) => (match c with
      | .inf sc => if sp == sc then f.inf sp else f.qnan
      | _ => f.inf sp)
    | some (.fin sp mp ep) => (match c with
      | .inf sc => f.inf sc
      | .fin sc mc ec => addFin P f sp mp ep sc mc ec
      | .nan => f.qnan)
    | some .nan => f.qnan
where
  /-- The exact product; `none` for `inf * 0`. -/
  prod : Num → Num → Option Num
    | .inf sa, .inf sb => some (.inf (sa != sb))
    | .inf sa, .fin sb mb _ => if mb == 0 then none else some (.inf (sa != sb))
    | .fin sa ma _, .inf sb => if ma == 0 then none else some (.inf (sa != sb))
    | .fin sa ma ea, .fin sb mb eb => some (.fin (sa != sb) (ma * mb) (ea + eb))
    | _, _ => some .nan

/-- `⌊√n⌋` by Newton's method from above, with structural fuel. -/
def isqrt (n : Nat) : Nat :=
  if n == 0 then 0 else go (bitlen n + 2) (2 ^ ((bitlen n + 1) / 2))
where
  go : Nat → Nat → Nat
    | 0, x => x
    | fuel + 1, x => let y := (x + n / x) / 2; if y < x then go fuel y else x

/-- `1 / √x`, correctly rounded. -/
def rsqrt (P : Params) (f : Fmt) : Num → Nat
  | .nan => f.qnan
  | .inf true => f.qnan
  | .inf false => f.zero false
  | .fin s 0 _ => f.inf s
  | .fin true _ _ => f.qnan
  | .fin false m e =>
    -- Make the exponent even: x = m' * 2^(2h).
    let (m', h) : Nat × Int := if e % 2 == 0 then (m, e / 2) else (2 * m, (e - 1) / 2)
    -- y = ⌊2^K / √m'⌋ has at least `mbits + 3` bits, so rounding `y + 1/2` when inexact equals
    -- rounding the exact value: no rounding boundary lies strictly between `y` and `y + 1`.
    let K := bitlen m' + f.mbits + 4
    let y := isqrt (2 ^ (2 * K) / m')
    if y * y * m' == 2 ^ (2 * K) then roundQ P f false y 1 (-(K : Int) - h)
    else roundQ P f false (2 * y + 1) 2 (-(K : Int) - h)

/-- The value of a `w`-bit integer, unsigned or signed. -/
def intNum (signed : Bool) (w n : Nat) : Num :=
  let v := n % 2 ^ w
  if signed && w > 0 && v ≥ 2 ^ (w - 1) then .fin true (2 ^ w - v) 0 else .fin false v 0

/-! ## The operations, on bit patterns of the given type -/

def dec (P : Params) (t : FTy) (x : Nat) : Num := decode P t.fmt x

def opBin (P : Params) (op : FBin) (t : FTy) (x y : Nat) : Nat :=
  let a := dec P t x
  let b := dec P t y
  match op with
  | .fadd => add P t.fmt a b
  | .fsub => add P t.fmt a b.neg
  | .fmul => mul P t.fmt a b
  | .fdiv => div P t.fmt a b

def opNeg (t : FTy) (x : Nat) : Nat := (x % (2 * t.fmt.signBit)) ^^^ t.fmt.signBit

def opConvert (P : Params) (src dst : FTy) (x : Nat) : Nat := encode P dst.fmt (dec P src x)

def opCall (P : Params) : Prim → List Nat → Nat
  | .rsqrt t, [x] => rsqrt P t.fmt (dec P t x)
  | .fmuladd t, [a, b, c] => fma P t.fmt (dec P t a) (dec P t b) (dec P t c)
  | .rsqrt t, _ | .fmuladd t, _ | .simdSum t, _ | .simdBroadcast t, _ => t.fmt.qnan
  | .wgBarrier, _ | .convertF32U32, _ | .lifetimeStart, _ | .lifetimeEnd, _ => FTy.f32.fmt.qnan

def opSimdSum (P : Params) (t : FTy) (lanes : List (Option Nat)) : Nat :=
  match lanes.filterMap id with
  | [] => t.fmt.zero false
  | x :: xs => xs.foldl (fun acc y => opBin P .fadd t acc y) x

def opSimdBroadcast (t : FTy) (lanes : List (Option Nat)) (k : Nat) : Nat :=
  (lanes[k]?.bind id).getD t.fmt.qnan

/-- The reference model as an interpreter model. -/
def model (P : Params) : FloatModel Id Nat where
  lit _ b := pure b
  bin _ op t a b := pure (opBin P op t a b)
  neg _ t a := pure (opNeg t a)
  ext _ s d a := pure (opConvert P s d a)
  trunc _ s d a := pure (opConvert P s d a)
  ofUInt _ t w n := pure (encode P t.fmt (intNum false w n))
  ofSInt _ t w n := pure (encode P t.fmt (intNum true w n))
  call _ p xs := pure (opCall P p xs)
  simdSum _ t lanes := pure (opSimdSum P t lanes)
  simdBroadcast _ t lanes k := pure (opSimdBroadcast t lanes k)

end Llvmlean.Ref
