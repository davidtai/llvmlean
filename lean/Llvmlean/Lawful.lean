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
  `rsqrt`, `fmuladd`, `simd_sum`), of an `fptrunc` to `t`, or a literal that is neither
  subnormal nor NaN. A raw input is none of these, so no law is ever applied to a raw loaded
  value. `fptrunc` is in the set because the device flushes its subnormal results too: an f32
  value that rounds into the bf16 subnormal range gives `±0` (probe
  `caveat:float_law_l1_fptrunc_bf16`, which also measured bf16 `x * 1` and `1 * x` bit-exact).
- `NonNeg V t v`: `v` is `+0` or positive (or a NaN result), never `-0`: a non-negative literal,
  `fmuladd x x a`, `a + b`, `a * b` with `a`, `b` non-negative, or a `simd_sum` of non-negative
  lanes.

## The laws (the fields of `LawfulModel`)

Each field is a named `Prop` with a `Decidable` instance; the RefModel differential test
(`LawfulTest`) decides exactly these `Prop`s.
- `mul_one` (L1): `LawMulOne`: `x * 1.0 = x` and `1.0 * x = x` (both operand orders, one field)
  for `IsRes x`. It does not state that `fmul` is commutative in general.
- `fma_zero` (L2): `LawFmaZero`: `fmuladd(+0, +0, a) = a` for `IsRes a` and `NonNeg a`.
- `add_zero` (L3): `LawAddZero`: `a + (+0) = a` for `IsRes a` and `NonNeg a`.
- `simd_sum_one` (L4): `LawSimdSumOne`: `simd_sum` over lanes where only lane `i` may hold a value
  other than `+0` (`OnlyLane`) is that lane's value, for `IsRes a` and `NonNeg a`. It holds for
  every order of the additions.
- `broadcast` (L5): `LawBroadcast`: `simd_broadcast` from an active lane `k` is lane `k`'s value.

## The check

`check_law` runs both kernels on the free model, as `check` does, and compares the writable
buffers after `norm` has rewritten every term in them. `norm` works bottom up: it normalises the
arguments of a node, then tries these rules once at the node. A side condition is decided on the
term by the lattice `isResT` / `nnT` (the term forms of `IsRes` / `NonNeg`), never on a value.
- R1 (L1): `x * 1.0 → x` and `1.0 * x → x` when `isResT x`.
- R2 (L2): `fmuladd(+0, +0, a) → a` when `nnT a` (which implies `isResT a`, `nnT_isResT`).
- R3 (L4 with L3): `simd_sum` → `a` when `a` is the only argument that is not the literal `+0`,
  every argument is an active lane, and `nnT a`.
- R4 (L5): `simd_broadcast` from lane `k` → lane `k`'s term, when lane `k` is active.

`norm_sound` proves `eval V ι (norm t) = eval V ι t` in every lawful model, one lemma per rule
(`rewrite_sound`). `check_sound_lawful` follows from it, `run_eval` and `writableBuffers_map`.
`check_law_of_check`: every pair `check` proves, `check_law` proves too.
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

/-- `v` is an arithmetic op's result, an `fptrunc` result, or a regular literal. -/
inductive IsRes (V : ValueModel F) : FTy → F → Prop
  | bin (op : FBin) (t : FTy) (a b : F) : IsRes V t (V.bin op t a b)
  | rsqrt (t : FTy) (a : F) : IsRes V t (V.call (.rsqrt t) [a])
  | fmuladd (t : FTy) (a b c : F) : IsRes V t (V.call (.fmuladd t) [a, b, c])
  | simdSum (t : FTy) (lanes : List (Option F)) : IsRes V t (V.simdSum t lanes)
  /-- `fptrunc` from `s` to `t` (the device flushes a subnormal `t` result to `±0`). -/
  | trunc (s t : FTy) (a : F) : IsRes V t (V.trunc s t a)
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

/-- L1 in both operand orders: `x * 1.0 = x` and `1.0 * x = x`. (Only these two products; no
    general commutativity of `fmul`.) -/
def LawMulOne (V : ValueModel F) (t : FTy) (x : F) : Prop :=
  V.bin .fmul t x (V.lit t (oneBits t)) = x ∧ V.bin .fmul t (V.lit t (oneBits t)) x = x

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

/-- The all-models claim implies the lawful one: the lawful claim is the weaker. (Not used by
    `check_sound_lawful`, which goes through `norm_sound`.) -/
theorem all_models_implies_lawful {f g : Func} {lf lg : Launch FT}
    (h : PairEquivClaim f g lf lg) : LawfulPairEquivClaim f g lf lg :=
  fun F V ι => h F V.toValueModel ι

/-! ## Induction over terms

`FT` nests its arguments in a `List`, so the plain recursor has two motives. `ft_ind` gives the
one-motive form: prove the property of a term from the property of its arguments. -/

/-- The arguments of a term. -/
def kids : FT → List FT
  | .node _ args => args

mutual
theorem ft_ind {P : FT → Prop} (step : ∀ x, (∀ a ∈ kids x, P a) → P x) : ∀ x, P x
  | .node hd args => step (.node hd args) (ft_indList step args)

theorem ft_indList {P : FT → Prop} (step : ∀ x, (∀ a ∈ kids x, P a) → P x) :
    ∀ xs : List FT, ∀ a ∈ xs, P a
  | [], a, ha => by simp at ha
  | x :: xs, a, ha => by
    cases ha with
    | head => exact ft_ind step x
    | tail _ ha => exact ft_indList step xs a ha
end

theorem eval_lit (V : ValueModel F) (ι : Nat → Nat → F) (t : FTy) (b : Nat) :
    eval V ι (.node (.lit t b) []) = V.lit t b := by
  rw [eval_node]; rfl

/-! ## The term lattice

Two facts about a term, decided on the term alone (never on a value): `isResT t x` says `x` is an
arithmetic op of type `t` or a regular literal, so its value satisfies `IsRes` in every value
model; `nnT t x` says `x` is built the way `NonNeg` is, so its value is never `-0`. Neither needs
a law. -/

/-- `x` is an arithmetic op of type `t` (`fadd`, `fsub`, `fmul`, `fdiv`, `rsqrt`, `fmuladd`,
    `simd_sum`), an `fptrunc` to `t`, or a regular literal of `t`. A raw input is not. -/
def isResT (t : FTy) : FT → Bool
  | .node (.bin _ t') [_, _] => t' == t
  | .node (.call (.rsqrt t')) [_] => t' == t
  | .node (.call (.fmuladd t')) [_, _, _] => t' == t
  | .node (.simdSum t' _) _ => t' == t
  | .node (.trunc _ t') [_] => t' == t
  | .node (.lit t' bits) [] => t' == t && litRegular t bits
  | _ => false

mutual
/-- `x` is `+0` or positive (or NaN), never `-0`: a non-negative literal, `fmuladd x x a`,
    `a + b` or `a * b` with `a`, `b` non-negative, or a `simd_sum` of non-negative lanes. -/
def nnT (t : FTy) : FT → Bool
  | .node (.lit t' bits) [] => t' == t && litNonNeg t bits
  | .node (.call (.fmuladd t')) [x, x', a] => t' == t && x == x' && nnT t a
  | .node (.bin .fadd t') [a, b] => t' == t && nnT t a && nnT t b
  | .node (.bin .fmul t') [a, b] => t' == t && nnT t a && nnT t b
  | .node (.simdSum t' _) xs => t' == t && nnTList t xs
  | _ => false

/-- Every term of the list is `nnT t`. -/
def nnTList (t : FTy) : List FT → Bool
  | [] => true
  | x :: xs => nnT t x && nnTList t xs
end

theorem isResT_sound (V : ValueModel F) (ι : Nat → Nat → F) {t : FTy} {x : FT}
    (h : isResT t x = true) : IsRes V t (eval V ι x) := by
  unfold isResT at h
  split at h
  next op t' a b =>
    rw [beq_iff_eq] at h; subst h
    rw [eval_node]; exact IsRes.bin op _ (eval V ι a) (eval V ι b)
  next t' a =>
    rw [beq_iff_eq] at h; subst h
    rw [eval_node]; exact IsRes.rsqrt _ (eval V ι a)
  next t' a b c =>
    rw [beq_iff_eq] at h; subst h
    rw [eval_node]; exact IsRes.fmuladd _ (eval V ι a) (eval V ι b) (eval V ι c)
  next t' act xs =>
    rw [beq_iff_eq] at h; subst h
    rw [eval_node]; exact IsRes.simdSum _ _
  next s t' a =>
    rw [beq_iff_eq] at h; subst h
    rw [eval_node]; exact IsRes.trunc s _ (eval V ι a)
  next t' bits =>
    simp only [Bool.and_eq_true, beq_iff_eq] at h
    obtain ⟨rfl, hb⟩ := h
    rw [eval_lit]; exact IsRes.lit _ bits hb
  next => simp at h

theorem nnTList_all {t : FTy} : ∀ {xs : List FT}, nnTList t xs = true → ∀ y ∈ xs, nnT t y = true
  | [], _, y, hy => by simp at hy
  | x :: xs, h, y, hy => by
    simp only [nnTList, Bool.and_eq_true] at h
    cases hy with
    | head => exact h.1
    | tail _ hy => exact nnTList_all h.2 y hy

/-- Every lane value of a rebuilt collective is one of the active arguments. -/
theorem mem_of_rebuild {α : Type} {v : α} :
    ∀ {act : List Bool} {ys : List α}, some v ∈ rebuild act ys → v ∈ ys
  | [], _, h => by simp [rebuild] at h
  | true :: bs, y :: ys, h => by
    simp only [rebuild] at h
    cases h with
    | head => simp
    | tail _ h => exact List.mem_cons_of_mem _ (mem_of_rebuild h)
  | true :: bs, [], h => by
    simp only [rebuild] at h
    cases h with
    | tail _ h => exact mem_of_rebuild h
  | false :: bs, ys, h => by
    simp only [rebuild] at h
    cases h with
    | tail _ h => exact mem_of_rebuild h

theorem nnT_sound (V : ValueModel F) (ι : Nat → Nat → F) (t : FTy) :
    ∀ x, nnT t x = true → NonNeg V t (eval V ι x) := by
  refine ft_ind (fun x ih h => ?_)
  unfold nnT at h
  split at h
  next t' bits =>
    simp only [Bool.and_eq_true, beq_iff_eq] at h
    obtain ⟨rfl, hb⟩ := h
    rw [eval_lit]; exact NonNeg.lit _ bits hb
  next t' y y' a =>
    simp only [Bool.and_eq_true, beq_iff_eq] at h
    obtain ⟨⟨rfl, rfl⟩, ha⟩ := h
    rw [eval_node]
    exact NonNeg.fmaSq _ (eval V ι y) (eval V ι a) (ih a (by simp [kids]) ha)
  next t' a b =>
    simp only [Bool.and_eq_true, beq_iff_eq] at h
    obtain ⟨⟨rfl, ha⟩, hb⟩ := h
    rw [eval_node]
    exact NonNeg.add _ _ _ (ih a (by simp [kids]) ha) (ih b (by simp [kids]) hb)
  next t' a b =>
    simp only [Bool.and_eq_true, beq_iff_eq] at h
    obtain ⟨⟨rfl, ha⟩, hb⟩ := h
    rw [eval_node]
    exact NonNeg.mul _ _ _ (ih a (by simp [kids]) ha) (ih b (by simp [kids]) hb)
  next t' act xs =>
    simp only [Bool.and_eq_true, beq_iff_eq] at h
    obtain ⟨rfl, hxs⟩ := h
    rw [eval_node]
    refine NonNeg.simdSum _ _ (fun v hv => ?_)
    obtain ⟨y, hy, rfl⟩ := List.mem_map.mp (mem_of_rebuild hv)
    exact ih y hy (nnTList_all hxs y hy)
  next => simp at h

/-- Every `nnT` term is `isResT` (each `NonNeg` form is an op or a regular literal). So R2 and R3
    check `nnT` alone, and `rewrite_sound` gets the `IsRes` hypothesis of their law fields from
    this lemma. -/
theorem nnT_isResT {t : FTy} {x : FT} (h : nnT t x = true) : isResT t x = true := by
  unfold nnT at h
  split at h <;> simp_all [isResT, litNonNeg]

/-! ## The rewrite rules

`norm` normalises the arguments first, then tries the rules once at the node, on the normalised
arguments. Each rule's side condition is one `Bool`, decided on terms by the lattice above. -/

/-- The literal `+0` of `t`. -/
def zeroT (t : FTy) : FT := .node (.lit t 0) []

/-- The literal `1.0` of `t`. -/
def oneT (t : FTy) : FT := .node (.lit t (oneBits t)) []

/-- R1 (L1), `x * 1.0 → x` and `1.0 * x → x`: `x` is an op result or a regular literal. -/
def r1Cond (t : FTy) (x : FT) : Bool :=
  isResT t x

/-- R1: the other operand of `fmul`, when one operand is `1.0` and the other meets `r1Cond`. -/
def r1Pick (t : FTy) (x y : FT) : Option FT :=
  if y == oneT t && r1Cond t x then some x        -- x * 1.0
  else if x == oneT t && r1Cond t y then some y   -- 1.0 * y (the mirrored order)
  else none

/-- R2 (L2), `fmuladd(+0, +0, a) → a`: `a` is never `-0` (and so, by `nnT_isResT`, an op result
    or a regular literal). -/
def r2Cond (t : FTy) (a : FT) : Bool :=
  nnT t a

/-- R3 (L4 with L3), `simd_sum [.., +0, a, +0, ..] → a`. `a` is the first argument that is not
    the literal `+0` and `rest` the other such arguments. -/
def r3Cond (t : FTy) (act : List Bool) (xs : List FT) (a : FT) (rest : List FT) : Bool :=
  rest.isEmpty &&                  -- exactly one argument is not `+0`
  xs.length == act.count true &&   -- every argument is an active lane
  nnT t a                          -- `a` is never `-0` (and an op result, `nnT_isResT`)

/-- R3: the lane value `simd_sum` reduces to, when its side condition holds. -/
def r3Pick (t : FTy) (act : List Bool) (xs : List FT) : Option FT :=
  match xs.filter (· != zeroT t) with
  | a :: rest => if r3Cond t act xs a rest then some a else none
  | [] => none

/-- R4 (L5), `simd_broadcast_k → lane k`: the term of lane `k`, when lane `k` is active. -/
def r4Lane (act : List Bool) (xs : List FT) (k : Nat) : Option FT :=
  match (rebuild act xs)[k]? with
  | some (some u) => some u
  | _ => none

/-- The rules at one node: the term the node rewrites to, if a rule fires. -/
def rewrite : Head → List FT → Option FT
  | .bin .fmul t, [x, y] => r1Pick t x y
  | .call (.fmuladd t), [z, z', a] =>
    if z == zeroT t && z' == zeroT t && r2Cond t a then some a else none
  | .simdSum t act, xs => r3Pick t act xs
  | .simdBroadcast _ k act, xs => r4Lane act xs k
  | _, _ => none

/-- A node after the rules: the rewritten term, or the node itself. -/
def step (hd : Head) (args : List FT) : FT :=
  match rewrite hd args with
  | some u => u
  | none => .node hd args

mutual
/-- Bottom-up normalisation: the arguments first, then the rules at the node once. -/
def norm : FT → FT
  | .node hd args => step hd (normList args)

def normList : List FT → List FT
  | [] => []
  | x :: xs => norm x :: normList xs
end

theorem normList_eq : ∀ xs, normList xs = xs.map norm
  | [] => by simp [normList]
  | x :: xs => by simp [normList, normList_eq xs]

theorem norm_node (hd : Head) (args : List FT) : norm (.node hd args) = step hd (args.map norm) := by
  rw [norm, normList_eq]

/-! ## Which rules fire (report only)

The claim report names the rules a lawful case needed. `normTrace` runs `norm`'s traversal and
records the rule of each node where `rewrite` (the one definition of the rules) fires; the rule
follows from the node's head, since each rule has its own head. It is not part of the check;
`normTrace_fst` shows its term is `norm`'s. -/

/-- The four rewrite rules, for the report. -/
inductive Rule where
  | r1 | r2 | r3 | r4
  deriving DecidableEq, Repr

def Rule.name : Rule → String
  | .r1 => "R1"
  | .r2 => "R2"
  | .r3 => "R3"
  | .r4 => "R4"

/-- The rule a rewrite at a node with this head is (`rewrite` fires only at these heads). -/
def ruleOf : Head → Option Rule
  | .bin .fmul _ => some .r1
  | .call (.fmuladd _) => some .r2
  | .simdSum .. => some .r3
  | .simdBroadcast .. => some .r4
  | _ => none

/-- `rs` with the rules of `more` it lacks added, in rule order. -/
def Rule.union (rs more : List Rule) : List Rule :=
  [Rule.r1, .r2, .r3, .r4].filter fun r => rs.contains r || more.contains r

mutual
/-- `norm t` and the rules that fired in it. -/
def normTrace : FT → FT × List Rule
  | .node hd args =>
    let r := normTraceList args
    match rewrite hd r.1 with
    | some u => (u, Rule.union r.2 (ruleOf hd).toList)
    | none => (.node hd r.1, r.2)

def normTraceList : List FT → List FT × List Rule
  | [] => ([], [])
  | x :: xs =>
    let a := normTrace x
    let b := normTraceList xs
    (a.1 :: b.1, Rule.union a.2 b.2)
end

mutual
theorem normTrace_fst : ∀ t, (normTrace t).1 = norm t
  | .node hd args => by
    have h := normTraceList_fst args
    simp only [normTrace, norm, h]
    unfold step
    split <;> rfl

theorem normTraceList_fst : ∀ xs, (normTraceList xs).1 = normList xs
  | [] => rfl
  | x :: xs => by
    simp only [normTraceList, normList, normTrace_fst x, normTraceList_fst xs]
end

/-! ## Soundness of the rules -/

theorem filter_eq_cons {α : Type} (p : α → Bool) : ∀ (xs : List α) {a : α} {rest : List α},
    xs.filter p = a :: rest →
      ∃ pre post, xs = pre ++ a :: post ∧ (∀ y ∈ pre, p y = false) ∧ post.filter p = rest
  | [], _, _, h => by simp at h
  | x :: xs, a, rest, h => by
    cases hx : p x
    · rw [List.filter_cons_of_neg (by simp [hx])] at h
      obtain ⟨pre, post, e, hpre, hpost⟩ := filter_eq_cons p xs h
      refine ⟨x :: pre, post, by simp [e], ?_, hpost⟩
      intro y hy
      cases hy with
      | head => exact hx
      | tail _ hy => exact hpre y hy
    · rw [List.filter_cons_of_pos hx] at h
      cases h
      exact ⟨[], xs, rfl, by simp, rfl⟩

theorem filter_eq_nil {α : Type} (p : α → Bool) :
    ∀ (xs : List α), xs.filter p = [] → ∀ y ∈ xs, p y = false
  | [], _, y, hy => by simp at hy
  | x :: xs, h, y, hy => by
    cases hx : p x
    · rw [List.filter_cons_of_neg (by simp [hx])] at h
      cases hy with
      | head => exact hx
      | tail _ hy => exact filter_eq_nil p xs h y hy
    · rw [List.filter_cons_of_pos hx] at h
      cases h

theorem rebuild_map_args {α β : Type} (g : α → β) :
    ∀ (act : List Bool) (xs : List α), rebuild act (xs.map g) = (rebuild act xs).map (Option.map g)
  | [], _ => rfl
  | true :: bs, x :: xs => by simp [rebuild, rebuild_map_args g bs xs]
  | true :: bs, [] => by simpa [rebuild] using rebuild_map_args g bs []
  | false :: bs, xs => by simp [rebuild, rebuild_map_args g bs xs]

/-- Rebuilt lanes from arguments that all equal `z` are inactive or hold `z`. -/
theorem rebuild_all {α : Type} (z : α) : ∀ (act : List Bool) (xs : List α), (∀ y ∈ xs, y = z) →
    ∀ j, j < (rebuild act xs).length →
      (rebuild act xs)[j]? = some none ∨ (rebuild act xs)[j]? = some (some z)
  | [], _, _, j, hj => by simp [rebuild] at hj
  | true :: bs, x :: xs, h, 0, _ => by simp [rebuild, h x (by simp)]
  | true :: bs, x :: xs, h, j + 1, hj => by
    simp only [rebuild, List.length_cons, List.getElem?_cons_succ] at hj ⊢
    exact rebuild_all z bs xs (fun y hy => h y (by simp [hy])) j (by omega)
  | true :: bs, [], _, 0, _ => by simp [rebuild]
  | true :: bs, [], h, j + 1, hj => by
    simp only [rebuild, List.length_cons, List.getElem?_cons_succ] at hj ⊢
    exact rebuild_all z bs [] h j (by omega)
  | false :: bs, _, _, 0, _ => by simp [rebuild]
  | false :: bs, xs, h, j + 1, hj => by
    simp only [rebuild, List.length_cons, List.getElem?_cons_succ] at hj ⊢
    exact rebuild_all z bs xs h j (by omega)

/-- Arguments `pre ++ a :: post`, with every other argument `z` and every argument an active lane:
    the rebuilt lanes hold `a` at one lane `i` and are inactive or `z` everywhere else. -/
theorem rebuild_only {α : Type} (z a : α) : ∀ (act : List Bool) (pre post : List α),
    (∀ y ∈ pre, y = z) → (∀ y ∈ post, y = z) → (pre ++ a :: post).length ≤ act.count true →
    ∃ i, (rebuild act (pre ++ a :: post))[i]? = some (some a) ∧
      ∀ j, j < (rebuild act (pre ++ a :: post)).length → j ≠ i →
        (rebuild act (pre ++ a :: post))[j]? = some none ∨
          (rebuild act (pre ++ a :: post))[j]? = some (some z)
  | [], pre, post, _, _, hl => by simp at hl <;> omega
  | false :: bs, pre, post, hpre, hpost, hl => by
    obtain ⟨i, hi, hj⟩ := rebuild_only z a bs pre post hpre hpost (by simpa using hl)
    refine ⟨i + 1, by simpa [rebuild] using hi, ?_⟩
    intro j hjl hji
    cases j with
    | zero => simp [rebuild]
    | succ j =>
      simp only [rebuild, List.length_cons, List.getElem?_cons_succ] at hjl ⊢
      exact hj j (by omega) (by omega)
  | true :: bs, [], post, _, hpost, _ => by
    refine ⟨0, by simp [rebuild], ?_⟩
    intro j hjl hji
    cases j with
    | zero => exact absurd rfl hji
    | succ j =>
      simp only [List.nil_append, rebuild, List.length_cons, List.getElem?_cons_succ] at hjl ⊢
      exact rebuild_all z bs post hpost j (by omega)
  | true :: bs, p :: pre, post, hpre, hpost, hl => by
    obtain ⟨i, hi, hj⟩ := rebuild_only z a bs pre post (fun y hy => hpre y (by simp [hy])) hpost
      (by simp at hl ⊢ <;> omega)
    refine ⟨i + 1, by simpa [rebuild] using hi, ?_⟩
    intro j hjl hji
    cases j with
    | zero => simp [rebuild, hpre p (by simp)]
    | succ j =>
      simp only [List.cons_append, rebuild, List.length_cons, List.getElem?_cons_succ] at hjl ⊢
      exact hj j (by omega) (by omega)

/-- Each rule's result evaluates like the redex, in every lawful model. -/
theorem rewrite_sound (V : LawfulModel F) (ι : Nat → Nat → F) {hd : Head} {args : List FT}
    {u : FT} (h : rewrite hd args = some u) :
    eval V.toValueModel ι u = eval V.toValueModel ι (.node hd args) := by
  unfold rewrite at h
  split at h
  next t x y =>
    -- R1 by L1, in either operand order
    unfold r1Pick at h
    split at h
    next hc =>
      -- x * 1.0
      simp only [r1Cond, Bool.and_eq_true, beq_iff_eq] at hc
      obtain ⟨rfl, hx⟩ := hc
      have e := Option.some.inj h; subst e
      have law := V.mul_one t _ (isResT_sound V.toValueModel ι hx)
      unfold LawMulOne at law
      rw [eval_node]; simp only [List.map_cons, List.map_nil, oneT, eval_lit]
      exact law.1.symm
    next =>
      split at h
      next hc =>
        -- 1.0 * y
        simp only [r1Cond, Bool.and_eq_true, beq_iff_eq] at hc
        obtain ⟨rfl, hy⟩ := hc
        have e := Option.some.inj h; subst e
        have law := V.mul_one t _ (isResT_sound V.toValueModel ι hy)
        unfold LawMulOne at law
        rw [eval_node]; simp only [List.map_cons, List.map_nil, oneT, eval_lit]
        exact law.2.symm
      next => cases h
  next t z z' a =>
    -- R2 by L2
    split at h
    next hc =>
      simp only [r2Cond, Bool.and_eq_true, beq_iff_eq] at hc
      obtain ⟨⟨rfl, rfl⟩, hn⟩ := hc
      have e := Option.some.inj h; subst e
      -- L2 needs `IsRes a`: from `nnT a` by `nnT_isResT`.
      have law := V.fma_zero t _ (isResT_sound V.toValueModel ι (nnT_isResT hn))
        (nnT_sound V.toValueModel ι t a hn)
      unfold LawFmaZero at law
      rw [eval_node]; simp only [List.map_cons, List.map_nil, zeroT, eval_lit]
      exact law.symm
    next => cases h
  next _ t act =>
    -- R3 by L4 (with L3)
    unfold r3Pick at h
    split at h
    next a rest hf =>
      split at h
      next hc =>
        simp only [r3Cond, Bool.and_eq_true, beq_iff_eq, List.isEmpty_iff] at hc
        obtain ⟨⟨rfl, hlen⟩, hn⟩ := hc
        have e := Option.some.inj h; subst e
        obtain ⟨pre, post, rfl, hpre, hpost⟩ := filter_eq_cons _ args hf
        have hz : ∀ y, (y != zeroT t) = false → eval V.toValueModel ι y = V.toValueModel.lit t 0 := by
          intro y hy
          simp only [bne_eq_false_iff_eq] at hy
          rw [hy, zeroT, eval_lit]
        obtain ⟨i, hi, hj⟩ := rebuild_only (V.toValueModel.lit t 0) (eval V.toValueModel ι a) act
          (pre.map (eval V.toValueModel ι)) (post.map (eval V.toValueModel ι))
          (fun v hv => by
            obtain ⟨y, hy, rfl⟩ := List.mem_map.mp hv
            exact hz y (hpre y hy))
          (fun v hv => by
            obtain ⟨y, hy, rfl⟩ := List.mem_map.mp hv
            exact hz y (filter_eq_nil _ post hpost y hy))
          (by simp only [List.length_append, List.length_map, List.length_cons] at hlen ⊢; omega)
        -- L4 needs `IsRes a`: from `nnT a` by `nnT_isResT`.
        have law := V.simd_sum_one t _ i _ ⟨hi, hj⟩ (isResT_sound V.toValueModel ι (nnT_isResT hn))
          (nnT_sound V.toValueModel ι t a hn)
        unfold LawSimdSumOne at law
        rw [eval_node, List.map_append, List.map_cons]
        exact law.symm
      next => cases h
    next => cases h
  next _ t k act =>
    -- R4 by L5
    unfold r4Lane at h
    split at h
    next u' hu =>
      have e := Option.some.inj h; subst e
      have law := V.broadcast t (rebuild act (args.map (eval V.toValueModel ι))) k
        (eval V.toValueModel ι u') (by simp [rebuild_map_args, hu])
      unfold LawBroadcast at law
      rw [eval_node]
      exact law.symm
    next => cases h
  next => cases h

theorem step_sound (V : LawfulModel F) (ι : Nat → Nat → F) (hd : Head) (args : List FT) :
    eval V.toValueModel ι (step hd args) = eval V.toValueModel ι (.node hd args) := by
  unfold step
  split
  next u hu => exact rewrite_sound V ι hu
  next => rfl

/-- Normalising preserves the value in every lawful model. -/
theorem norm_sound (V : LawfulModel F) (ι : Nat → Nat → F) (t : FT) :
    eval V.toValueModel ι (norm t) = eval V.toValueModel ι t := by
  refine ft_ind (P := fun t => eval V.toValueModel ι (norm t) = eval V.toValueModel ι t)
    (fun x ih => ?_) t
  cases x with
  | node hd args =>
    rw [norm_node, step_sound, eval_node, eval_node, List.map_map]
    congr 1
    apply List.map_congr_left
    intro a ha
    exact ih a ha

/-! ## The lawful check -/

/-- The buffers with `norm` applied to every term in them. -/
def normBuffers (bs : List (List (Cell FT))) : List (List (Cell FT)) :=
  bs.map (List.map (Cell.map norm))

theorem normBuffers_eval (V : LawfulModel F) (ι : Nat → Nat → F) (bs : List (List (Cell FT))) :
    (normBuffers bs).map (List.map (Cell.map (eval V.toValueModel ι))) =
      bs.map (List.map (Cell.map (eval V.toValueModel ι))) := by
  have hf : (eval V.toValueModel ι ∘ norm) = eval V.toValueModel ι := funext (norm_sound V ι)
  unfold normBuffers
  rw [List.map_map]
  apply List.map_congr_left
  intro b _
  rw [Function.comp_apply, List.map_map]
  apply List.map_congr_left
  intro c _
  rw [Function.comp_apply, Cell.map_comp', hf]

/-! ## `normBuffers` with a memo table

The cells of a buffer share large subterms (every output element of a norm kernel holds the
same `rsqrt` of the same reduction), and `norm` on each cell would normalise them again for
every cell. `normBuffersM` threads a table of pairs `(t, norm t)` through all cells and looks up
the roots of the shared subterms (collectives and `rsqrt`) by term equality before normalising
them. `normBuffersM_eq` proves it equal to `normBuffers`, so it is the same check, faster. -/

/-- A memo table of `norm`. -/
abbrev Memo := List (FT × FT)

/-- Every entry of the table is a term and its `norm`. -/
def Memo.Ok (c : Memo) : Prop := ∀ e ∈ c, e.2 = norm e.1

/-- The nodes `normM` looks up and records: the roots of the subterms many cells share. -/
def memoHead : Head → Bool
  | .simdSum .. | .simdBroadcast .. | .call (.rsqrt _) => true
  | _ => false

/-- Term equality for the memo lookup: `decide (a = b)`, through core's `withPtrEqDecEq`, which
    answers `true` at once when `a` and `b` are the same object in memory (the cells of a buffer
    hold the same shared subterm) and otherwise decides `a = b` structurally. Its meaning is
    `a = b` (`termEq_iff`); only the time differs. -/
def termEq (a b : FT) : Bool := @decide (a = b) (withPtrEqDecEq a b (fun _ => inferInstance))

theorem termEq_iff {a b : FT} : termEq a b = true ↔ a = b := by
  unfold termEq
  generalize withPtrEqDecEq a b (fun _ => inferInstance) = d
  cases d with
  | isTrue h => exact ⟨fun _ => h, fun _ => rfl⟩
  | isFalse h => exact ⟨fun e => (by cases e), fun e => absurd e h⟩

mutual
/-- `norm` with the memo table `c`: the normal form and the table after. -/
def normM (c : Memo) : FT → FT × Memo
  | t@(.node hd args) =>
    if memoHead hd then
      match c.find? (fun e => termEq e.1 t) with
      | some e => (e.2, c)
      | none =>
        let r := normListM c args
        let v := step hd r.1
        (v, (t, v) :: r.2)
    else
      let r := normListM c args
      (step hd r.1, r.2)

def normListM (c : Memo) : List FT → List FT × Memo
  | [] => ([], c)
  | x :: xs =>
    let a := normM c x
    let b := normListM a.2 xs
    (a.1 :: b.1, b.2)
end

mutual
theorem normM_spec : ∀ (t : FT) (c : Memo), c.Ok → (normM c t).1 = norm t ∧ (normM c t).2.Ok
  | .node hd args, c, hc => by
    obtain ⟨h1, h2⟩ := normListM_spec args c hc
    unfold normM
    split
    · split
      · next e he =>
        have hp0 := List.find?_some he
        have hp := termEq_iff.mp hp0
        exact ⟨by rw [hc e (List.mem_of_find?_eq_some he), hp], hc⟩
      · refine ⟨by simp only [h1, norm], ?_⟩
        intro e he
        simp only [List.mem_cons] at he
        rcases he with rfl | he
        · simp only [h1, norm]
        · exact h2 e he
    · exact ⟨by simp only [h1, norm], h2⟩

theorem normListM_spec : ∀ (xs : List FT) (c : Memo), c.Ok →
    (normListM c xs).1 = normList xs ∧ (normListM c xs).2.Ok
  | [], c, hc => ⟨by simp [normListM, normList], hc⟩
  | x :: xs, c, hc => by
    obtain ⟨a1, a2⟩ := normM_spec x c hc
    obtain ⟨b1, b2⟩ := normListM_spec xs _ a2
    exact ⟨by simp only [normListM, normList, a1, b1], b2⟩
end

mutual
/-- `Val.map norm` with the memo table. -/
def valNormM (c : Memo) : Val FT → Val FT × Memo
  | .flt t x => let r := normM c x; (.flt t r.1, r.2)
  | .vec xs => let r := valsNormM c xs; (.vec r.1, r.2)
  | .int w v => (.int w v, c)
  | .ptr r o => (.ptr r o, c)
  | .poison => (.poison, c)

def valsNormM (c : Memo) : List (Val FT) → List (Val FT) × Memo
  | [] => ([], c)
  | v :: vs =>
    let a := valNormM c v
    let b := valsNormM a.2 vs
    (a.1 :: b.1, b.2)
end

mutual
theorem valNormM_spec : ∀ (v : Val FT) (c : Memo), c.Ok → (valNormM c v).1 = v.map norm ∧ (valNormM c v).2.Ok
  | .flt t x, c, hc => by
    obtain ⟨h1, h2⟩ := normM_spec x c hc
    exact ⟨by simp only [valNormM, h1, Val.map_flt], h2⟩
  | .vec xs, c, hc => by
    obtain ⟨h1, h2⟩ := valsNormM_spec xs c hc
    exact ⟨by simp only [valNormM, h1, Val.map_vec], h2⟩
  | .int w v, c, hc => ⟨by simp only [valNormM, Val.map_int], hc⟩
  | .ptr r o, c, hc => ⟨by simp only [valNormM, Val.map_ptr], hc⟩
  | .poison, c, hc => ⟨by simp only [valNormM, Val.map_poison], hc⟩

theorem valsNormM_spec : ∀ (vs : List (Val FT)) (c : Memo), c.Ok →
    (valsNormM c vs).1 = vs.map (Val.map norm) ∧ (valsNormM c vs).2.Ok
  | [], c, hc => ⟨by simp [valsNormM], hc⟩
  | v :: vs, c, hc => by
    obtain ⟨a1, a2⟩ := valNormM_spec v c hc
    obtain ⟨b1, b2⟩ := valsNormM_spec vs _ a2
    exact ⟨by simp only [valsNormM, List.map_cons, a1, b1], b2⟩
end

/-- `Cell.map norm` with the memo table. -/
def cellNormM (c : Memo) : Cell FT → Cell FT × Memo
  | .val t v => let r := valNormM c v; (.val t r.1, r.2)
  | .empty => (.empty, c)
  | .cont => (.cont, c)

theorem cellNormM_spec (x : Cell FT) (c : Memo) (hc : c.Ok) :
    (cellNormM c x).1 = x.map norm ∧ (cellNormM c x).2.Ok := by
  cases x with
  | val t v =>
    obtain ⟨h1, h2⟩ := valNormM_spec v c hc
    exact ⟨by simp only [cellNormM, h1, Cell.map_val], h2⟩
  | empty => exact ⟨by simp only [cellNormM, Cell.map_empty], hc⟩
  | cont => exact ⟨by simp only [cellNormM, Cell.map_cont], hc⟩

/-- A map that threads the memo table through a list. -/
def threadM {α β : Type} (f : Memo → α → β × Memo) (c : Memo) : List α → List β × Memo
  | [] => ([], c)
  | x :: xs =>
    let a := f c x
    let b := threadM f a.2 xs
    (a.1 :: b.1, b.2)

theorem threadM_spec {α β : Type} (f : Memo → α → β × Memo) (g : α → β)
    (hf : ∀ x c, c.Ok → (f c x).1 = g x ∧ (f c x).2.Ok) :
    ∀ (xs : List α) (c : Memo), c.Ok → (threadM f c xs).1 = xs.map g ∧ (threadM f c xs).2.Ok
  | [], c, hc => ⟨rfl, hc⟩
  | x :: xs, c, hc => by
    obtain ⟨a1, a2⟩ := hf x c hc
    obtain ⟨b1, b2⟩ := threadM_spec f g hf xs _ a2
    exact ⟨by simp only [threadM, List.map_cons, a1, b1], b2⟩

/-- `normBuffers`, with one memo table threaded through every cell. -/
def normBuffersM (bs : List (List (Cell FT))) : List (List (Cell FT)) :=
  (threadM (threadM cellNormM) [] bs).1

theorem normBuffersM_eq (bs : List (List (Cell FT))) : normBuffersM bs = normBuffers bs :=
  (threadM_spec (threadM cellNormM) (List.map (Cell.map norm))
    (fun xs c hc => threadM_spec cellNormM (Cell.map norm) (fun x c hc => cellNormM_spec x c hc) xs c hc)
    bs [] (fun _ h => by simp at h)).1

/-- Report only: a memo table of `normTrace`, entries `(t, norm t, rules fired in t)`. -/
abbrev TraceMemo := List (FT × FT × List Rule)

mutual
/-- Report only: `normTrace` with the memo table `normM` uses (same lookups, same heads). -/
def normTraceM (c : TraceMemo) : FT → (FT × List Rule) × TraceMemo
  | t@(.node hd args) =>
    let hit := if memoHead hd then c.find? (fun e => termEq e.1 t) else none
    match hit with
    | some e => ((e.2.1, e.2.2), c)
    | none =>
      let r := normTraceListM c args
      let out : FT × List Rule := match rewrite hd r.1.1 with
        | some u => (u, Rule.union r.1.2 (ruleOf hd).toList)
        | none => (.node hd r.1.1, r.1.2)
      (out, if memoHead hd then (t, out.1, out.2) :: r.2 else r.2)

def normTraceListM (c : TraceMemo) : List FT → (List FT × List Rule) × TraceMemo
  | [] => (([], []), c)
  | x :: xs =>
    let a := normTraceM c x
    let b := normTraceListM a.2 xs
    ((a.1.1 :: b.1.1, Rule.union a.1.2 b.1.2), b.2)
end

/-- Both free runs succeed and leave every writable buffer with equal cells after `norm` (the
    rewrite rules R1-R4) is applied to every term in them. The buffers are normalised by
    `normBuffersM`, which is `normBuffers` (`normBuffersM_eq`). -/
def check_law (f g : Func) (lf lg : Launch FT) : Bool :=
  match runFree f lf, runFree g lg with
  | .ok m₁, .ok m₂ => decide (normBuffersM (writableBuffers m₁ lf) = normBuffersM (writableBuffers m₂ lg))
  | _, _ => false

/-- Every pair `check` proves, `check_law` proves: `norm` maps equal buffers to equal buffers. -/
theorem check_law_of_check (f g : Func) (lf lg : Launch FT) (hc : check f g lf lg = true) :
    check_law f g lf lg = true := by
  unfold check at hc
  unfold check_law
  cases h1 : runFree f lf with
  | error e => simp [h1] at hc
  | ok m₁ =>
    cases h2 : runFree g lg with
    | error e => simp [h1, h2] at hc
    | ok m₂ =>
      simp only [h1, h2, decide_eq_true_eq] at hc
      simp only [decide_eq_true_eq, normBuffersM_eq]
      rw [hc]

theorem check_sound_lawful (f g : Func) (lf lg : Launch FT) (hc : check_law f g lf lg = true) :
    LawfulPairEquivClaim f g lf lg := by
  intro F V ι
  unfold check_law at hc
  cases h1 : runFree f lf with
  | error e => simp [h1] at hc
  | ok m₁ =>
    cases h2 : runFree g lg with
    | error e => simp [h1, h2] at hc
    | ok m₂ =>
      simp only [h1, h2, decide_eq_true_eq, normBuffersM_eq] at hc
      refine ⟨Mem.map (eval V.toValueModel ι) m₁, Mem.map (eval V.toValueModel ι) m₂,
        run_eval _ ι f _ h1, run_eval _ ι g _ h2, ?_⟩
      rw [writableBuffers_map, writableBuffers_map,
        ← normBuffers_eval V ι (writableBuffers m₁ lf), ← normBuffers_eval V ι (writableBuffers m₂ lg),
        hc]

end Llvmlean.Lawful
