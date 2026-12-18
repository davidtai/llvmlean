import Llvmlean.Equiv
import Llvmlean.RefModel

/-!
# Equality in every lawful float model

`Llvmlean.Equiv.check_sound` proves two kernels equal in EVERY value model: the float operations
are uninterpreted, so only identical terms are equal. This module states the weaker claim
"equal in every LAWFUL value model": a model whose operations also satisfy the float laws below,
identities that IEEE 754 rounding with flush-to-zero gives (the rounding-law design).

The gate pins `LawfulModel`, `LawfulPairEquivClaim` and `check_law` and decodes the claim kind
from the statement head; `check_sound_lawful` keeps its name and signature.

## Where a law applies

The GPU flushes subnormal RESULTS of every arithmetic op (FTZ), so an op result is never
subnormal. Each law therefore applies only to values that the model's own operations build:
- `IsRes V t v`: `v` is the result of an arithmetic op (`fadd`, `fsub`, `fmul`, `fdiv`,
  `rsqrt`, `fmuladd`, `simd_sum`) or a literal that is neither subnormal nor NaN. A raw input is
  none of these, so no law is ever applied to a raw loaded value.
- `NonNeg V t v`: `v` is `+0` or positive (or a NaN result), never `-0`: a non-negative literal,
  `fmuladd x x a`, `a + b`, `a * b` with `a`, `b` non-negative, or a `simd_sum` of non-negative
  lanes.

## The laws (the fields of `LawfulModel`)

Each field is a named `Prop` with a `Decidable` instance; the RefModel differential test
(`LawfulTest`) decides exactly these `Prop`s.
- `mul_one` (L1): `LawMulOne`: `x * 1.0 = x` for `IsRes x`.
- `fma_zero` (L2): `LawFmaZero`: `fmuladd(+0, +0, a) = a` for `IsRes a` and `NonNeg a`.
- `add_zero` (L3): `LawAddZero`: `a + (+0) = a` for `IsRes a` and `NonNeg a`.
- `simd_sum_one` (L4): `LawSimdSumOne`: `simd_sum` over lanes where only lane `i` may hold a value
  other than `+0` (`OnlyLane`) is that lane's value, for `IsRes a` and `NonNeg a`. It holds for
  every order of the additions.
- `broadcast` (L5): `LawBroadcast`: `simd_broadcast` from an active lane `k` is lane `k`'s value.
-/

namespace Llvmlean.Lawful

open Llvmlean.Equiv

/-- The bits of `1.0` in a float type. -/
def oneBits : FTy → Nat
  | .bf16 => 0x3F80
  | .f32 => 0x3F800000

/-- Literal bits in range that are neither subnormal nor NaN. -/
def litRegular (t : FTy) (bits : Nat) : Bool :=
  let f := t.fmt
  let ex := bits / 2 ^ f.mbits % 2 ^ f.ebits
  let fr := bits % 2 ^ f.mbits
  bits < 2 * f.signBit && !(ex == 0 && fr != 0) && !(ex == f.expMax && fr != 0)

/-- A regular literal with the sign bit clear: `+0`, positive or `+inf`. -/
def litNonNeg (t : FTy) (bits : Nat) : Bool :=
  litRegular t bits && bits < t.fmt.signBit

variable {F : Type}

/-- `v` is an arithmetic op's result or a regular literal. -/
inductive IsRes (V : ValueModel F) : FTy → F → Prop
  | bin (op : FBin) (t : FTy) (a b : F) : IsRes V t (V.bin op t a b)
  | rsqrt (t : FTy) (a : F) : IsRes V t (V.call (.rsqrt t) [a])
  | fmuladd (t : FTy) (a b c : F) : IsRes V t (V.call (.fmuladd t) [a, b, c])
  | simdSum (t : FTy) (lanes : List (Option F)) : IsRes V t (V.simdSum t lanes)
  | lit (t : FTy) (bits : Nat) : litRegular t bits = true → IsRes V t (V.lit t bits)

/-- `v` is `+0` or positive (or a NaN result), never `-0`. -/
inductive NonNeg (V : ValueModel F) : FTy → F → Prop
  | lit (t : FTy) (bits : Nat) : litNonNeg t bits = true → NonNeg V t (V.lit t bits)
  | fmaSq (t : FTy) (x a : F) : NonNeg V t a → NonNeg V t (V.call (.fmuladd t) [x, x, a])
  | add (t : FTy) (a b : F) : NonNeg V t a → NonNeg V t b → NonNeg V t (V.bin .fadd t a b)
  | mul (t : FTy) (a b : F) : NonNeg V t a → NonNeg V t b → NonNeg V t (V.bin .fmul t a b)
  | simdSum (t : FTy) (lanes : List (Option F)) :
      (∀ v, some v ∈ lanes → NonNeg V t v) → NonNeg V t (V.simdSum t lanes)

/-- Lane `i` holds `a`, and every other lane is inactive or holds the literal `+0`. -/
def OnlyLane (V : ValueModel F) (t : FTy) (lanes : List (Option F)) (i : Nat) (a : F) : Prop :=
  lanes[i]? = some (some a) ∧
    ∀ j, j < lanes.length → j ≠ i → lanes[j]? = some none ∨ lanes[j]? = some (some (V.lit t 0))

def LawMulOne (V : ValueModel F) (t : FTy) (x : F) : Prop :=
  V.bin .fmul t x (V.lit t (oneBits t)) = x

def LawFmaZero (V : ValueModel F) (t : FTy) (a : F) : Prop :=
  V.call (.fmuladd t) [V.lit t 0, V.lit t 0, a] = a

def LawAddZero (V : ValueModel F) (t : FTy) (a : F) : Prop :=
  V.bin .fadd t a (V.lit t 0) = a

def LawSimdSumOne (V : ValueModel F) (t : FTy) (lanes : List (Option F)) (a : F) : Prop :=
  V.simdSum t lanes = a

def LawBroadcast (V : ValueModel F) (t : FTy) (lanes : List (Option F)) (k : Nat) (v : F) : Prop :=
  V.simdBroadcast t lanes k = v

section
variable [DecidableEq F] (V : ValueModel F)
instance (t lanes i a) : Decidable (OnlyLane V t lanes i a) := by unfold OnlyLane; infer_instance
instance (t x) : Decidable (LawMulOne V t x) := by unfold LawMulOne; infer_instance
instance (t a) : Decidable (LawFmaZero V t a) := by unfold LawFmaZero; infer_instance
instance (t a) : Decidable (LawAddZero V t a) := by unfold LawAddZero; infer_instance
instance (t lanes a) : Decidable (LawSimdSumOne V t lanes a) := by
  unfold LawSimdSumOne; infer_instance
instance (t lanes k v) : Decidable (LawBroadcast V t lanes k v) := by
  unfold LawBroadcast; infer_instance
end

/-- A value model whose operations satisfy the float laws L1-L5 (see the module docstring). -/
structure LawfulModel (F : Type) where
  toValueModel : ValueModel F
  mul_one : ∀ t x, IsRes toValueModel t x → LawMulOne toValueModel t x
  fma_zero : ∀ t a, IsRes toValueModel t a → NonNeg toValueModel t a → LawFmaZero toValueModel t a
  add_zero : ∀ t a, IsRes toValueModel t a → NonNeg toValueModel t a → LawAddZero toValueModel t a
  simd_sum_one : ∀ t lanes i a, OnlyLane toValueModel t lanes i a → IsRes toValueModel t a →
    NonNeg toValueModel t a → LawSimdSumOne toValueModel t lanes a
  broadcast : ∀ t (lanes : List (Option F)) k v, lanes[k]? = some (some v) →
    LawBroadcast toValueModel t lanes k v

/-- Both runs succeed and leave every writable buffer equal, in every lawful value model and for
    every input. -/
def LawfulPairEquivClaim (f g : Func) (lf lg : Launch FT) : Prop :=
  ∀ (F : Type) (V : LawfulModel F) (ι : Nat → Nat → F),
    ∃ m₁ m₂,
      (run V.toValueModel.toModel f (lf.map (eval V.toValueModel ι))).run = .ok m₁ ∧
      (run V.toValueModel.toModel g (lg.map (eval V.toValueModel ι))).run = .ok m₂ ∧
      writableBuffers m₁ (lf.map (eval V.toValueModel ι)) =
        writableBuffers m₂ (lg.map (eval V.toValueModel ι))

/-- The all-models claim implies the lawful one: the lawful claim is the weaker. -/
theorem all_models_implies_lawful {f g : Func} {lf lg : Launch FT}
    (h : PairEquivClaim f g lf lg) : LawfulPairEquivClaim f g lf lg :=
  fun F V ι => h F V.toValueModel ι

/-- The lawful check. For now it is `check`; the normalisation pass with the four rewrite rules
    comes next. -/
def check_law (f g : Func) (lf lg : Launch FT) : Bool :=
  check f g lf lg

theorem check_sound_lawful (f g : Func) (lf lg : Launch FT) (hc : check_law f g lf lg = true) :
    LawfulPairEquivClaim f g lf lg :=
  all_models_implies_lawful (check_sound f g lf lg hc)

end Llvmlean.Lawful
