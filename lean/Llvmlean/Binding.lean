/-
  Reads a launch binding export (`pairs/<family>.parsed.json`, schema
  `quicksilver/homology-binding-parsed/v1`) with `Input.parseJson`, and resolves each entry
  against the extracted kernels' `!air.kernel` metadata (`Func.binds`, `argNames`, `argTypes`,
  `argFields`) into a launch plan for both kernels. Every launch value comes from the binding,
  the metadata or the shape. Nothing here names a kernel, an argument or a constant of RMSNorm.

  Launch values use a small vocabulary. A buffer is bound to a QS argument (`qs_param`) or to a
  `const_buffer`; a scalar is `p.<member>` (a member of a QS struct argument) or an integer
  literal. Anything else makes the entry UNSUPPORTED, naming the expression. `domain`,
  `preconditions`, `lsize_expr`, `tgid_bound` and `row_slice` are exported trees (`Expr`).
-/
import Lean.Data.Json
import Std.Data.TreeMap.Raw
import Llvmlean.Claim
import Llvmlean.Expr
import Llvmlean.Sha256
import Llvmlean.Input

namespace Llvmlean.Binding

open Lean (Json JsonNumber)
open Llvmlean.Expr (Ex)

/-- A kernel the extract step emitted: its Lean definition name and its `Func`. -/
structure Kernel where
  leanName : String
  func : Func

/-- A failure of the input that makes a pair UNSUPPORTED (the message names the construct). -/
def unsupported {α} (msg : String) : Except String α := throw s!"UNSUPPORTED: {msg}"

/-! ## JSON access -/

def field (j : Json) (k : String) : Except String Json :=
  match j.getObjVal? k with
  | .ok v => pure v
  | .error _ => unsupported s!"missing field `{k}`"

def str (j : Json) (k : String) : Except String String := do
  match (← field j k).getStr? with
  | .ok s => pure s
  | .error _ => unsupported s!"field `{k}` is not a string"

def optStr (j : Json) (k : String) : Except String (Option String) :=
  match j.getObjVal? k with
  | .ok .null => pure none
  | .ok (.str s) => pure (some s)
  | .ok _ => unsupported s!"field `{k}` is not a string or null"
  | .error _ => pure none

/-- The entries of a JSON object, in key order. -/
def entries (j : Json) : Except String (List (String × Json)) :=
  match j with
  | .obj kvs => pure kvs.toList
  | _ => unsupported "expected a JSON object"

def arr (j : Json) : Except String (List Json) :=
  match j with
  | .arr xs => pure xs.toList
  | _ => unsupported "expected a JSON array"

/-- An exported expression tree (`Expr.ofJson`). -/
def tree (what : String) (j : Json) : Except String Ex :=
  (Expr.ofJson j).mapError fun m => s!"{what}: {m}"

/-! ## The export's schema -/

/-- The schema of a binding export. -/
def exportSchema : String := "quicksilver/homology-binding-parsed/v1"

/-- An object with exactly the `required` keys and some of the `optional` ones. -/
def closed (what : String) (j : Json) (required : List String) (optional : List String := []) :
    Except String Unit := do
  let ks ← Expr.keysOf j
  for k in ks do
    unless required.contains k || optional.contains k do throw s!"binding export: unknown key `{k}` in {what}"
  for k in required do
    unless ks.contains k do throw s!"binding export: {what} has no `{k}`"

/-- The binding an export of `family` (`<family>.parsed.json`) must be made from. -/
def sourceOf (family : String) : String := s!"targets/bindings/{family}.json"

/-- The whole export has the schema's form: closed objects at every level and a closed tree at
    every expression; its `family` (the homology family) is a non-empty string, its
    `source_sha256` a sha256, and its `source` the binding of the file's family (`family`, from
    the file name). Any other form refuses the run. -/
def checkSchema (family : String) (j : Json) : Except String Unit := do
  closed "the export" j ["schema", "source", "source_sha256", "family", "bindings"]
  let schema ← str j "schema"
  unless schema == exportSchema do throw s!"binding export: schema `{schema}`, not `{exportSchema}`"
  let some hf := (j.getObjValAs? String "family").toOption | throw "binding export: `family` is not a string"
  if hf.isEmpty then throw "binding export: `family` is empty"
  let src ← str j "source"
  unless src == sourceOf family do
    throw s!"binding export: source `{src}` is not `{sourceOf family}`, the binding of the file's family `{family}`"
  let sha ← str j "source_sha256"
  unless sha.length == 64 && sha.all (fun c => c.isDigit || ('a' ≤ c && c ≤ 'f')) do
    throw s!"binding export: source_sha256 `{sha}` is not a sha256"
  for (key, e) in ← entries (← field j "bindings") do
    let w := s!"entry `{key}`"
    closed w e ["qs_kernel", "mlx_kernel", "mlx_host_name", "domain", "launch_grid", "builtins", "variants"]
    discard <| tree w (← field e "domain")
    let g ← field e "launch_grid"
    closed s!"{w} launch_grid" g ["threadgroup_dims", "lsize_expr", "tgid_bound"]
    discard <| tree w (← field g "lsize_expr")
    discard <| tree w (← field g "tgid_bound")
    for b in ← arr (← field e "builtins") do closed s!"{w} builtin" b ["role", "qs_param", "mlx_param"]
    for (vn, v) in ← entries (← field e "variants") do
      let wv := s!"{w} variant `{vn}`"
      closed wv v ["buffers", "scalars", "preconditions"]
      for (bn, b) in ← entries (← field v "buffers") do
        match b.getObjVal? "const_buffer" with
        | .ok cb =>
          closed s!"{wv} buffer `{bn}`" b ["const_buffer"] ["qs_unused_param"]
          closed s!"{wv} const_buffer `{bn}`" cb ["dtype", "len", "value"]
        | .error _ =>
          closed s!"{wv} buffer `{bn}`" b ["qs_param"] ["row_slice"]
          if let .ok rs := b.getObjVal? "row_slice" then discard <| tree wv rs
      for (_, s) in ← entries (← field v "scalars") do discard <| tree wv s
      for p in ← arr (← field v "preconditions") do discard <| tree wv p

/-! ## Types and literals -/

/-- The element type of a buffer argument, by its `air.arg_type_name` in the kernel's
    `!air.kernel` metadata (`Func.argTypes`). -/
def floatTy : String → Option FTy
  | "bfloat" => some .bf16
  | "float" => some .f32
  | _ => none

/-- The export's `const_buffer.dtype` names (Metal's type names) and their element types: the one
    table of dtype names. Any other dtype is UNSUPPORTED. -/
def dtypeTable : List (String × FTy) := [("bfloat16_t", .bf16), ("float", .f32)]

def dtypeTy (dtype : String) : Option FTy := dtypeTable.lookup dtype

/-- A scalar type by its AIR name: the type a load of it uses. -/
def scalarTy : String → Option Ty
  | "uint" | "int" => some (.int 32)
  | "float" => some .f32
  | "bfloat" => some .bf16
  | _ => none

/-- The bit pattern of a decimal JSON number in format `t`, if it is exactly representable as a
    normal number or zero. -/
def floatBits (t : FTy) (n : JsonNumber) : Option Nat :=
  let (p, bias, ebits) : Nat × Nat × Nat := match t with
    | .bf16 => (7, 127, 8)
    | .f32 => (23, 127, 8)
  let sign := if n.mantissa < 0 then 1 else 0
  let num := n.mantissa.natAbs
  let den := 10 ^ n.exponent
  if num == 0 then some 0 else
  -- v = num / den = q / 2^p * 2^k with 2^p ≤ q < 2^(p+1).
  let k : Int := if num ≥ den then (((List.range 1100).find? fun i => den * 2 ^ (i + 1) > num).getD 0 : Nat)
    else -((((List.range 1100).find? fun i => num * 2 ^ (i + 1) ≥ den).map (· + 1)).getD 0 : Nat)
  let (x, y) := if k ≥ 0 then (num * 2 ^ p, den * 2 ^ k.toNat) else (num * 2 ^ p * 2 ^ (-k).toNat, den)
  if x % y != 0 then none else
  let q := x / y
  let e := k + bias
  if q < 2 ^ p || q ≥ 2 ^ (p + 1) || e < 1 || e ≥ 2 ^ ebits - 1 then none else
  some ((sign * 2 ^ (p + ebits)) + e.toNat * 2 ^ p + (q - 2 ^ p))

/-! ## Plans -/

/-- A scalar value of a launch, symbolic in the shape. -/
inductive SVal where
  /-- A shape field, as a `uint`. -/
  | shape (field : String)
  /-- An integer literal, as a `uint`. -/
  | lit (n : Nat)
  /-- Symbolic float input `id` (index 0). -/
  | input (t : FTy) (id : Nat)
  deriving Repr, BEq, Inhabited

/-- How one launch slot is filled. -/
inductive Fill where
  /-- `rows * rowLen` float elements (shape fields), symbolic input `id`; the base is congruent to
      shape field `mis` (if any) modulo the launch alignment. -/
  | floats (space : Nat) (t : FTy) (count : List String) (id : Nat) (mis : Option String)
  /-- A constant buffer of `len` elements holding the literal `bits`. -/
  | lit (space : Nat) (t : FTy) (len bits : Nat)
  /-- A scalar or struct buffer of `size` bytes: (offset, type, value). -/
  | scalars (space size : Nat) (vals : List (Nat × Ty × SVal))
  deriving Repr, Inhabited

/-- The fills of one kernel's launch, by slot, and the binding name of each buffer slot. -/
structure LaunchPlan where
  fills : Array Fill
  /-- Binding buffer name (the MLX argument name) to slot. -/
  named : List (String × Nat)
  deriving Repr, Inhabited

/-- One binding entry and variant, resolved. -/
structure Variant where
  entry : String
  variant : String
  qs : Kernel
  mlx : Kernel
  domain : Ex
  /-- Preconditions over shape fields only: they choose the variant in the generated launch. -/
  select : List Ex
  /-- Every precondition, checked at every case. -/
  checks : List Ex
  lsizeExpr : Ex
  tgidBound : Ex
  qsPlan : LaunchPlan
  mlxPlan : LaunchPlan

/-- A binding entry that could not be resolved, with the reason. -/
structure Refused where
  entry : String
  variant : String
  qs : Kernel
  mlx : Kernel
  domain : Option Ex
  reason : String

/-- One family's resolved binding (one binding file). -/
structure Plan where
  /-- The op family: the binding file's name. -/
  family : String
  /-- The binding the export was made from, and its sha256, as the export records them. -/
  source : String
  sourceSha : String
  /-- The export's homology family (`family`). -/
  homologyFamily : String
  /-- The scope constant, measured by the probe kernel (`scopeLimit`); the domains name it
      `scope_limit`. -/
  scopeLimit : Nat
  /-- Entries and variants, in binding order. -/
  variants : List (Except Refused Variant)
  /-- Entries whose kernels were not extracted. -/
  skipped : List (String × String)
  /-- Pairs whose QS or MLX kernel the extractor refused: (pair id, entry, the extractor's
      message). They are UNSUPPORTED, with that message. -/
  refusedPairs : List (String × String × String) := []

/-- The switch arm of a homology entry key `<qs kernel>[op=<N>:<name>]`, if the key has one:
    `N` in strict decimal (`Input.strictNat?`) followed by `:`. A key that has `[op=` without
    such an arm has none here; `resolve` refuses it. -/
def switchArm (entry : String) : Option Nat :=
  match entry.splitOn "[op=" with
  | [_, rest] => match rest.splitOn ":" with
    | n :: _ :: _ => Input.strictNat? n
    | _ => none
  | _ => none

/-- One byte of a pair id: a byte of `[A-Za-z0-9_]` stands for itself; any other byte is `_x`
    followed by its two lowercase hex digits. -/
def idByte (b : UInt8) : String :=
  let n := b.toNat
  let c := Char.ofNat n
  if n < 128 && (c.isAlphanum || c == '_') then c.toString
  else
    let hex := "0123456789abcdef".toList
    "_x" ++ String.ofList [hex[n / 16]!, hex[n % 16]!]

/-- The id of a kernel pair: `<qs kernel>__<mlx AIR function name>`, and for a homology
    switch-arm entry (`<qs kernel>[op=<N>:<name>]`) `<qs kernel>_op<N>__<mlx AIR function name>`.
    The result uses only `[A-Za-z0-9_]`: every other byte of the names' UTF-8 is written `_x`
    followed by its two lowercase hex digits (`.` is `_x2e`), and nothing else changes. -/
def pairId (qs mlx : String) (op : Option Nat) : String :=
  let raw := qs ++ ((op.map fun n => s!"_op{n}").getD "") ++ "__" ++ mlx
  String.join (raw.toUTF8.toList.map idByte)

/-- Pair ids are Lean constructor names as they are: each starts with a letter, and no two are
    equal. Any other list of ids refuses the whole run. -/
def checkPairIds (ids : List String) : Except String Unit := do
  for id in ids do
    unless (id.toList.head?.map fun c => c.isAlpha && c.toNat < 128) == some true do
      throw s!"pair id `{id}` does not start with a letter"
  let dups := ids.filter fun id => ids.count id > 1
  unless dups.isEmpty do throw s!"pair id `{dups.head!}` is not unique"

/-- One kernel pair: the QS kernel, one fixed MLX kernel, and the binding entries that pair
    them. The entries' domains together are the pair's claimed scope. -/
structure PairPlan where
  id : String
  family : String
  qs : Kernel
  mlx : Kernel
  /-- Alignment of the launch's base addresses: the largest alignment any access or parameter
      of the pair's two kernels requires (`Func.maxAlign`). -/
  align : Nat
  variants : List (Except Refused Variant)

def qsOf : Except Refused Variant → Kernel
  | .ok v => v.qs
  | .error r => r.qs

def mlxOf : Except Refused Variant → Kernel
  | .ok v => v.mlx
  | .error r => r.mlx

def entryOf : Except Refused Variant → String
  | .ok v => v.entry
  | .error r => r.entry

/-! ## The scope constant -/

def isOrder (op : String) : Bool := ["<", "<=", ">", ">="].contains op

def isShapeField (n : String) : Bool :=
  match n.splitOn "." with
  | [_, f] => Shape.fieldNames.contains f
  | _ => false

/-- The integer literals a domain compares a shape field against with an order. -/
partial def orderLits : Ex → List Nat
  | .cmp op (.var v) (.num n) => if isOrder op && isShapeField v then [n] else []
  | .cmp op (.num n) (.var v) => if isOrder op && isShapeField v then [n] else []
  | .cmp _ a b | .binop _ a b => orderLits a ++ orderLits b
  | .neg a => orderLits a
  | .call _ args | .and args => args.flatMap orderLits
  | _ => []

/-- The literal the binding's domains state for the scope constant: the one literal they compare
    a shape field against with an order. It is checked against `scopeLimit`, never used alone. -/
def domainLimit (domains : List Ex) : Except String Nat :=
  match (domains.flatMap orderLits).foldl (fun acc x => if acc.contains x then acc else acc ++ [x]) [] with
  | [l] => pure l
  | [] => unsupported "no scope constant in the binding domains"
  | ls => unsupported s!"the binding domains compare against different scope constants: {ls}"

/-- The kernel that measures the scope constant: `admission/probe/rms_looped_limit.metal`, which
    stores MLX's `RMS_LOOPED_LIMIT` (`defines.h` at the MLX pin) to `out[0]`. -/
def scopeProbeKernel : String := "rms_looped_limit_probe"

/-- The scope constant, measured: the probe kernel runs in the interpreter (one thread, its one
    buffer a single empty `uint` cell) and the 32-bit integer it stores in `out[0]` is read. A
    failed run, another kernel form, or a cell that is not a 32-bit integer fails. -/
def scopeLimit (probe : Func) : Except String Nat := do
  let (slot, space) ← match probe.binds.toList, probe.argTypes.toList with
    | [.buffer slot space _], ["uint"] => pure (slot, space)
    | _, _ => throw s!"scope probe {probe.name}: not one `uint` buffer argument"
  let some size := (Ty.int 32).size | throw "scope probe: no size"
  let cells : Array (Cell FT) := Array.replicate size .empty
  let regions := (Array.replicate slot (Region.new space 0 #[])).push (Region.new space size cells)
  match runFree probe { lsize := 1, tgid := 0, regions } with
  | .error e => throw s!"scope probe {probe.name} fails: {e.msg}"
  | .ok mem => match (mem[slot]? >>= (·.cells[0]?) : Option (Cell FT)) with
    | some (.val (.int 32) (.int 32 v)) => pure v
    | _ => throw s!"scope probe {probe.name}: out[0] does not hold a 32-bit integer"

/-- A domain with its scope constant `l` named `scope_limit`. -/
partial def withScopeLimit (l : Nat) : Ex → Ex
  | e@(.cmp op (.var v) (.num n)) => if isOrder op && isShapeField v && n == l then .cmp op (.var v) (.var "scope_limit") else e
  | e@(.cmp op (.num n) (.var v)) => if isOrder op && isShapeField v && n == l then .cmp op (.var "scope_limit") (.var v) else e
  | .cmp op a b => .cmp op (withScopeLimit l a) (withScopeLimit l b)
  | .binop op a b => .binop op (withScopeLimit l a) (withScopeLimit l b)
  | .neg a => .neg (withScopeLimit l a)
  | .call f args => .call f (args.map (withScopeLimit l))
  | .and xs => .and (xs.map (withScopeLimit l))
  | e => e

/-! ## Kernel facts -/

def Func.argIdx? (f : Func) (n : String) : Option Nat :=
  (List.range f.argNames.size).find? (f.argNames[·]? == some n)

def Func.slotOf? (f : Func) (i : Nat) : Option (Nat × Nat) :=
  match f.binds[i]? with
  | some (.buffer slot space _) => some (slot, space)
  | _ => none

/-- The largest alignment a load, store or parameter attribute of `f` requires. -/
def Func.maxAlign (f : Func) : Nat :=
  let insts := f.blocks.toList.flatMap (·.insts.toList)
  let a := insts.foldl (fun m (_, i) => match i with
    | .load _ _ al | .store _ _ _ al => max m al
    | _ => m) 1
  f.params.foldl (fun m p => max m (p.align.getD 1)) a

/-- The family's pairs, one per pair id (QS kernel, MLX kernel and switch arm), in binding
    order. -/
def Plan.pairs (p : Plan) : List PairPlan :=
  p.variants.foldl (fun acc v =>
    let q := qsOf v
    let m := mlxOf v
    let id := pairId q.func.name m.func.name (switchArm (entryOf v))
    if acc.any (·.id == id) then
      acc.map fun pp => if pp.id == id then { pp with variants := pp.variants ++ [v] } else pp
    else
      let align := max (Func.maxAlign q.func) (Func.maxAlign m.func)
      acc ++ [{ id, family := p.family, qs := q, mlx := m, align, variants := [v] }]) []

/-- The binding role of a builtin and the `Bind` the AIR front end gives it. -/
def roleBind : String → Option Bind
  | "threadgroup_position_in_grid" => some .tgid
  | "thread_in_threadgroup" => some .tid
  | "threads_per_threadgroup" => some .lsize
  | "thread_index_in_simdgroup" => some .lane
  | "simdgroup_index_in_threadgroup" => some .sgi
  | _ => none

def isBuiltin : Bind → Bool
  | .buffer .. => false
  | _ => true

/-- The binding's builtin rows agree with both kernels' metadata: each named argument has the
    row's builtin, a null MLX argument means MLX has none, and every builtin argument of either
    kernel has a row. -/
def checkBuiltins (rows : List Json) (qs mlx : Func) : Except String Unit := do
  let mut seenQs : List Nat := []
  let mut seenMlx : List Nat := []
  for r in rows do
    let role ← str r "role"
    let some b := roleBind role | unsupported s!"builtin role `{role}`"
    let qp ← str r "qs_param"
    let some qi := Func.argIdx? qs qp | unsupported s!"builtin `{role}`: QS argument `{qp}` is not in the metadata"
    unless qs.binds[qi]? == some b do unsupported s!"builtin `{role}`: QS argument `{qp}` is not that builtin"
    seenQs := qi :: seenQs
    match ← optStr r "mlx_param" with
    | some mp =>
      let some mi := Func.argIdx? mlx mp | unsupported s!"builtin `{role}`: MLX argument `{mp}` is not in the metadata"
      unless mlx.binds[mi]? == some b do unsupported s!"builtin `{role}`: MLX argument `{mp}` is not that builtin"
      seenMlx := mi :: seenMlx
    | none =>
      if mlx.binds.contains b then unsupported s!"builtin `{role}`: the binding says MLX has none, the metadata has one"
  for (f, seen, side) in [(qs, seenQs, "QS"), (mlx, seenMlx, "MLX")] do
    for i in List.range f.binds.size do
      if (f.binds[i]?.map isBuiltin).getD false && !seen.contains i then
        unsupported s!"{side} builtin argument `{(f.argNames[i]?).getD "?"}` has no binding row"

/-! ## Resolution -/

/-- `tgid < p.F` gives the row count `F`; `tgid * p.F` gives the row length `F`. -/
def shapeFieldOf (what : String) (e : Ex) : Except String String :=
  match e with
  | .var n =>
    match n.splitOn "." with
    | [_, f] => if Shape.fieldNames.contains f then pure f else unsupported s!"{what}: `{n}` is not a shape field"
    | _ => unsupported s!"{what}: `{n}` is not `p.<field>`"
  | _ => unsupported s!"{what}: `{e.text}` is not `p.<field>`"

def rowsOf (e : Ex) : Except String String :=
  match e with
  | .cmp "<" (.var "tgid") r => shapeFieldOf "tgid_bound" r
  | _ => unsupported s!"tgid_bound `{e.text}` is not `tgid < p.<field>`"

def rowLenOf (e : Ex) : Except String String :=
  match e with
  | .binop "*" (.var "tgid") r => shapeFieldOf "row_slice" r
  | _ => unsupported s!"row_slice `{e.text}` is not `tgid * p.<field>`"

/-- Lean-renderable selection preconditions: those that read only `p.<shape field>`. -/
def isShapeOnly (e : Ex) : Bool :=
  (Expr.names e).all fun n => match n.splitOn "." with
    | [_, f] => Shape.fieldNames.contains f
    | _ => false

/-- The QS side's fills, given the variant's buffer bindings. Float buffers and float struct
    members get symbolic inputs in argument order, so both kernels share them. Returns the
    plan and the value of every struct member, by `<arg>.<member>`. -/
def qsFills (qs : Func) (bufs : List (String × Json)) (count : List String) :
    Except String (LaunchPlan × List (String × (Ty × SVal))) := do
  let mut fills : Array (Option Fill) := #[]
  let mut members : List (String × (Ty × SVal)) := []
  let mut named : List (String × Nat) := []
  let mut nextId := 0
  -- Symbolic inputs: float buffers first, in argument order, then float struct members.
  let mut ids : List (Nat × Nat) := []
  for i in List.range qs.binds.size do
    if let some _ := Func.slotOf? qs i then
      if (qs.argFields[i]?.getD []).isEmpty then
        ids := ids ++ [(i, nextId)]
        nextId := nextId + 1
  for i in List.range qs.binds.size do
    let some (slot, space) := Func.slotOf? qs i | continue
    let name := (qs.argNames[i]?).getD ""
    let tyName := (qs.argTypes[i]?).getD ""
    let fs := qs.argFields[i]?.getD []
    let mut fill : Fill := default
    if !fs.isEmpty then
      let mut vals : List (Nat × Ty × SVal) := []
      for m in fs do
        if m.count != 0 then unsupported s!"struct member `{name}.{m.name}` is an array"
        let some t := scalarTy m.ty | unsupported s!"struct member `{name}.{m.name}` has type `{m.ty}`"
        unless t.size == some m.size do unsupported s!"struct member `{name}.{m.name}`: size {m.size} is not the size of `{m.ty}`"
        let mut v : SVal := .lit 0
        match t, t.fty with
        | .int 32, _ =>
          if Shape.fieldNames.contains m.name then v := .shape m.name
          else unsupported s!"struct member `{name}.{m.name}` has no shape field"
        | _, some ft =>
          v := .input ft nextId
          nextId := nextId + 1
        | _, none => unsupported s!"struct member `{name}.{m.name}` has type `{m.ty}`"
        vals := vals ++ [(m.offset, t, v)]
        members := members ++ [(s!"{name}.{m.name}", (t, v))]
      let size := fs.foldl (fun e m => max e (m.offset + m.size)) 0
      fill := .scalars space size vals
    else
      -- A float buffer bound by `qs_param`, or a QS argument the variant leaves unused and
      -- binds to the MLX constant buffer.
      match bufs.find? fun (_, b) => (str b "qs_param").toOption == some name with
      | some (key, b) =>
        let some t := floatTy tyName | unsupported s!"QS buffer `{name}` has element type `{tyName}`"
        named := named ++ [(key, slot)]
        let mis := if Shape.fieldNames.contains s!"{key}_align" then some s!"{key}_align" else none
        let mut cnt := count
        if let .ok rs := b.getObjVal? "row_slice" then
          cnt := [count.head!, ← rowLenOf (← tree "row_slice" rs)]
        fill := .floats space t cnt ((ids.lookup i).getD 0) mis
      | none =>
        match bufs.find? fun (_, b) => (str b "qs_unused_param").toOption == some name with
        | some (key, b) =>
          named := named ++ [(key, slot)]
          fill ← constFill space (← field b "const_buffer")
          if let .lit _ t _ _ := fill then
            unless floatTy tyName == some t do
              unsupported s!"buffer `{key}`: the const_buffer dtype is not the element type `{tyName}` of QS `{name}`"
        | none => unsupported s!"QS argument `{name}` has no binding"
    while fills.size ≤ slot do fills := fills.push none
    if (fills[slot]!).isSome then unsupported s!"two QS arguments at slot {slot}"
    fills := fills.set! slot (some fill)
  let some dense := fills.mapM id | unsupported "QS buffer slots are not dense"
  pure ({ fills := dense, named }, members)
where
  constFill (space : Nat) (cb : Json) : Except String Fill := do
    let dt ← str cb "dtype"
    let some t := dtypeTy dt | unsupported s!"const_buffer dtype `{dt}` is not in the dtype table"
    let len ← match (← field cb "len").getNat? with
      | .ok n => pure n
      | .error _ => unsupported "const_buffer len is not a natural number"
    let bits ← match ← field cb "value" with
      | .num n => match floatBits t n with
        | some b => pure b
        | none => unsupported s!"const_buffer value {n} is not exact in {dt}"
      | _ => unsupported "const_buffer value is not a number"
    pure (Fill.lit space t len bits)

/-- A scalar tree of the launch-value vocabulary: an `ident` `<qs struct arg>.<member>` or a
    `num`. -/
def scalarVal (members : List (String × (Ty × SVal))) (e : Ex) : Except String (Ty × SVal) :=
  match e with
  | .num n => pure (.int 32, .lit n)
  | .var path => match members.lookup path with
    | some v => pure v
    | none => unsupported s!"scalar expression `{path}` (outside the vocabulary: p.<member>, num)"
  | _ => unsupported s!"scalar expression `{e.text}` (outside the vocabulary: p.<member>, num)"

/-- The MLX side's fills: each buffer argument by its name in the binding's `buffers` (the QS
    argument's fill, or the constant buffer) or `scalars` (one value at offset 0). -/
def mlxFills (qs mlx : Func) (qsPlan : LaunchPlan) (bufs : List (String × Json))
    (scalars : List (String × Json)) (members : List (String × (Ty × SVal))) : Except String LaunchPlan := do
  let mut fills : Array (Option Fill) := #[]
  let mut named : List (String × Nat) := []
  for (k, _) in bufs ++ scalars do
    if (Func.argIdx? mlx k).isNone then unsupported s!"binding argument `{k}` is not an MLX argument"
  for i in List.range mlx.binds.size do
    let some (slot, space) := Func.slotOf? mlx i | continue
    let name := (mlx.argNames[i]?).getD ""
    let tyName := (mlx.argTypes[i]?).getD ""
    if (bufs.lookup name).isSome then named := named ++ [(name, slot)]
    let fill ← match bufs.lookup name, scalars.lookup name with
      | some b, _ => do
        match (str b "qs_param").toOption with
        | some qp =>
          let some qi := Func.argIdx? qs qp | unsupported s!"buffer `{name}`: QS argument `{qp}` is not in the metadata"
          let some (qslot, _) := Func.slotOf? qs qi | unsupported s!"buffer `{name}`: QS argument `{qp}` is not a buffer"
          unless floatTy tyName == floatTy ((qs.argTypes[qi]?).getD "") && (floatTy tyName).isSome do
            unsupported s!"buffer `{name}`: MLX element type `{tyName}` differs from QS `{qp}`"
          match qsPlan.fills[qslot]? with
          | some (.floats _ t cnt id mis) => pure (Fill.floats space t cnt id mis)
          | _ => unsupported s!"buffer `{name}`: QS argument `{qp}` is not a float buffer"
        | none =>
          match qsPlan.named.lookup name >>= (qsPlan.fills[·]?) with
          | some (.lit _ t len bits) =>
            if floatTy tyName != some t then unsupported s!"buffer `{name}`: const_buffer type differs from `{tyName}`"
            pure (Fill.lit space t len bits)
          | _ => unsupported s!"buffer `{name}`: neither qs_param nor const_buffer"
      | none, some sc => do
        let e ← tree s!"scalar `{name}`" sc
        let (t, v) ← scalarVal members e
        let some aty := scalarTy tyName | unsupported s!"scalar `{name}` has type `{tyName}`"
        if aty != t then unsupported s!"scalar `{name}`: `{e.text}` is not a `{tyName}`"
        let some size := t.size | unsupported s!"scalar `{name}` has no size"
        pure (Fill.scalars space size [(0, t, v)])
      | none, none => unsupported s!"MLX argument `{name}` has no binding"
    while fills.size ≤ slot do fills := fills.push none
    if (fills[slot]!).isSome then unsupported s!"two MLX arguments at slot {slot}"
    fills := fills.set! slot (some fill)
  let some dense := fills.mapM id | unsupported "MLX buffer slots are not dense"
  pure { fills := dense, named }

/-- The widest integer type, in bits, of the kernels' parameters and of the QS struct members the
    binding writes. Every integer the binding states is below its signed bound. -/
def intWidth (fs : List Func) (members : List (String × (Ty × SVal))) : Nat :=
  let width : Ty → Nat := fun | .int w => w | _ => 0
  let ps := fs.flatMap fun f => f.params.toList.map (width ·.ty)
  (ps ++ members.map (width ·.2.1)).foldl max 0

/-- Resolves one variant of one entry. -/
def resolveVariant (entry vname : String) (e v : Json) (qsK mlx : Kernel) (domain : Ex) :
    Except String Variant := do
  let qs := qsK.func
  let grid ← field e "launch_grid"
  let tgidBound ← tree "tgid_bound" (← field grid "tgid_bound")
  let lsizeExpr ← tree "lsize_expr" (← field grid "lsize_expr")
  let dims ← str grid "threadgroup_dims"
  unless dims == "1D" do unsupported s!"threadgroup_dims `{dims}`"
  checkBuiltins (← arr (← field e "builtins")) qs mlx.func
  let bufs ← entries (← field v "buffers")
  let scalars ← entries (← field v "scalars")
  let rows ← rowsOf tgidBound
  -- A buffer without `row_slice` gets the same element count as the row-sliced ones.
  let rowLens ← bufs.filterMapM fun (_, b) => match b.getObjVal? "row_slice" with
    | .ok rs => do pure (some (← rowLenOf (← tree "row_slice" rs)))
    | .error _ => pure none
  let some rl := rowLens.head? | unsupported "no buffer has a row_slice"
  unless rowLens.all (· == rl) do unsupported "buffers have different row lengths"
  let (qsPlan, members) ← qsFills qs bufs [rows, rl]
  let mlxPlan ← mlxFills qs mlx.func qsPlan bufs scalars members
  let checks ← (← arr (← field v "preconditions")).mapM (tree "precondition")
  -- Every integer of the variant is below the signed bound of the widest integer type the two
  -- kernels use (`Input.signedBound`).
  let w := intWidth (qs :: [mlx.func]) members
  let bound := Input.signedBound w
  let beyond := s!"is not below 2^{w - 1} = {bound}, the signed bound of i{w}, the widest integer type of the kernels"
  let slices ← bufs.filterMapM fun (_, b) => match b.getObjVal? "row_slice" with
    | .ok rs => do pure (some (← tree "row_slice" rs))
    | .error _ => pure none
  let scalarTrees ← scalars.mapM fun (n, sc) => tree s!"scalar `{n}`" sc
  let trees := [("domain", domain), ("tgid_bound", tgidBound), ("lsize_expr", lsizeExpr)] ++
    checks.map (("precondition", ·)) ++ slices.map (("row_slice", ·)) ++ scalarTrees.map (("scalar", ·))
  for (what, t) in trees do
    for n in Expr.literals t do
      unless n < bound do unsupported s!"literal {n} in {what} {t.text} {beyond}"
  for f in qsPlan.fills.toList ++ mlxPlan.fills.toList do
    if let .lit _ _ len _ := f then
      unless len < bound do unsupported s!"const_buffer len {len} {beyond}"
  pure { entry, variant := vname, qs := qsK, mlx, domain, select := checks.filter isShapeOnly, checks,
         lsizeExpr, tgidBound, qsPlan, mlxPlan }

/-- Resolves a family's binding file against the extracted kernels. An entry takes part when
    both its QS kernel and its MLX kernel (`mlx_host_name`) were extracted; entries may name
    different QS kernels (each pair has one). An entry whose QS or MLX kernel the extractor
    refused (`refused`: AIR function name and the extractor's message) gives an UNSUPPORTED pair
    with that message, not a skipped entry. The scope constant is measured by the probe kernel
    (`scopeLimit`); the literal the domains state must equal it, else every variant is refused
    naming both. -/
def resolve (family : String) (binding : Json) (kernels : List Kernel)
    (refused : List (String × String) := []) : Except String Plan := do
  checkSchema family binding
  let byName (n : String) := kernels.find? (·.func.name == n)
  let all ← entries (← field binding "bindings")
  let domains ← all.mapM fun (_, e) => do pure (tree "domain" (← field e "domain"))
  let some probe := byName scopeProbeKernel | throw s!"the scope probe kernel {scopeProbeKernel} is not extracted"
  let limit ← scopeLimit probe.func
  let stated ← domainLimit (domains.filterMap (·.toOption))
  let mismatch : Option String := if stated == limit then none else
    some s!"UNSUPPORTED: scope constant: the binding domains state {stated}, MLX's RMS_LOOPED_LIMIT (probe {scopeProbeKernel}) is {limit}"
  let mut variants : List (Except Refused Variant) := []
  let mut skipped : List (String × String) := []
  let mut refusedPairs : List (String × String × String) := []
  for ((key, e), dom) in all.zip domains do
    if (key.splitOn "[op=").length > 1 && (switchArm key).isNone then
      throw s!"entry key `{key}`: `[op=` without a switch arm `[op=<N>:<name>]` (N in strict decimal)"
    let qn ← str e "qs_kernel"
    let mn ← str e "mlx_host_name"
    let dom := dom.map (withScopeLimit stated)
    match byName qn, byName mn with
    | some q, some m =>
      for (vname, v) in ← entries (← field e "variants") do
        let r : Except String Variant := do
          if let some msg := mismatch then throw msg
          let d ← match dom with
            | .ok d => pure d
            | .error msg => unsupported s!"domain ({msg})"
          resolveVariant key vname e v q m d
        variants := variants ++ [r.mapError fun reason =>
          { entry := key, variant := vname, qs := q, mlx := m, domain := dom.toOption, reason }]
    | _, _ =>
      match refused.lookup qn, refused.lookup mn with
      | some msg, _ | none, some msg =>
        refusedPairs := refusedPairs ++ [(pairId qn mn (switchArm key), key, s!"UNSUPPORTED: extraction refused: {msg}")]
      | none, none => skipped := skipped ++ [(key, s!"kernels {qn} and {mn} are not both extracted")]
  if variants.isEmpty then unsupported s!"no entry of family {family} has both kernels extracted"
  pure { family, source := ← str binding "source", sourceSha := ← str binding "source_sha256",
         homologyFamily := ← str binding "family", scopeLimit := limit, variants, skipped, refusedPairs }

/-! ## The device profile -/

/-- The device a profile describes, and its maximum threads per threadgroup. -/
structure Device where
  deviceId : String
  chip : String
  gpuFamily : String
  driverVersion : String
  maxThreads : Nat
  deriving Repr, BEq

/-- Reads a quickdevice profile (`quickdevice probe --json --no-overlay`): the device identity
    and `max_threads_per_group`, which must be a number from 1 to 2^16 measured on the device
    (provenance `metal`). Any missing field, value outside that range or other provenance
    fails. -/
def device (j : Json) : Except String Device := do
  let need (k : String) : Except String String := match j.getObjValAs? String k with
    | .ok s => pure s
    | .error _ => throw s!"device profile: no string field `{k}`"
  let maxThreads ← match j.getObjValAs? Nat "max_threads_per_group" with
    | .ok n =>
      if n == 0 then throw "device profile: max_threads_per_group is 0"
      else if n > 2 ^ 16 then throw s!"device profile: max_threads_per_group {n} is above 2^16"
      else pure n
    | .error _ => throw "device profile: no natural-number field `max_threads_per_group`"
  let prov ← match (j.getObjVal? "provenance").bind (·.getObjValAs? String "max_threads_per_group") with
    | .ok p => pure p
    | .error _ => throw "device profile: no provenance of max_threads_per_group"
  unless prov == "metal" do throw s!"device profile: max_threads_per_group has provenance `{prov}`, not `metal`"
  pure { deviceId := ← need "device_id", chip := ← need "chip", gpuFamily := ← need "gpu_family",
         driverVersion := ← need "driver_version", maxThreads }

/-- Reads the device profile file: a regular file of JSON (`Input.readRegularText`,
    `Input.parseJson`); anything else fails. -/
def readDevice (path : System.FilePath) : IO Device := do
  let text ← Input.readRegularText path
  IO.ofExcept (device (← IO.ofExcept (Input.parseJson "device profile" text)))

/-- The device profile's file name in the bindings folder. -/
def deviceFile : String := "quickdevice-probe.json"

/-- The list of the vendored inputs in the bindings folder. -/
def sumsFile : String := "SHA256SUMS"

/-- The vendored inputs of a folder: exactly the files its `SHA256SUMS` lists (lines
    `<sha256>  <name>`), each present with that digest (computed here). A listed file that is
    missing or differs, a malformed line, or any `*.json` of the folder that is not listed
    refuses the run. `SHA256SUMS` and every listed file must be regular files
    (`Input.readRegular`). Returns each name with its digest, in list order. -/
def vendored (dir : System.FilePath) : IO (List (String × String)) := do
  let text ← Input.readRegularText (dir / sumsFile)
  let rows ← ((text.splitOn "\n").filter (!·.isEmpty)).mapM fun l =>
    match l.splitOn "  " with
    | [sha, name] =>
      if sha.length == 64 && sha.all (fun c => c.isDigit || ('a' ≤ c && c ≤ 'f')) && !name.isEmpty && !name.contains '/'
      then pure (name, sha) else throw (IO.userError s!"{sumsFile}: malformed line `{l}`")
    | _ => throw (IO.userError s!"{sumsFile}: malformed line `{l}`")
  for (name, sha) in rows do
    let p := dir / name
    unless ← p.pathExists do throw (IO.userError s!"vendored file {name} is listed in {sumsFile} but missing")
    let got := Sha256.hex (← Input.readRegular p)
    unless got == sha do throw (IO.userError s!"vendored file {name} has sha256 {got}, {sumsFile} lists {sha}")
  for e in ← dir.readDir do
    if e.path.extension == some "json" && !rows.any (·.1 == e.fileName) then
      throw (IO.userError s!"{e.fileName} is not listed in {sumsFile}")
  pure rows

/-- The suffix of a binding export's file name: `<family>.parsed.json`. -/
def exportSuffix : String := ".parsed.json"

/-- The binding exports of a folder: the vendored `<family>.parsed.json`, in name order, each with
    the family its name gives. Any other vendored `*.json` but the device profile refuses the
    run. -/
def bindingFiles (dir : System.FilePath) : IO (List (String × System.FilePath)) := do
  let mut fs := #[]
  for (n, _) in ← vendored dir do
    if n == deviceFile || !n.endsWith ".json" then continue
    unless n.endsWith exportSuffix && n.length > exportSuffix.length do
      throw (IO.userError s!"{n} is neither the device profile nor a binding export `<family>{exportSuffix}`")
    fs := fs.push ((n.dropEnd exportSuffix.length).toString, dir / n)
  pure (fs.qsort (fun a b => a.1 < b.1)).toList

/-- Reads and resolves every binding of a folder against the kernels, and the kernels the
    extractor refused (`resolve`). -/
def loadPlans (dir : System.FilePath) (kernels : List Kernel) (refused : List (String × String) := []) :
    IO (List Plan) := do
  let plans ← (← bindingFiles dir).mapM fun (family, path) => do
    let json ← IO.ofExcept (Input.parseJson path.toString (← Input.readRegularText path))
    match resolve family json kernels refused with
    | .ok p => pure p
    | .error e => throw (IO.userError s!"{family}: {e}")
  let refusedIds := (plans.flatMap (·.refusedPairs)).map (·.1) |>.eraseDups
  match checkPairIds ((plans.flatMap (·.pairs)).map (·.id) ++ refusedIds) with
  | .ok () => pure plans
  | .error e => throw (IO.userError e)

end Llvmlean.Binding
