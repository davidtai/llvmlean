/-
  The expression trees of a launch binding export: `domain`, `preconditions`, `lsize_expr`,
  `tgid_bound`, `row_slice` and the scalar values. Quicksilver's binding generator owns the
  grammar and exports the parse trees; llvmlean reads the trees into this closed type and
  evaluates them. There is no parser of binding text here.

  The node set is closed: `num`, `var` (an ident path joined with `.`), `neg`, `binop`
  (`BinOp`: + - * / %), `call` (`Fn`: min, max, ceil), `cmp` (`CmpOp`: == != < <= > >=), `and`,
  `disjoint`. The operators are closed types too, so an unknown node or operator is not a value
  of `Ex`. Values are exact rationals, so `ceil(p.H / 128)` means what it says.
-/
import Lean.Data.Json
import Std.Data.TreeMap.Raw

namespace Llvmlean.Expr

open Lean (Json)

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

/-! ## Reading trees -/

def binops : List BinOp := [.add, .sub, .mul, .div, .mod]
def cmps : List CmpOp := [.eq, .ne, .lt, .le, .gt, .ge]
def calls : List Fn := [.min, .max, .ceil]

/-- The keys of a JSON object, or a failure. -/
def keysOf (j : Json) : Except String (List String) :=
  match j with
  | .obj kvs => pure (kvs.toList.map (·.1))
  | _ => throw s!"binding tree: a node is not an object: {j.compress}"

def strOf (what : String) (j : Json) : Except String String :=
  match j with
  | .str s => pure s
  | _ => throw s!"binding tree: {what} is not a string: {j.compress}"

def arrOf (what : String) (j : Json) : Except String (List Json) :=
  match j with
  | .arr xs => pure xs.toList
  | _ => throw s!"binding tree: {what} is not an array: {j.compress}"

/-- A path segment: a non-empty name without `.`. -/
def segment (j : Json) : Except String String := do
  let s ← strOf "ident segment" j
  if s.isEmpty || s.contains '.' then throw s!"binding tree: ident segment `{s}`" else pure s

/-- Reads one node and its subtrees. A node has exactly its kind's keys; its operator is one of
    its kind's; anything else fails. -/
partial def ofJson (j : Json) : Except String Ex := do
  let ks := (← keysOf j).mergeSort
  let get (k : String) : Except String Json := (j.getObjVal? k).mapError fun _ => s!"binding tree: no `{k}`"
  match ks with
  | ["num"] =>
    match (← get "num").getNat? with
    | .ok n => pure (.num n)
    | .error _ => throw s!"binding tree: num is not a natural number: {j.compress}"
  | ["ident"] =>
    let segs ← (← arrOf "ident" (← get "ident")).mapM segment
    if segs.isEmpty then throw "binding tree: empty ident" else pure (.var (".".intercalate segs))
  | ["neg"] => pure (.neg (← ofJson (← get "neg")))
  | ["binop", "l", "r"] =>
    let op ← strOf "binop" (← get "binop")
    let some o := binops.find? (·.text == op) | throw s!"binding tree: binop `{op}`"
    pure (.binop o (← ofJson (← get "l")) (← ofJson (← get "r")))
  | ["args", "call"] =>
    let f ← strOf "call" (← get "call")
    let some g := calls.find? (·.text == f) | throw s!"binding tree: call `{f}`"
    pure (.call g (← (← arrOf "args" (← get "args")).mapM ofJson))
  | ["cmp", "l", "r"] =>
    let op ← strOf "cmp" (← get "cmp")
    let some o := cmps.find? (·.text == op) | throw s!"binding tree: cmp `{op}`"
    pure (.cmp o (← ofJson (← get "l")) (← ofJson (← get "r")))
  | ["and"] => pure (.and (← (← arrOf "and" (← get "and")).mapM ofJson))
  | ["disjoint"] => pure (.disjoint (← (← arrOf "disjoint" (← get "disjoint")).mapM (strOf "disjoint name")))
  | _ => throw s!"binding tree: unknown node with keys {ks}: {j.compress}"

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
