/-
  The expression language of a launch binding's `domain`, `preconditions`, `lsize_expr`,
  `tgid_bound` and `row_slice` strings: integer literals, names (`p.H`, `tgid`, environment
  constants), `+ - * / %`, comparisons, `&&`, `||`, `!`, parentheses and the calls `min`, `max`,
  `ceil` and `disjoint`. Values are exact rationals, so `ceil(p.H / 128)` means what it says.
  A string outside this grammar does not parse, and the pair that uses it is UNSUPPORTED.

  The launch values themselves (buffers and scalars) use a smaller vocabulary; see `Binding`.
-/
namespace Llvmlean.Expr

inductive Ex where
  | num (n : Nat)
  | var (name : String)
  | neg (a : Ex)
  | not (a : Ex)
  | bin (op : String) (a b : Ex)
  | call (f : String) (args : List Ex)
  deriving Repr, BEq, Inhabited

/-! ## Lexer -/

inductive Tok where
  | num (n : Nat)
  | name (s : String)
  | op (s : String)
  deriving Repr, BEq, Inhabited

def isNameChar (c : Char) : Bool := c.isAlphanum || c == '_' || c == '.'

/-- Two-character operators first. -/
def ops : List String := ["<=", ">=", "==", "!=", "&&", "||", "<", ">", "+", "-", "*", "/", "%", "(", ")", ",", "!"]

partial def lex (s : String) : Except String (List Tok) :=
  let rec go (cs : List Char) (acc : Array Tok) : Except String (Array Tok) :=
    match cs with
    | [] => pure acc
    | c :: rest =>
      if c == ' ' then go rest acc
      else if c.isDigit then
        let ds := cs.takeWhile Char.isDigit
        let rest' := cs.dropWhile Char.isDigit
        if rest'.head?.any isNameChar then throw s!"bad number in `{s}`"
        else go rest' (acc.push (.num (String.ofList ds).toNat!))
      else if c.isAlpha || c == '_' then
        let n := cs.takeWhile isNameChar
        go (cs.dropWhile isNameChar) (acc.push (.name (String.ofList n)))
      else
        match ops.find? fun o => o.toList.isPrefixOf cs with
        | some o => go (cs.drop o.length) (acc.push (.op o))
        | none => throw s!"unexpected `{c}` in `{s}`"
  (go s.toList #[]).map (·.toList)

/-! ## Parser (precedence climbing) -/

/-- Binary operators by binding strength. -/
def prec : String → Option Nat
  | "||" => some 1
  | "&&" => some 2
  | "==" | "!=" => some 3
  | "<" | "<=" | ">" | ">=" => some 4
  | "+" | "-" => some 5
  | "*" | "/" | "%" => some 6
  | _ => none

mutual
partial def parseAtom : List Tok → Except String (Ex × List Tok)
  | .num n :: ts => pure (.num n, ts)
  | .op "(" :: ts => do
    let (e, ts) ← parseBin 0 ts
    match ts with
    | .op ")" :: ts => pure (e, ts)
    | _ => throw "expected `)`"
  | .op "-" :: ts => do
    let (e, ts) ← parseAtom ts
    pure (.neg e, ts)
  | .op "!" :: ts => do
    let (e, ts) ← parseAtom ts
    pure (.not e, ts)
  | .name f :: .op "(" :: ts => do
    let (args, ts) ← parseArgs ts []
    pure (.call f args, ts)
  | .name n :: ts => pure (.var n, ts)
  | t :: _ => throw s!"unexpected {repr t}"
  | [] => throw "unexpected end"

partial def parseArgs (ts : List Tok) (acc : List Ex) : Except String (List Ex × List Tok) := do
  let (e, ts) ← parseBin 0 ts
  match ts with
  | .op "," :: ts => parseArgs ts (acc ++ [e])
  | .op ")" :: ts => pure (acc ++ [e], ts)
  | _ => throw "expected `,` or `)`"

partial def parseBin (minPrec : Nat) (ts : List Tok) : Except String (Ex × List Tok) := do
  let (lhs, ts) ← parseAtom ts
  let rec loop (lhs : Ex) (ts : List Tok) : Except String (Ex × List Tok) :=
    match ts with
    | .op o :: rest =>
      match prec o with
      | some p =>
        if p < minPrec then pure (lhs, ts) else do
        let (rhs, rest) ← parseBin (p + 1) rest
        loop (.bin o lhs rhs) rest
      | none => pure (lhs, ts)
    | _ => pure (lhs, ts)
  loop lhs ts
end

/-- Parses a whole string; anything left over fails. -/
def parse (s : String) : Except String Ex := do
  let ts ← lex s
  let (e, rest) ← parseBin 0 ts
  unless rest.isEmpty do throw s!"trailing tokens in `{s}`"
  pure e

/-! ## Values -/

/-- An exact rational `num / den` (`den > 0`), or a truth value. -/
inductive V where
  | q (num : Int) (den : Nat)
  | b (v : Bool)
  deriving Repr, BEq, Inhabited

def V.int (n : Int) : V := .q n 1

private def cmpQ (op : String) (a : Int) (da : Nat) (b : Int) (db : Nat) : Bool :=
  let x := a * db
  let y := b * da
  match op with
  | "<" => x < y
  | "<=" => x ≤ y
  | ">" => x > y
  | ">=" => x ≥ y
  | "==" => x == y
  | _ => x != y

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
  | .not a => do
    match ← eval env dis a with
    | .b v => pure (.b !v)
    | .q .. => throw "`!` of a number"
  | .call "disjoint" args => do
    let names ← args.mapM fun
      | .var n => pure n
      | e => throw s!"disjoint of a non-name {repr e}"
    pure (.b (← dis names))
  | .call "ceil" [a] => do
    match ← eval env dis a with
    | .q x d => pure (.int (ceilDiv x d))
    | .b _ => throw "ceil of a truth value"
  | .call f [a, b] => do
    match f, ← eval env dis a, ← eval env dis b with
    | "min", .q x dx, .q y dy => pure (if x * dy ≤ y * dx then .q x dx else .q y dy)
    | "max", .q x dx, .q y dy => pure (if x * dy ≥ y * dx then .q x dx else .q y dy)
    | _, _, _ => throw s!"unsupported call {f}"
  | .call f _ => throw s!"unsupported call {f}"
  | .bin op a b => do
    let x ← eval env dis a
    let y ← eval env dis b
    match op, x, y with
    | "&&", .b u, .b v => pure (.b (u && v))
    | "||", .b u, .b v => pure (.b (u || v))
    | "+", .q a da, .q b db => pure (.q (a * db + b * da) (da * db))
    | "-", .q a da, .q b db => pure (.q (a * db - b * da) (da * db))
    | "*", .q a da, .q b db => pure (.q (a * b) (da * db))
    | "/", .q a da, .q b db =>
      if b == 0 then throw "division by zero"
      else if b > 0 then pure (.q (a * db) (da * b.toNat)) else pure (.q (-(a * db)) (da * (-b).toNat))
    | "%", .q a 1, .q b 1 => if b == 0 then throw "% by zero" else pure (.int (a % b))
    | "==", .b u, .b v => pure (.b (u == v))
    | "!=", .b u, .b v => pure (.b (u != v))
    | o, .q a da, .q b db =>
      if ["<", "<=", ">", ">=", "==", "!="].contains o then pure (.b (cmpQ o a da b db))
      else throw s!"operator {o} on these operands"
    | o, _, _ => throw s!"operator {o} on these operands"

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

/-- An expression as text (fully parenthesized). -/
partial def Ex.text : Ex → String
  | .num n => toString n
  | .var n => n
  | .neg a => "-" ++ a.text
  | .not a => "!" ++ a.text
  | .bin op a b => "(" ++ a.text ++ " " ++ op ++ " " ++ b.text ++ ")"
  | .call f args => f ++ "(" ++ ", ".intercalate (args.map Ex.text) ++ ")"

/-- The names an expression reads. -/
partial def names : Ex → List String
  | .num _ => []
  | .var n => [n]
  | .neg a | .not a => names a
  | .bin _ a b => names a ++ names b
  | .call _ args => args.flatMap names

/-- Integer literals an expression contains. -/
partial def literals : Ex → List Nat
  | .num n => [n]
  | .var _ => []
  | .neg a | .not a => literals a
  | .bin _ a b => literals a ++ literals b
  | .call _ args => args.flatMap literals

/-- Lean text of a Bool-valued (`bool = true`) or Nat-valued expression over shape fields, for a
    generated definition. `field` maps a name to its Lean text; `-` and `/` (whose Nat meaning
    differs from the rational one), calls and names it refuses fail. -/
partial def toLean (field : String → Except String String) : Ex → Except String String
  | .num n => pure s!"{n}"
  | .var n => field n
  | .not a => do pure s!"(!{← toLean field a})"
  | .bin op a b => do
    let x ← toLean field a
    let y ← toLean field b
    match op with
    | "&&" | "||" | "+" | "*" | "%" | "==" | "!=" => pure s!"({x} {op} {y})"
    | "<" | "<=" | ">" | ">=" => pure s!"(decide ({x} {op} {y}))"
    | _ => throw s!"operator {op} has no Lean rendering"
  | e => throw s!"no Lean rendering of {repr e}"

end Llvmlean.Expr
