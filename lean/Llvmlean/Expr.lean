/-
  The expression trees of a launch binding export: `domain`, `preconditions`, `lsize_expr`,
  `tgid_bound`, `row_slice` and the scalar values. Quicksilver's binding generator owns the
  grammar and exports the parse trees as values of this closed type (a Lean module, read by the
  compiler); llvmlean evaluates them. There is no parser of binding text or JSON here.

  The node set is closed: `num`, `var` (an ident path joined with `.`), `neg`, `binop`
  (`BinOp`: + - * / %), `call` (`Fn`: min, max, ceil), `cmp` (`CmpOp`: == != < <= > >=), `and`,
  `disjoint`. The operators are closed types too, so an unknown node or operator is not a value
  of `Ex`. Values are exact rationals, so `ceil(p.H / 128)` means what it says.
-/
namespace Llvmlean.Expr

/-- The arithmetic operators of a `binop` node. -/
inductive BinOp where
  | add
  | sub
  | mul
  | div
  | mod
  deriving DecidableEq, Repr, Inhabited

/-- The comparisons of a `cmp` node. -/
inductive CmpOp where
  | eq
  | ne
  | lt
  | le
  | gt
  | ge
  deriving DecidableEq, Repr, Inhabited

/-- The functions of a `call` node. -/
inductive Fn where
  | min
  | max
  | ceil
  deriving DecidableEq, Repr, Inhabited

def BinOp.text : BinOp → String
  | .add => "+" | .sub => "-" | .mul => "*" | .div => "/" | .mod => "%"

def CmpOp.text : CmpOp → String
  | .eq => "==" | .ne => "!=" | .lt => "<" | .le => "<=" | .gt => ">" | .ge => ">="

def Fn.text : Fn → String
  | .min => "min" | .max => "max" | .ceil => "ceil"

/-- The order comparisons (`<`, `<=`, `>`, `>=`). -/
def CmpOp.isOrder : CmpOp → Bool
  | .lt | .le | .gt | .ge => true
  | .eq | .ne => false

inductive Ex where
  | num (n : Nat)
  /-- An `ident` path, joined with `.` (`p.H`, `tgid`). -/
  | var (name : String)
  | neg (a : Ex)
  | binop (op : BinOp) (a b : Ex)
  | call (f : Fn) (args : List Ex)
  | cmp (op : CmpOp) (a b : Ex)
  | and (xs : List Ex)
  | disjoint (names : List String)
  deriving Repr, BEq, Inhabited

/-- A tree as text for messages (fully parenthesized). -/
partial def Ex.text : Ex → String
  | .num n => toString n
  | .var n => n
  | .neg a => "-" ++ a.text
  | .binop op a b => "(" ++ a.text ++ " " ++ op.text ++ " " ++ b.text ++ ")"
  | .cmp op a b => "(" ++ a.text ++ " " ++ op.text ++ " " ++ b.text ++ ")"
  | .call f args => f.text ++ "(" ++ ", ".intercalate (args.map Ex.text) ++ ")"
  | .and xs => "(" ++ " && ".intercalate (xs.map Ex.text) ++ ")"
  | .disjoint ns => "disjoint(" ++ ", ".intercalate ns ++ ")"

/-! ## Values -/

/-- An exact rational `num / den` (`den > 0`), or a truth value. -/
inductive V where
  | q (num : Int) (den : Nat)
  | b (v : Bool)
  deriving Repr, BEq, Inhabited

def V.int (n : Int) : V := .q n 1

private def cmpQ (op : CmpOp) (a : Int) (da : Nat) (b : Int) (db : Nat) : Bool :=
  let x := a * db
  let y := b * da
  match op with
  | .lt => x < y
  | .le => x ≤ y
  | .gt => x > y
  | .ge => x ≥ y
  | .eq => x == y
  | .ne => x != y

/-- `⌈a / d⌉` for `d > 0`. -/
def ceilDiv (a : Int) (d : Nat) : Int := -((-a) / (d : Int))

/-- What a name means at one launch: a number, or a failure naming it. -/
abbrev Env := String → Except String V

/-- What `disjoint(names)` means at one launch. -/
abbrev Disjoint := List String → Except String Bool

partial def eval (env : Env) (dis : Disjoint) : Ex → Except String V
  | .num n => pure (.int n)
  | .var n => env n
  | .neg a => do
    match ← eval env dis a with
    | .q x d => pure (.q (-x) d)
    | .b _ => throw "negation of a truth value"
  | .disjoint names => do pure (.b (← dis names))
  | .and xs => do
    let mut r := true
    for x in xs do
      match ← eval env dis x with
      | .b v => r := r && v
      | .q .. => throw "`and` of a number"
    pure (.b r)
  | .call .ceil [a] => do
    match ← eval env dis a with
    | .q x d => pure (.int (ceilDiv x d))
    | .b _ => throw "ceil of a truth value"
  | .call f [a, b] => do
    match f, ← eval env dis a, ← eval env dis b with
    | .min, .q x dx, .q y dy => pure (if x * dy ≤ y * dx then .q x dx else .q y dy)
    | .max, .q x dx, .q y dy => pure (if x * dy ≥ y * dx then .q x dx else .q y dy)
    | _, _, _ => throw s!"call {f.text} on these arguments"
  | .call f _ => throw s!"call {f.text} with this many arguments"
  | .binop op l r => do
    match op, ← eval env dis l, ← eval env dis r with
    | .add, .q a da, .q b db => pure (.q (a * db + b * da) (da * db))
    | .sub, .q a da, .q b db => pure (.q (a * db - b * da) (da * db))
    | .mul, .q a da, .q b db => pure (.q (a * b) (da * db))
    | .div, .q a da, .q b db =>
      if b == 0 then throw "division by zero"
      else if b > 0 then pure (.q (a * db) (da * b.toNat)) else pure (.q (-(a * db)) (da * (-b).toNat))
    -- A negative divisor is refused: Lean's `%` and the exporter's (Python's floor mod) agree
    -- for positive divisors only.
    | .mod, .q a 1, .q b 1 =>
      if b == 0 then throw s!"% by zero in {(Ex.binop op l r).text}"
      else if b < 0 then throw s!"% by a negative divisor in {(Ex.binop op l r).text}"
      else pure (.int (a % b))
    | o, _, _ => throw s!"binop {o.text} on these operands"
  | .cmp op a b => do
    match op, ← eval env dis a, ← eval env dis b with
    | .eq, .b u, .b v => pure (.b (u == v))
    | .ne, .b u, .b v => pure (.b (u != v))
    | o, .q a da, .q b db => pure (.b (cmpQ o a da b db))
    | o, _, _ => throw s!"cmp {o.text} on these operands"

/-- A truth value, or a failure. -/
def evalBool (env : Env) (dis : Disjoint) (e : Ex) : Except String Bool := do
  match ← eval env dis e with
  | .b v => pure v
  | .q .. => throw "expected a truth value"

/-- A natural number, or a failure. -/
def evalNat (env : Env) (dis : Disjoint) (e : Ex) : Except String Nat := do
  match ← eval env dis e with
  | .q x 1 => if x ≥ 0 then pure x.toNat else throw "negative value"
  | .q x d => if x ≥ 0 && x % d == 0 then pure (x / d).toNat else throw "non-integer value"
  | .b _ => throw "expected a number"

/-- The names a tree reads. -/
partial def names : Ex → List String
  | .num _ => []
  | .var n => [n]
  | .neg a => names a
  | .binop _ a b | .cmp _ a b => names a ++ names b
  | .call _ args | .and args => args.flatMap names
  | .disjoint ns => ns

/-- Integer literals a tree contains. -/
partial def literals : Ex → List Nat
  | .num n => [n]
  | .var _ | .disjoint _ => []
  | .neg a => literals a
  | .binop _ a b | .cmp _ a b => literals a ++ literals b
  | .call _ args | .and args => args.flatMap literals

/-- Lean text of a Bool-valued (`bool = true`) or Nat-valued tree over shape fields, for a
    generated definition. `field` maps a name to its Lean text; `-` and `/` (whose Nat meaning
    differs from the rational one), `neg`, calls, `disjoint` and names it refuses fail. -/
partial def toLean (field : String → Except String String) : Ex → Except String String
  | .num n => pure s!"{n}"
  | .var n => field n
  | .and xs => do
    let parts ← xs.mapM (toLean field)
    pure (if parts.isEmpty then "true" else "(" ++ " && ".intercalate parts ++ ")")
  | .binop op a b => do
    let x ← toLean field a
    let y ← toLean field b
    match op with
    | .add | .mul | .mod => pure s!"({x} {op.text} {y})"
    | _ => throw s!"binop {op.text} has no Lean rendering"
  | .cmp op a b => do
    let x ← toLean field a
    let y ← toLean field b
    match op with
    | .eq | .ne => pure s!"({x} {op.text} {y})"
    | _ => pure s!"(decide ({x} {op.text} {y}))"
  | e => throw s!"no Lean rendering of {e.text}"

end Llvmlean.Expr
