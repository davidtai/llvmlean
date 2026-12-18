import Llvmlean.Equiv

/-!
# Equality in every lawful float model

`Llvmlean.Equiv.check_sound` proves two kernels equal in EVERY value model: the float operations
are uninterpreted, so only identical terms are equal. This module states the weaker claim
"equal in every LAWFUL value model": a model whose operations also satisfy a small set of
identities that correct rounding gives (the rounding-law design, laws L1-L5 and FTZ).

The gate decodes the claim kind from these constant names: `LawfulPairEquivClaim`, `check_law`
and `check_sound_lawful` must keep their names and signatures.

Every law is stated only for values `res` holds of: op results and literals. Under the GPU's
flush-to-zero an op result is never subnormal, so no law is ever applied to a raw loaded value.
-/

namespace Llvmlean.Lawful

open Llvmlean.Equiv

/-- The bits of `1.0` in a float type. -/
def oneBits : FTy → Nat
  | .bf16 => 0x3F80
  | .f32 => 0x3F800000

/-- A value model whose operations satisfy the float laws.
    - `res t v`: `v` is an op result or a literal (never subnormal under FTZ).
    - `nn t v`: `v` is `+0` or positive: never `-0` and never negative.
    The laws hold in IEEE 754 arithmetic with results flushed to zero, in every rounding mode. -/
structure LawfulModel (F : Type) extends ValueModel F where
  res : FTy → F → Prop
  nn : FTy → F → Prop
  /-- L1: `x * 1.0 = x` for an op result `x`. -/
  mul_one : ∀ t x, res t x → bin .fmul t x (lit t (oneBits t)) = x
  /-- L2: `fma(+0, +0, a) = a` for an op result or literal `a` that is `+0` or positive. -/
  fma_zero : ∀ t a, res t a → nn t a → call (.fmuladd t) [lit t 0, lit t 0, a] = a
  /-- L3: `a + (+0) = a` for an op result or literal `a` that is `+0` or positive. -/
  add_zero : ∀ t a, res t a → nn t a → bin .fadd t a (lit t 0) = a
  /-- L5: `simd_broadcast` from an active lane `k` returns lane `k`'s value. -/
  broadcast : ∀ t lanes k v, lanes[k]? = some (some v) → simdBroadcast t lanes k = v

/-- Both runs succeed and leave every writable buffer equal, in every lawful value model and for
    every input. -/
def LawfulPairEquivClaim (f g : Func) (lf lg : Launch FT) : Prop :=
  ∀ (F : Type) (V : LawfulModel F) (ι : Nat → Nat → F),
    ∃ m₁ m₂,
      (run V.toValueModel.toModel f (lf.map (eval V.toValueModel ι))).run = .ok m₁ ∧
      (run V.toValueModel.toModel g (lg.map (eval V.toValueModel ι))).run = .ok m₂ ∧
      writableBuffers m₁ (lf.map (eval V.toValueModel ι)) =
        writableBuffers m₂ (lg.map (eval V.toValueModel ι))

/-- The lawful check. For now it is `check`; the normalisation pass with the four rewrite rules
    comes next. -/
def check_law (f g : Func) (lf lg : Launch FT) : Bool :=
  check f g lf lg

theorem check_sound_lawful (f g : Func) (lf lg : Launch FT) (hc : check_law f g lf lg = true) :
    LawfulPairEquivClaim f g lf lg := by
  intro F V ι
  exact check_sound f g lf lg hc F V.toValueModel ι

end Llvmlean.Lawful
