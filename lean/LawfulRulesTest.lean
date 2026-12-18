import LawfulTest

/-! Tests of the rewrite rules of `check_law` (`Llvmlean.Lawful.norm`).

For each rule: a term where it fires, and a term for each side condition where that condition is
false, so the rule must not fire. Then a differential check of `norm_sound` in the reference model
with flush-to-zero (`LawfulTest.RV`): every term evaluates to the same bits before and after
`norm`, for inputs drawn from the edge and random bit patterns of `LawfulTest.inputs`. -/

open Llvmlean Llvmlean.Equiv Llvmlean.Lawful

namespace LawfulRulesTest

def inp (i : Nat) : FT := FT.input 0 i
def lit (b : Nat) : FT := .node (.lit .f32 b) []
def zero : FT := zeroT .f32
def negZero : FT := lit 0x80000000
def one : FT := oneT .f32
def add (a b : FT) : FT := .node (.bin .fadd .f32) [a, b]
def mul (a b : FT) : FT := .node (.bin .fmul .f32) [a, b]
def sub (a b : FT) : FT := .node (.bin .fsub .f32) [a, b]
def fma (a b c : FT) : FT := .node (.call (.fmuladd .f32)) [a, b, c]
def rsqrt (a : FT) : FT := .node (.call (.rsqrt .f32)) [a]
def ssum (act : List Bool) (xs : List FT) : FT := .node (.simdSum .f32 act) xs
def bcast (k : Nat) (act : List Bool) (xs : List FT) : FT := .node (.simdBroadcast .f32 k act) xs

def oneB : FT := oneT .bf16
def mulB (a b : FT) : FT := .node (.bin .fmul .bf16) [a, b]
/-- `fptrunc` f32 to bf16, and `fpext` bf16 to f32. -/
def toB (a : FT) : FT := .node (.trunc .f32 .bf16) [a]
def extB (a : FT) : FT := .node (.ext .bf16 .f32) [a]

/-- `x * x + 0`: an op result that is never `-0`. -/
def sq (i : Nat) : FT := fma (inp i) (inp i) zero
/-- `x0 + x1`: an op result of either sign. -/
def res : FT := add (inp 0) (inp 1)
/-- Lanes 0, 2 and 3 active. -/
def act4 : List Bool := [true, false, true, true]

/-- No rule fires anywhere in `t`. -/
def stays (t : FT) : Bool := norm t == t

/-! ## Where each rule fires -/

-- R1: an op result times 1.0, in both operand orders.
#guard norm (mul res one) = res
#guard norm (mul one res) = res
-- R1 in bf16 on an fptrunc result (cause (c): MLX multiplies by w = 1.0), in both orders. The
-- truncated value may be a raw input: the device flushes a subnormal fptrunc result.
#guard norm (mulB oneB (toB res)) = toB res
#guard norm (mulB (toB res) oneB) = toB res
#guard norm (mulB oneB (toB (inp 0))) = toB (inp 0)
-- R2: fmuladd(+0, +0, a) with a non-negative op result.
#guard norm (fma zero zero (sq 0)) = sq 0
-- R3: one lane holds a non-negative op result, the other active lanes +0.
#guard norm (ssum act4 [zero, sq 0, zero]) = sq 0
-- R4: lane 2 is the second active lane of act4, so it holds the second argument.
#guard norm (bcast 2 act4 [inp 0, inp 1, inp 2]) = inp 1

/-- R4 over lanes of R3 over lanes of R2 (the cause-(a) and cause-(b) shapes together). -/
def lane (i : Nat) : FT := rsqrt (ssum act4 [zero, fma zero zero (sq i), zero])
def nested : FT := bcast 0 [true, true] [lane 0, lane 1]

#guard norm (lane 0) = rsqrt (sq 0)
#guard norm nested = rsqrt (sq 0)
-- R1 over the rewritten broadcast: rsqrt is an op result.
#guard norm (mul nested one) = rsqrt (sq 0)
#guard norm (mul one nested) = rsqrt (sq 0)

/-! ## Where a side condition is false -/

-- R1: x is a raw input (it may be subnormal, and FTZ flushes x * 1.0), in each operand order.
#guard stays (mul (inp 0) one)
#guard stays (mul one (inp 0))
-- R1: fpext is not an op result (only fptrunc joined): ext of a raw input keeps a subnormal.
#guard stays (mul one (extB (inp 0)))
-- R1 is only about 1.0: no other product is reordered.
#guard stays (mul res (sq 0))
-- R2: a is the -0 literal (+0 + -0 = +0).
#guard stays (fma zero zero negZero)
-- R2: a is a raw input.
#guard stays (fma zero zero (inp 0))
-- R2: a is an op result of either sign.
#guard stays (fma zero zero res)
-- R2: a difference of non-negative accumulators can be negative, so it is not nnT.
#guard stays (fma zero zero (sub (sq 0) (sq 1)))
-- R3: two lanes are not +0.
#guard stays (ssum act4 [sq 1, sq 0, zero])
-- R3: a -0 lane is not +0.
#guard stays (ssum act4 [negZero, sq 0, zero])
-- R3: the lane is a raw input.
#guard stays (ssum act4 [zero, inp 0, zero])
-- R3: the lane is an op result of either sign.
#guard stays (ssum act4 [zero, res, zero])
-- R3: the lane is a difference of non-negative accumulators.
#guard stays (ssum act4 [zero, sub (sq 0) (sq 1), zero])
-- R3: a computed zero (+0 * x) is not the literal +0, so two lanes are not +0.
#guard stays (ssum act4 [mul zero (sq 1), sq 0, zero])
-- R3: more arguments than active lanes: sq 0 is not a lane of the sum.
#guard stays (ssum [true] [zero, sq 0])
-- R4: lane 1 is inactive in act4.
#guard stays (bcast 1 act4 [inp 0, inp 1, inp 2])
-- R4: lane 5 does not exist.
#guard stays (bcast 5 act4 [inp 0, inp 1, inp 2])

/-! ## `norm_sound` in the reference model -/

def fires : List FT :=
  [mul res one, mul one res, mulB oneB (toB res), mulB (toB res) oneB, mulB oneB (toB (inp 0)),
    fma zero zero (sq 0), ssum act4 [zero, sq 0, zero],
    bcast 2 act4 [inp 0, inp 1, inp 2], lane 0, nested, mul nested one, mul one nested]

def staysTerms : List FT :=
  [mul (inp 0) one, mul one (inp 0), mul one (extB (inp 0)), mul res (sq 0), fma zero zero negZero, fma zero zero (inp 0), fma zero zero res,
    fma zero zero (sub (sq 0) (sq 1)),
    ssum act4 [sq 1, sq 0, zero], ssum act4 [negZero, sq 0, zero], ssum act4 [zero, inp 0, zero],
    ssum act4 [zero, res, zero], ssum act4 [zero, sub (sq 0) (sq 1), zero],
    ssum act4 [mul zero (sq 1), sq 0, zero], ssum [true] [zero, sq 0],
    bcast 1 act4 [inp 0, inp 1, inp 2],
    bcast 5 act4 [inp 0, inp 1, inp 2]]

def vals : List Nat := LawfulTest.inputs .f32

/-- Input `(b, i)` of assignment `s`: every input value appears at every input index. -/
def env (s : Nat) : Nat → Nat → Nat := fun b i => vals.getD ((s + 7 * b + 13 * i) % vals.length) 0

def sameValue (t : FT) (s : Nat) : Bool :=
  eval LawfulTest.RV (env s) (norm t) == eval LawfulTest.RV (env s) t

#guard (fires ++ staysTerms).all fun t => (List.range vals.length).all (sameValue t)

#eval IO.println s!"rewrite rules: {fires.length} firing and {staysTerms.length} blocked terms, each checked on {vals.length} input assignments"

end LawfulRulesTest
