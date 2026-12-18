/-
  Resolves a launch binding export (`Export`, a vendored Lean module that Quicksilver's
  `homology/generate.py` writes; the Lean compiler is its only reader) against the extracted
  kernels' `!air.kernel` metadata (`Func.binds`, `argNames`, `argTypes`, `argFields`) into a
  launch plan for both kernels. Every launch value comes from the binding, the metadata or the
  shape. Nothing here names a kernel, an argument or a constant of RMSNorm.

  Launch values use a small vocabulary. A buffer is bound to a QS argument (`BufferBinding.qs`)
  or to a constant buffer (`BufferBinding.const`, exact float bits); a scalar is `p.<member>` (a
  member of a QS struct argument) or an integer literal. Anything else makes the entry
  UNSUPPORTED, naming the expression. A name a tree reads is `p.<shape field>`, `scope_limit`,
  or a builtin the entry's builtin rows bind to a QS argument (`builtinField`).
-/
import Std.Data.TreeMap.Raw
import Llvmlean.Claim
import Llvmlean.Expr
import Llvmlean.Export
import Llvmlean.Sha256
import Llvmlean.Input

namespace Llvmlean.Binding

open Llvmlean.Expr (Ex)

/-- A kernel the extract step emitted: its Lean definition name and its `Func`. -/
structure Kernel where
  leanName : String
  func : Func

/-- A failure of the input that makes a pair UNSUPPORTED (the message names the construct). -/
def unsupported {α} (msg : String) : Except String α := throw s!"UNSUPPORTED: {msg}"

/-! ## The export's family and module file -/

/-- `rms_norm` → `RmsNorm`. -/
def camel (s : String) : String :=
  String.join ((s.splitOn "_").map fun w => match w.toList with
    | c :: cs => String.ofList (c.toUpper :: cs)
    | [] => "")

/-- The op family of an export: `<family>` of its source `targets/bindings/<family>.json`. Any
    other source refuses the run. -/
def familyOf (source : String) : Except String String :=
  let bad := s!"binding export: source `{source}` is not `targets/bindings/<family>.json`"
  match source.splitOn "/" with
  | ["targets", "bindings", file] => match file.splitOn ".json" with
    | [f, ""] => if f.isEmpty || !f.all (fun c => c.isLower || c.isDigit || c == '_') then throw bad else pure f
    | _ => throw bad
  | _ => throw bad

/-- The vendored module file of a family's export: `rms_norm` → `RmsNorm.lean`. -/
def moduleFile (family : String) : String := camel family ++ ".lean"

/-- The device profile's module file in the bindings folder. -/
def deviceFile : String := "Device.lean"

/-! ## Types and literals -/

/-- A float element type by its AIR or binding name. -/
def floatTy : String → Option FTy
  | "bfloat" | "bfloat16_t" => some .bf16
  | "float" => some .f32
  | _ => none

/-- A scalar type by its AIR name: the type a load of it uses. -/
def scalarTy : String → Option Ty
  | "uint" | "int" => some (.int 32)
  | "float" => some .f32
  | "bfloat" => some .bf16
  | _ => none

/-- The format of a float literal. -/
def FloatBits.fty : FloatBits → FTy
  | .bf16 _ => .bf16
  | .f32 _ => .f32

/-- The bit pattern of a float literal. -/
def FloatBits.bits : FloatBits → Nat
  | .bf16 b => b.toNat
  | .f32 b => b.toNat

/-! ## Builtins -/

/-- The binding role of a builtin and the `Bind` the AIR front end gives it. -/
def roleBind : String → Option Bind
  | "threadgroup_position_in_grid" => some .tgid
  | "thread_in_threadgroup" => some .tid
  | "threads_per_threadgroup" => some .lsize
  | "thread_index_in_simdgroup" => some .lane
  | "simdgroup_index_in_threadgroup" => some .sgi
  | _ => none

/-- The one table of the builtins a binding tree may read: the shape field that is the
    builtin's value at a launch. A tree reads a builtin by the QS argument name its entry's
    builtin row gives that role (`builtinNames`), never by a fixed name. -/
def builtinField : Bind → Option String
  | .tgid => some "tgid"
  | .lsize => some "lsize"
  | _ => none

/-- The builtin names of an entry: the QS argument of each builtin row whose role is known,
    with the role's `Bind`. -/
def builtinNames (rows : List BuiltinRow) : List (String × Bind) :=
  rows.filterMap fun r => match r.qsParam, roleBind r.role with
    | some n, some b => some (n, b)
    | _, _ => none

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
  mlx : Kernel
  domain : Ex
  /-- The builtin names of the entry (`builtinNames`). -/
  builtins : List (String × Bind)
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
  mlx : Option Kernel
  domain : Option Ex
  builtins : List (String × Bind)
  reason : String

/-- One family's resolved binding (one binding export). -/
structure Plan where
  /-- The op family: the name of the binding file the export was made from. -/
  family : String
  /-- The vendored module file of the export (`moduleFile`). -/
  file : String
  /-- The binding the export was made from, and its sha256, as the export records them. -/
  source : String
  sourceSha : String
  /-- The export's homology family (`family`). -/
  homologyFamily : String
  qs : Kernel
  /-- Alignment of the launch's base addresses: the largest alignment any access or parameter
      of the family's kernels requires. -/
  align : Nat
  /-- The scope constant, measured by the probe kernel (`scopeLimit`); the domains name it
      `scope_limit`. -/
  scopeLimit : Nat
  /-- Entries and variants, in binding order. -/
  variants : List (Except Refused Variant)
  /-- Entries whose kernels were not extracted. -/
  skipped : List (String × String)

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
  variants : List (Except Refused Variant)

def mlxOf : Except Refused Variant → Option Kernel
  | .ok v => some v.mlx
  | .error r => r.mlx

def entryOf : Except Refused Variant → String
  | .ok v => v.entry
  | .error r => r.entry

/-- The family's pairs, one per pair id (MLX kernel and switch arm), in binding order. -/
def Plan.pairs (p : Plan) : List PairPlan :=
  p.variants.foldl (fun acc v => match mlxOf v with
    | none => acc
    | some m =>
      let id := pairId p.qs.func.name m.func.name (switchArm (entryOf v))
      if acc.any (·.id == id) then
        acc.map fun q => if q.id == id then { q with variants := q.variants ++ [v] } else q
      else acc ++ [{ id, family := p.family, qs := p.qs, mlx := m, variants := [v] }]) []

/-! ## The scope constant -/

def isShapeField (n : String) : Bool :=
  match n.splitOn "." with
  | [_, f] => Shape.fieldNames.contains f
  | _ => false

/-- The integer literals a domain compares a shape field against with an order. -/
partial def orderLits : Ex → List Nat
  | .cmp op (.var v) (.num n) => if op.isOrder && isShapeField v then [n] else []
  | .cmp op (.num n) (.var v) => if op.isOrder && isShapeField v then [n] else []
  | .cmp _ a b => orderLits a ++ orderLits b
  | .binop _ a b => orderLits a ++ orderLits b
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
  | e@(.cmp op (.var v) (.num n)) => if op.isOrder && isShapeField v && n == l then .cmp op (.var v) (.var "scope_limit") else e
  | e@(.cmp op (.num n) (.var v)) => if op.isOrder && isShapeField v && n == l then .cmp op (.var "scope_limit") (.var v) else e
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

def isBuiltin : Bind → Bool
  | .buffer .. => false
  | _ => true

/-- The binding's builtin rows agree with both kernels' metadata: each named argument has the
    row's builtin, a missing MLX argument means MLX has none, and every builtin argument of
    either kernel has a row. -/
def checkBuiltins (rows : List BuiltinRow) (qs mlx : Func) : Except String Unit := do
  let mut seenQs : List Nat := []
  let mut seenMlx : List Nat := []
  for r in rows do
    let role := r.role
    let some b := roleBind role | unsupported s!"builtin role `{role}`"
    let some qp := r.qsParam | unsupported s!"builtin `{role}`: no QS argument"
    let some qi := Func.argIdx? qs qp | unsupported s!"builtin `{role}`: QS argument `{qp}` is not in the metadata"
    unless qs.binds[qi]? == some b do unsupported s!"builtin `{role}`: QS argument `{qp}` is not that builtin"
    seenQs := qi :: seenQs
    match r.mlxParam with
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

/-- `n` names the threadgroup-position builtin of the entry. -/
def isTgid (names : List (String × Bind)) (n : String) : Bool := names.lookup n == some .tgid

def rowsOf (names : List (String × Bind)) (e : Ex) : Except String String :=
  match e with
  | .cmp .lt (.var t) r => if isTgid names t then shapeFieldOf "tgid_bound" r
    else unsupported s!"tgid_bound `{e.text}`: `{t}` is not the threadgroup_position_in_grid builtin"
  | _ => unsupported s!"tgid_bound `{e.text}` is not `tgid < p.<field>`"

def rowLenOf (names : List (String × Bind)) (e : Ex) : Except String String :=
  match e with
  | .binop .mul (.var t) r => if isTgid names t then shapeFieldOf "row_slice" r
    else unsupported s!"row_slice `{e.text}`: `{t}` is not the threadgroup_position_in_grid builtin"
  | _ => unsupported s!"row_slice `{e.text}` is not `tgid * p.<field>`"

/-- Lean-renderable selection preconditions: those that read only `p.<shape field>`. -/
def isShapeOnly (e : Ex) : Bool :=
  (Expr.names e).all fun n => match n.splitOn "." with
    | [_, f] => Shape.fieldNames.contains f
    | _ => false

def bufferQsParam : BufferBinding → Option String
  | .qs p _ => some p
  | .const .. => none

def bufferUnusedParam : BufferBinding → Option String
  | .const _ _ p => p
  | .qs .. => none

def rowSliceOf : BufferBinding → Option Ex
  | .qs _ rs => rs
  | .const .. => none

/-- The QS side's fills, given the variant's buffer bindings. Float buffers and float struct
    members get symbolic inputs in argument order, so both kernels share them. Returns the
    plan and the value of every struct member, by `<arg>.<member>`. -/
def qsFills (names : List (String × Bind)) (qs : Func) (bufs : List (String × BufferBinding))
    (count : List String) : Except String (LaunchPlan × List (String × (Ty × SVal))) := do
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
      -- A float buffer bound to a QS argument, or a QS argument the variant leaves unused and
      -- binds to the MLX constant buffer.
      match bufs.find? fun (_, b) => bufferQsParam b == some name with
      | some (key, b) =>
        let some t := floatTy tyName | unsupported s!"QS buffer `{name}` has element type `{tyName}`"
        named := named ++ [(key, slot)]
        let mis := if Shape.fieldNames.contains s!"{key}_align" then some s!"{key}_align" else none
        let mut cnt := count
        if let some rs := rowSliceOf b then
          cnt := [count.head!, ← rowLenOf names rs]
        fill := .floats space t cnt ((ids.lookup i).getD 0) mis
      | none =>
        match bufs.find? fun (_, b) => bufferUnusedParam b == some name with
        | some (key, .const v len _) =>
          named := named ++ [(key, slot)]
          fill := .lit space v.fty len v.bits
        | _ => unsupported s!"QS argument `{name}` has no binding"
    while fills.size ≤ slot do fills := fills.push none
    if (fills[slot]!).isSome then unsupported s!"two QS arguments at slot {slot}"
    fills := fills.set! slot (some fill)
  let some dense := fills.mapM id | unsupported "QS buffer slots are not dense"
  pure ({ fills := dense, named }, members)

/-- A scalar tree of the launch-value vocabulary: a `var` `<qs struct arg>.<member>` or a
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
def mlxFills (qs mlx : Func) (qsPlan : LaunchPlan) (bufs : List (String × BufferBinding))
    (scalars : List (String × Ex)) (members : List (String × (Ty × SVal))) : Except String LaunchPlan := do
  let mut fills : Array (Option Fill) := #[]
  let mut named : List (String × Nat) := []
  for k in bufs.map (·.1) ++ scalars.map (·.1) do
    if (Func.argIdx? mlx k).isNone then unsupported s!"binding argument `{k}` is not an MLX argument"
  for i in List.range mlx.binds.size do
    let some (slot, space) := Func.slotOf? mlx i | continue
    let name := (mlx.argNames[i]?).getD ""
    let tyName := (mlx.argTypes[i]?).getD ""
    if (bufs.lookup name).isSome then named := named ++ [(name, slot)]
    let fill ← match bufs.lookup name, scalars.lookup name with
      | some (.qs qp _), _ => do
        let some qi := Func.argIdx? qs qp | unsupported s!"buffer `{name}`: QS argument `{qp}` is not in the metadata"
        let some (qslot, _) := Func.slotOf? qs qi | unsupported s!"buffer `{name}`: QS argument `{qp}` is not a buffer"
        unless floatTy tyName == floatTy ((qs.argTypes[qi]?).getD "") && (floatTy tyName).isSome do
          unsupported s!"buffer `{name}`: MLX element type `{tyName}` differs from QS `{qp}`"
        match qsPlan.fills[qslot]? with
        | some (.floats _ t cnt id mis) => pure (Fill.floats space t cnt id mis)
        | _ => unsupported s!"buffer `{name}`: QS argument `{qp}` is not a float buffer"
      | some (.const ..), _ => do
        match qsPlan.named.lookup name >>= (qsPlan.fills[·]?) with
        | some (.lit _ t len bits) =>
          if floatTy tyName != some t then unsupported s!"buffer `{name}`: const_buffer type differs from `{tyName}`"
          pure (Fill.lit space t len bits)
        | _ => unsupported s!"buffer `{name}`: a const_buffer no QS argument stands for"
      | none, some sc => do
        let (t, v) ← scalarVal members sc
        let some aty := scalarTy tyName | unsupported s!"scalar `{name}` has type `{tyName}`"
        if aty != t then unsupported s!"scalar `{name}`: `{sc.text}` is not a `{tyName}`"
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
def resolveVariant (entry vname : String) (e : Entry) (v : VariantSpec) (qs : Func) (mlx : Kernel)
    (domain : Ex) : Except String Variant := do
  let names := builtinNames e.builtins
  let grid := e.launchGrid
  let tgidBound := grid.tgidBound
  let lsizeExpr := grid.lsizeExpr
  unless grid.threadgroupDims == "1D" do unsupported s!"threadgroup_dims `{grid.threadgroupDims}`"
  checkBuiltins e.builtins qs mlx.func
  let bufs := v.buffers
  let scalars := v.scalars
  let rows ← rowsOf names tgidBound
  -- A buffer without `row_slice` gets the same element count as the row-sliced ones.
  let slices := bufs.filterMap fun (_, b) => rowSliceOf b
  let rowLens ← slices.mapM (rowLenOf names)
  let some rl := rowLens.head? | unsupported "no buffer has a row_slice"
  unless rowLens.all (· == rl) do unsupported "buffers have different row lengths"
  let (qsPlan, members) ← qsFills names qs bufs [rows, rl]
  let mlxPlan ← mlxFills qs mlx.func qsPlan bufs scalars members
  let checks := v.preconditions
  -- Every integer of the variant is below the signed bound of the widest integer type the two
  -- kernels use (`Input.signedBound`).
  let w := intWidth (qs :: [mlx.func]) members
  let bound := Input.signedBound w
  let beyond := s!"is not below 2^{w - 1} = {bound}, the signed bound of i{w}, the widest integer type of the kernels"
  let trees := [("domain", domain), ("tgid_bound", tgidBound), ("lsize_expr", lsizeExpr)] ++
    checks.map (("precondition", ·)) ++ slices.map (("row_slice", ·)) ++ scalars.map (fun s => ("scalar", s.2))
  for (what, t) in trees do
    for n in Expr.literals t do
      unless n < bound do unsupported s!"literal {n} in {what} {t.text} {beyond}"
  for f in qsPlan.fills.toList ++ mlxPlan.fills.toList do
    if let .lit _ _ len _ := f then
      unless len < bound do unsupported s!"const_buffer len {len} {beyond}"
  pure { entry, variant := vname, mlx, domain, builtins := names, select := checks.filter isShapeOnly,
         checks, lsizeExpr, tgidBound, qsPlan, mlxPlan }

/-- The names of a list are distinct; else the run is refused, naming the first one repeated. -/
def checkUnique (what : String) (names : List String) : Except String Unit :=
  match names.find? (fun n => names.count n > 1) with
  | some n => throw s!"binding export: {what} `{n}` is listed twice"
  | none => pure ()

/-- Resolves a binding export against the extracted kernels. An entry takes part when both its
    QS kernel and its MLX kernel (`mlxHostName`) were extracted; all such entries must name one
    QS kernel. The scope constant is measured by the probe kernel (`scopeLimit`); the literal
    the domains state must equal it, else every variant is refused naming both. The export's
    source must be `targets/bindings/<family>.json`, its `sourceSha256` a sha256, its homology
    family non-empty, and no list of named things may name one twice; anything else refuses the
    run. (Its schema is checked at compile time, `Vendored`.) -/
def resolve (ex : Export) (kernels : List Kernel) : Except String Plan := do
  let family ← familyOf ex.source
  unless Input.isHex 64 ex.sourceSha256 do throw s!"binding export: source_sha256 `{ex.sourceSha256}` is not a sha256"
  if ex.family.isEmpty then throw "binding export: the homology family is empty"
  checkUnique "entry" (ex.entries.map (·.1))
  for (key, e) in ex.entries do
    checkUnique s!"variant of `{key}`" (e.variants.map (·.1))
    for (vn, v) in e.variants do
      checkUnique s!"buffer of `{key}`/{vn}" (v.buffers.map (·.1))
      checkUnique s!"scalar of `{key}`/{vn}" (v.scalars.map (·.1))
  let byName (n : String) := kernels.find? (·.func.name == n)
  let some probe := byName scopeProbeKernel | throw s!"the scope probe kernel {scopeProbeKernel} is not extracted"
  let limit ← scopeLimit probe.func
  let stated ← domainLimit (ex.entries.map (·.2.domain))
  let mismatch : Option String := if stated == limit then none else
    some s!"UNSUPPORTED: scope constant: the binding domains state {stated}, MLX's RMS_LOOPED_LIMIT (probe {scopeProbeKernel}) is {limit}"
  let mut variants : List (Except Refused Variant) := []
  let mut skipped : List (String × String) := []
  let mut qsK : Option Kernel := none
  for (key, e) in ex.entries do
    if (key.splitOn "[op=").length > 1 && (switchArm key).isNone then
      throw s!"entry key `{key}`: `[op=` without a switch arm `[op=<N>:<name>]` (N in strict decimal)"
    let dom := withScopeLimit stated e.domain
    let names := builtinNames e.builtins
    match byName e.qsKernel, byName e.mlxHostName with
    | some q, some m =>
      if let some q0 := qsK then
        if q0.func.name != q.func.name then unsupported s!"entries name two QS kernels: {q0.func.name}, {q.func.name}"
      qsK := some q
      for (vname, v) in e.variants do
        let r : Except String Variant := do
          if let some msg := mismatch then throw msg
          resolveVariant key vname e v q.func m dom
        variants := variants ++ [r.mapError fun reason =>
          { entry := key, variant := vname, mlx := some m, domain := some dom, builtins := names, reason }]
    | _, _ => skipped := skipped ++ [(key, s!"kernels {e.qsKernel} and {e.mlxHostName} are not both extracted")]
  let some qs := qsK | unsupported s!"no entry of family {family} has both kernels extracted"
  let mlxFuncs := variants.filterMap fun v => (mlxOf v).map (·.func)
  let align := (qs.func :: mlxFuncs).foldl (fun a f => max a (Func.maxAlign f)) 1
  pure { family, file := moduleFile family, source := ex.source, sourceSha := ex.sourceSha256,
         homologyFamily := ex.family, qs, align, scopeLimit := limit, variants, skipped }

/-! ## The device profile -/

/-- The constructor name of a provenance, for messages. -/
def originName (o : Origin) : String := ((reprStr o).splitOn ".").getLast!

/-- The device maximum threads per threadgroup of a profile: a number from 1 to 2^16 measured
    on the device (provenance `metal`). Another provenance or a value outside that range
    fails. -/
def deviceMaxThreads (d : Device) : Except String Nat := do
  let n := d.maxThreadsPerGroup
  if n == 0 then throw "device profile: max_threads_per_group is 0"
  if n > 2 ^ 16 then throw s!"device profile: max_threads_per_group {n} is above 2^16"
  unless d.maxThreadsPerGroupOrigin == .metal do
    throw s!"device profile: max_threads_per_group has provenance `{originName d.maxThreadsPerGroupOrigin}`, not `metal`"
  pure n

/-! ## The vendored inputs -/

/-- The list of the vendored inputs in the bindings folder. -/
def sumsFile : String := "SHA256SUMS"

/-- The files of the bindings folder that are not inputs. -/
def notInputs : List String := [sumsFile, "README.md"]

/-- The vendored inputs of a folder: exactly the files its `SHA256SUMS` lists (lines
    `<sha256>  <name>`), each present with that digest (computed here). A listed file that is
    missing or differs, a malformed line, or any other file of the folder (but `SHA256SUMS` and
    `README.md`) refuses the run. `SHA256SUMS` and every listed file must be regular files
    (`Input.readRegular`). Returns each name with its digest, in list order. -/
def vendored (dir : System.FilePath) : IO (List (String × String)) := do
  let text ← Input.readRegularText (dir / sumsFile)
  let rows ← ((text.splitOn "\n").filter (!·.isEmpty)).mapM fun l =>
    match l.splitOn "  " with
    | [sha, name] =>
      if Input.isHex 64 sha && !name.isEmpty && !name.contains '/' && !notInputs.contains name
      then pure (name, sha) else throw (IO.userError s!"{sumsFile}: malformed line `{l}`")
    | _ => throw (IO.userError s!"{sumsFile}: malformed line `{l}`")
  for (name, sha) in rows do
    let p := dir / name
    unless ← p.pathExists do throw (IO.userError s!"vendored file {name} is listed in {sumsFile} but missing")
    let got := Sha256.hex (← Input.readRegular p)
    unless got == sha do throw (IO.userError s!"vendored file {name} has sha256 {got}, {sumsFile} lists {sha}")
  for e in ← dir.readDir do
    unless notInputs.contains e.fileName || rows.any (·.1 == e.fileName) do
      throw (IO.userError s!"{e.fileName} is not listed in {sumsFile}")
  pure rows

/-- The vendored files the compiled inputs come from: the module file of each export's family
    (`moduleFile`) and the device profile. -/
def inputFiles (exports : List Export) : Except String (List String) := do
  pure ((← exports.mapM fun e => do pure (moduleFile (← familyOf e.source))) ++ [deviceFile])

/-- Checks the vendored folder (`vendored`) and that its files are exactly the modules the
    compiled inputs come from (`inputFiles`), then resolves every export against the kernels. -/
def loadPlans (dir : System.FilePath) (exports : List Export) (kernels : List Kernel) : IO (List Plan) := do
  let files ← vendored dir
  let expected ← IO.ofExcept (inputFiles exports)
  let listed := files.map (·.1)
  unless listed.all expected.contains && expected.all listed.contains && expected.eraseDups.length == expected.length do
    throw (IO.userError s!"{sumsFile} lists {listed}; the compiled inputs come from {expected}")
  let plans ← exports.mapM fun e => match resolve e kernels with
    | .ok p => pure p
    | .error m => throw (IO.userError s!"{e.source}: {m}")
  match checkPairIds ((plans.flatMap (·.pairs)).map (·.id)) with
  | .ok () => pure plans
  | .error e => throw (IO.userError e)

end Llvmlean.Binding
