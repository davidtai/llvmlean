/-
  Tests of the claim generator. Each rule has a test, and a mutation that must change its
  result: float literals of a `const_buffer`, the closed tree vocabulary of the binding export,
  the export's schema, the scope constant and its admission records, pair ids and
  `Pair.family`, strict decimal numbers, regular-file reads, the
  device profile and the `lsize` bound, integer and `const_buffer` bounds, the claimed scope
  (and domains that do not evaluate), spread extraction, the launch-value vocabulary, the
  verdict and location of a mutated kernel, and the agreement of `theorems.json` with the
  generated theorems and the report. `test-lean.sh` tests the command-line numbers and a
  symlink, a FIFO and a directory in place of each vendored input.
-/
import Llvmlean
import Gen.Pairs
import Gen.Proofs.All

open Llvmlean
open Gen.Pairs (Pair qsFunc mlxFunc qsLaunch mlxLaunch)

namespace L5Test

def single : Pair := .qs_rms_norm_mlx_bf16__rmsbfloat16
def looped : Pair := .qs_rms_norm_mlx_bf16__rms_loopedbfloat16
def singleF32 : Pair := .qs_rms_norm_mlx_f32__rmsfloat32
def loopedF32 : Pair := .qs_rms_norm_mlx_f32__rms_loopedfloat32

def s0 : Shape := { H := 256, M := 1, lsize := 64, tgid := 0, has_weight := 1, x_align := 0 }

def k0 : Cases.Consts := { scopeLimit := 4096 }

/-- The vendored binding export. -/
def exportFile : String := "rms_norm.parsed.json"

/-! ## `const_buffer` values: exact bit patterns or nothing -/

#guard Binding.floatBits .bf16 ⟨10, 1⟩ == some 0x3F80
#guard Binding.floatBits .f32 ⟨10, 1⟩ == some 0x3F800000
#guard Binding.floatBits .bf16 ⟨-2, 0⟩ == some 0xC000
#guard Binding.floatBits .bf16 ⟨5, 1⟩ == some 0x3F00
#guard Binding.floatBits .bf16 ⟨1, 1⟩ == none
#guard Binding.floatBits .bf16 ⟨0, 0⟩ == some 0

/-! ## Element types: the export's dtype table and the kernels' argument types -/

#guard Binding.dtypeTy "bfloat16_t" == some .bf16
#guard Binding.dtypeTy "float" == some .f32
#guard Binding.dtypeTy "half" == none
-- The two tables do not mix: an AIR type name is not a dtype, nor a dtype an AIR type name.
#guard Binding.dtypeTy "bfloat" == none
#guard Binding.floatTy "bfloat16_t" == none
#guard Binding.floatTy "bfloat" == some .bf16
#guard Binding.floatTy "float" == some .f32
#guard Binding.floatTy "half" == none

/-! ## Binding trees: the closed vocabulary, read from JSON and evaluated -/

/-- A tree read from its JSON form. -/
def tj (json : String) : Except String Expr.Ex := Lean.Json.parse json >>= Expr.ofJson

/-- `tj` accepts `json`. -/
def reads (json : String) : Bool := (tj json).toOption.isSome

def H : Expr.Ex := .var "p.H"
def lsizeTree : Expr.Ex :=
  .call "min" [.call "max" [.binop "*" (.num 32) (.call "ceil" [.binop "/" H (.num 128)]), .num 32], .num 1024]

def evalAt (e : Expr.Ex) (h : Nat) : Option Nat :=
  (Expr.evalNat (Cases.env k0 { s0 with H := h }) Cases.noDisjoint e).toOption

#guard evalAt lsizeTree 256 == some 64
#guard evalAt lsizeTree 200 == some 64
#guard evalAt lsizeTree 129 == some 64
#guard evalAt lsizeTree 128 == some 32
#guard evalAt lsizeTree 4352 == some 1024
#guard evalAt (.binop "/" H (.num 128)) 256 == some 2
#guard evalAt (.binop "/" H (.num 128)) 200 == none
#guard evalAt (.binop "+" (.var "scope_limit") (.num 1)) 0 == some 4097
#guard evalAt (.neg (.num 3)) 0 == none
#guard evalAt (.binop "+" (.neg (.num 3)) (.num 4)) 0 == some 1
-- `%` by a positive divisor is floor mod (Python's), also for a negative dividend; a negative
-- divisor is refused, naming the expression, and so is a zero one.
#guard evalAt (.binop "%" H (.num 4)) 6 == some 2
#guard evalAt (.binop "%" (.neg (.num 3)) (.num 4)) 0 == some 1
#guard evalAt (.binop "%" H (.neg (.num 4))) 6 == none
#guard evalAt (.binop "%" H (.num 0)) 6 == none
#guard match Expr.eval (Cases.env k0 { s0 with H := 6 }) Cases.noDisjoint (.binop "%" H (.neg (.num 4))) with
  | .error m => m == "% by a negative divisor in (p.H % -4)"
  | .ok _ => false
#guard (Expr.toLean (Generate.fieldLean 4096)
    (.and [.cmp "<=" H (.var "scope_limit"), .cmp "==" (.binop "%" H (.num 4)) (.num 0)])).toOption
  == some "((decide (s.H <= 4096)) && ((s.H % 4) == 0))"
#guard (Expr.toLean (Generate.fieldLean 4096) (.cmp ">" (.binop "-" H (.num 1)) (.num 0))).toOption.isNone

-- Each node kind reads to its tree.
#guard (tj "{\"num\": 4096}").toOption == some (.num 4096)
#guard (tj "{\"ident\": [\"p\", \"H\"]}").toOption == some H
#guard (tj "{\"neg\": {\"num\": 1}}").toOption == some (.neg (.num 1))
#guard (tj "{\"binop\": \"%\", \"l\": {\"ident\": [\"p\", \"H\"]}, \"r\": {\"num\": 4}}").toOption == some (.binop "%" H (.num 4))
#guard (tj "{\"call\": \"ceil\", \"args\": [{\"num\": 1}]}").toOption == some (.call "ceil" [.num 1])
#guard (tj "{\"cmp\": \">=\", \"l\": {\"num\": 1}, \"r\": {\"num\": 2}}").toOption == some (.cmp ">=" (.num 1) (.num 2))
#guard (tj "{\"and\": [{\"num\": 1}]}").toOption == some (.and [.num 1])
#guard (tj "{\"disjoint\": [\"x\", \"out\"]}").toOption == some (.disjoint ["x", "out"])

-- An unknown node kind is refused; the known kind with the same operand reads.
#guard !reads "{\"floor\": {\"num\": 1}}"
#guard reads "{\"neg\": {\"num\": 1}}"
#guard !reads "{\"or\": [{\"num\": 1}]}"
#guard reads "{\"and\": [{\"num\": 1}]}"
-- An unknown key beside a node's keys is refused.
#guard !reads "{\"num\": 4, \"note\": 1}"
#guard !reads "{\"binop\": \"+\", \"l\": {\"num\": 1}, \"r\": {\"num\": 2}, \"type\": \"int\"}"
#guard reads "{\"binop\": \"+\", \"l\": {\"num\": 1}, \"r\": {\"num\": 2}}"
-- A missing key is refused.
#guard !reads "{\"binop\": \"+\", \"l\": {\"num\": 1}}"
-- An operator outside the node kind's set is refused.
#guard !reads "{\"binop\": \"^\", \"l\": {\"num\": 1}, \"r\": {\"num\": 2}}"
#guard !reads "{\"binop\": \"<\", \"l\": {\"num\": 1}, \"r\": {\"num\": 2}}"
#guard !reads "{\"cmp\": \"=<\", \"l\": {\"num\": 1}, \"r\": {\"num\": 2}}"
#guard !reads "{\"cmp\": \"+\", \"l\": {\"num\": 1}, \"r\": {\"num\": 2}}"
#guard reads "{\"cmp\": \"<=\", \"l\": {\"num\": 1}, \"r\": {\"num\": 2}}"
-- A call other than min, max and ceil is refused.
#guard !reads "{\"call\": \"floor\", \"args\": [{\"num\": 1}]}"
#guard !reads "{\"call\": \"clamp\", \"args\": [{\"num\": 1}, {\"num\": 2}]}"
#guard reads "{\"call\": \"max\", \"args\": [{\"num\": 1}, {\"num\": 2}]}"
-- `num` is a natural number; an ident is a non-empty path of non-empty names without `.`.
#guard !reads "{\"num\": -1}"
#guard !reads "{\"num\": 1.5}"
#guard !reads "{\"num\": \"4\"}"
#guard !reads "{\"ident\": []}"
#guard !reads "{\"ident\": [\"p.H\"]}"
#guard !reads "{\"ident\": [\"p\", \"\"]}"
#guard !reads "{\"ident\": \"p.H\"}"
#guard !reads "{\"disjoint\": [1]}"
#guard !reads "[{\"num\": 1}]"
-- An unknown ident is refused where it is evaluated; the device facts are not names any more.
#guard evalAt (.var "p.Q") 1 == none
#guard evalAt (.var "threadgroup_dim_y") 1 == none
#guard evalAt (.var "mlx_max_total_threads_per_threadgroup") 1 == none
#guard evalAt (.var "tgid") 1 == some 0

/-! ## The scope constant: measured by the probe kernel; the domains' literal is checked -/

-- The probe (MLX's RMS_LOOPED_LIMIT, admitted and translated) runs in the interpreter.
#guard (Binding.scopeLimit mlxRmsLoopedLimitProbe).toOption == some 4096

/-- The probe with every stored integer constant replaced by `n`. -/
def probeStoring (n : Nat) : Func :=
  { mlxRmsLoopedLimitProbe with blocks := mlxRmsLoopedLimitProbe.blocks.map fun b =>
      { b with insts := b.insts.map fun
        | (d, .store t (.int w _) p al) => (d, .store t (.int w n) p al)
        | x => x } }

#guard (Binding.scopeLimit (probeStoring 4000)).toOption == some 4000
-- A probe that stores nothing, or has another argument, fails closed.
#guard (Binding.scopeLimit { mlxRmsLoopedLimitProbe with blocks := mlxRmsLoopedLimitProbe.blocks.map fun b => { b with insts := #[] } }).toOption == none
#guard (Binding.scopeLimit { mlxRmsLoopedLimitProbe with argTypes := #["float"] }).toOption == none

def aligned (n : Nat) : Expr.Ex := .and [.cmp "<=" H (.num n), .cmp "==" (.binop "%" H (.num 4)) (.num 0)]
def tail (n : Nat) : Expr.Ex := .and [.cmp "<=" H (.num n), .cmp "!=" (.binop "%" H (.num 4)) (.num 0)]

#guard (Binding.domainLimit [.cmp ">" H (.num 4096), aligned 4096, tail 4096]).toOption == some 4096
#guard (Binding.domainLimit [.cmp ">" H (.num 5000), aligned 4096]).toOption == none
#guard (Binding.domainLimit [.cmp "==" (.binop "%" H (.num 4)) (.num 0)]).toOption == none
#guard (Binding.domainLimit [.cmp ">=" (.num 4096) H]).toOption == some 4096
-- The domain names the constant; other literals stay.
#guard (Binding.withScopeLimit 4096 (aligned 4096)).text == "((p.H <= scope_limit) && ((p.H % 4) == 0))"
#guard (Binding.withScopeLimit 4096 (.cmp "<=" H (.num 4095))).text == "(p.H <= 4095)"

/-! ## Pair ids and `Pair.family`: every pair once, named by its kernels -/

def ctorId (p : Pair) : String := ((reprStr p).splitOn ".").getLast!

#guard Binding.pairId qsRmsNormBf16.name mlxRmsLoopedBf16.name none == "qs_rms_norm_mlx_bf16__rms_loopedbfloat16"
#guard Binding.pairId qsRmsNormBf16.name mlxRmsSingleRowBf16.name none != Binding.pairId qsRmsNormBf16.name mlxRmsLoopedBf16.name none
#guard Gen.Pairs.Pair.family.all fun (p, fam) =>
  fam == "rms_norm" && ctorId p == Binding.pairId (qsFunc p).name (mlxFunc p).name none

-- Homology switch-arm rows: `<qs kernel>_op<N>__<mlx function>`.
#guard Binding.switchArm "qs_unary_bf16[op=0:exp]" == some 0
#guard Binding.switchArm "qs_unary_bf16[op=12:tanh]" == some 12
#guard Binding.switchArm "qs_rms_norm_mlx_bf16[path=looped]" == none
#guard Binding.pairId "qs_unary_bf16" "v_Expbfloat16bfloat16" (Binding.switchArm "qs_unary_bf16[op=0:exp]")
  == "qs_unary_bf16_op0__v_Expbfloat16bfloat16"
#guard Binding.pairId "qs_unary_bf16" "v_Expbfloat16bfloat16" (some 1) != "qs_unary_bf16_op0__v_Expbfloat16bfloat16"
-- The arm number is strict decimal followed by `:` (`resolve` refuses a key with `[op=` and no arm).
#guard Binding.switchArm "qs_unary_bf16[op=03:exp]" == none
#guard Binding.switchArm "qs_unary_bf16[op=1_0:exp]" == none
#guard Binding.switchArm "qs_unary_bf16[op=3]" == none
#guard Binding.switchArm "qs_unary_bf16[op=:exp]" == none

/-! ## Strict decimal numbers -/

#guard Input.strictNat? "0" == some 0
#guard Input.strictNat? "10" == some 10
#guard Input.strictNat? "4096" == some 4096
#guard Input.strictNat? "1_0" == none
#guard Input.strictNat? "003" == none
#guard Input.strictNat? "00" == none
#guard Input.strictNat? "" == none
#guard Input.strictNat? "+1" == none
#guard Input.strictNat? "-1" == none
#guard Input.strictNat? "1e3" == none
#guard Input.strictNat? " 1" == none
#guard Input.strictNat? "١" == none

-- One escape rule: a byte outside [A-Za-z0-9_] is `_x` and two lowercase hex digits.
#guard Binding.pairId "qs.k" "mlx-k" none == "qs_x2ek__mlx_x2dk"
#guard Binding.pairId "q«" "m" none == "q_xc2_xab__m"
#guard Binding.pairId "qs_k" "mlx_k" none == "qs_k__mlx_k"
#guard Binding.pairId "qs.k" "mlx-k" none != Binding.pairId "qs_k" "mlx_k" none

-- Duplicates and ids that do not start with a letter refuse the run.
#guard (Binding.checkPairIds ["a__b", "a__c"]).toOption.isSome
#guard (Binding.checkPairIds ["a__b", "a__b"]).toOption.isNone
#guard (Binding.checkPairIds ["a1__b"]).toOption.isSome
#guard (Binding.checkPairIds ["1a__b"]).toOption.isNone
#guard (Binding.checkPairIds [Binding.pairId "1qs" "m" none]).toOption.isNone
#guard (Binding.checkPairIds ["_a__b"]).toOption.isNone

open Lean Meta in
#eval show MetaM Unit from do
  let .inductInfo i ← getConstInfo ``Gen.Pairs.Pair | throwError "Pair is not an inductive type"
  let ctors := i.ctors.map (·.getString!)
  let listed := Gen.Pairs.Pair.family.map (ctorId ·.1)
  unless !ctors.isEmpty && listed.length == ctors.length && ctors.all (fun c => listed.count c == 1) do
    throwError "Pair.family does not list every pair once: {ctors} against {listed}"

/-! ## The device profile: `max_threads_per_group` measured on the device, or nothing -/

def profile (maxField prov : String) : String :=
  "{\"device_id\": \"d\", \"chip\": \"c\", \"gpu_family\": \"g\", \"driver_version\": \"v\"" ++ maxField ++
  ", \"provenance\": {\"max_threads_per_group\": \"" ++ prov ++ "\"}}"

def deviceOf (text : String) : Option Binding.Device :=
  (Lean.Json.parse text).toOption.bind (Binding.device · |>.toOption)

#guard (deviceOf (profile ", \"max_threads_per_group\": 512" "metal")).map (·.maxThreads) == some 512
#guard (deviceOf (profile ", \"max_threads_per_group\": 512" "catalog")).isNone
#guard (deviceOf (profile ", \"max_threads_per_group\": 512" "host")).isNone
#guard (deviceOf (profile "" "metal")).isNone
#guard (deviceOf (profile ", \"max_threads_per_group\": \"512\"" "metal")).isNone
#guard (deviceOf (profile ", \"max_threads_per_group\": 0" "metal")).isNone
#guard (deviceOf ((profile ", \"max_threads_per_group\": 512" "metal").replace "\"chip\": \"c\", " "")).isNone
-- At most 2^16.
#guard (deviceOf (profile ", \"max_threads_per_group\": 65536" "metal")).map (·.maxThreads) == some 65536
#guard (deviceOf (profile ", \"max_threads_per_group\": 65537" "metal")).isNone
#guard (match (Lean.Json.parse (profile ", \"max_threads_per_group\": 1000000" "metal")).toOption.map Binding.device with
  | some (.error e) => (e.splitOn "1000000").length > 1
  | _ => false)

/-! ## SHA-256 and the vendored set -/

def hexOf (s : String) : String := Sha256.hex s.toUTF8

#guard hexOf "" == "e3b0c44298fc1c149afbf4c8996fb92427ae41e4649b934ca495991b7852b855"
#guard hexOf "abc" == "ba7816bf8f01cfea414140de5dae2223b00361a396177a9cb410ff61f20015ad"
#guard hexOf "abcdbcdecdefdefgefghfghighijhijkijkljklmklmnlmnomnopnopq"
  == "248d6a61d20638b8e5c026930c3e6039a33ce45964ff2167f6ecedd419db06c1"
#guard hexOf "abd" != hexOf "abc"

/-- `Binding.vendored` accepts the folder. -/
def accepts (dir : System.FilePath) : IO Bool := (do discard <| Binding.vendored dir; pure true) <|> pure false

#eval show IO Unit from do
  let dir ← IO.FS.createTempDir
  for f in [exportFile, Binding.deviceFile, Binding.sumsFile] do
    IO.FS.writeBinFile (dir / f) (← IO.FS.readBinFile ("pairs" / f))
  unless ← accepts dir do throw (IO.userError "a copy of pairs/ was refused")
  -- The binding exports are the `<family>.parsed.json` files.
  unless (← Binding.bindingFiles dir).map (·.1) == ["rms_norm"] do throw (IO.userError "binding files")
  -- An unlisted JSON file is refused.
  IO.FS.writeFile (dir / "extra.json") "{}"
  if ← accepts dir then throw (IO.userError "an unlisted extra.json was accepted")
  -- A listed JSON file that is neither the device profile nor an export is refused.
  let sums ← IO.FS.readFile (dir / Binding.sumsFile)
  IO.FS.writeFile (dir / Binding.sumsFile) (sums ++ s!"{hexOf "{}"}  extra.json\n")
  unless ← accepts dir do throw (IO.userError "a listed extra.json was refused")
  let bindingOk ← (do discard <| Binding.bindingFiles dir; pure true) <|> pure false
  if bindingOk then throw (IO.userError "a binding file that is not an export was accepted")
  IO.FS.writeFile (dir / Binding.sumsFile) sums
  IO.FS.removeFile (dir / "extra.json")
  -- A listed file that differs is refused.
  let original ← IO.FS.readBinFile (dir / exportFile)
  IO.FS.writeBinFile (dir / exportFile) (original.push 10)
  if ← accepts dir then throw (IO.userError "a changed export was accepted")
  IO.FS.writeBinFile (dir / exportFile) original
  unless ← accepts dir do throw (IO.userError "the restored copy was refused")
  -- A listed file that is missing is refused.
  IO.FS.removeFile (dir / Binding.deviceFile)
  if ← accepts dir then throw (IO.userError "a missing device profile was accepted")
  IO.FS.removeDirAll dir

#eval show IO Unit from do
  let dir ← IO.FS.createTempDir
  let path := dir / Binding.deviceFile
  let reads : IO Bool := (do discard <| Binding.readDevice path; pure true) <|> pure false
  let absent := !(← reads)
  unless absent do throw (IO.userError "an absent device profile was read")
  IO.FS.writeFile path (profile ", \"max_threads_per_group\": 256" "metal")
  unless (← Binding.readDevice path).maxThreads == 256 do throw (IO.userError "device profile fixture")
  IO.FS.writeFile path (profile ", \"max_threads_per_group\": 256" "catalog")
  let refused := !(← reads)
  unless refused do throw (IO.userError "a catalog max_threads_per_group was read")
  -- A directory in the profile's place is not read.
  IO.FS.removeFile path
  IO.FS.createDir path
  let isDir := !(← reads)
  unless isDir do throw (IO.userError "a directory was read as the device profile")
  IO.FS.removeDirAll dir

-- Only regular files are read: a directory is refused, naming what it is.
#eval show IO Unit from do
  let msg ← try
      discard <| Input.readRegular "pairs"
      pure ""
    catch e => pure (toString e)
  unless (msg.splitOn "is a directory, not a regular file").length > 1 do
    throw (IO.userError s!"readRegular on a directory: `{msg}`")
  discard <| Input.readRegular ("pairs" / exportFile)

/-! ## The `lsize` bound: the device max and the kernels' declared limits -/

def withMax (f : Func) (m : Option Nat) : Func := { f with maxThreads := m }

#guard (Cases.lsizeBound 1024 qsRmsNormBf16 mlxRmsLoopedBf16).1 == 1024
#guard (Cases.lsizeBound 512 qsRmsNormBf16 mlxRmsLoopedBf16).1 == 512
#guard (Cases.lsizeBound 1024 (withMax qsRmsNormBf16 (some 256)) mlxRmsLoopedBf16).1 == 256
#guard (Cases.lsizeBound 1024 (withMax qsRmsNormBf16 (some 256)) (withMax mlxRmsLoopedBf16 (some 128))).1 == 128
#guard (Cases.lsizeBound 64 (withMax qsRmsNormBf16 (some 256)) mlxRmsLoopedBf16).1 == 64
#guard ((Cases.lsizeBound 1024 qsRmsNormBf16 mlxRmsLoopedBf16).2.splitOn "no declared limit: QS, MLX").length == 2

/-! ## Spread extraction: integer instruction constants, and their neighbours -/

def constFunc (i : Inst) : Func where
  name := "k"
  layout := Layout.llvmDefault
  params := #[{ ty := .int 32 }, { ty := .ptr 1 }]
  binds := #[.tid, .buffer 0 1 .readWrite]
  globals := #[]
  regNames := #["%0", "%1", "%2"]
  blocks := #[{ label := "%e", term := .retVoid, insts := #[(some 2, i)] }]

#guard Cases.around (Cases.intConsts (constFunc (.icmp .ult (.int 32) (.reg 0) (.int 32 37)))) == [36, 37, 38]
#guard Cases.around (Cases.intConsts (constFunc (.icmp .ult (.int 32) (.reg 0) (.int 32 40)))) == [39, 40, 41]
#guard Cases.intConsts (constFunc (.ibin .urem {} 32 (.reg 0) (.int 32 5))) == [5]
#guard Cases.intConsts (constFunc (.select (.int 32) (.int 1 1) (.int 32 3) (.reg 0))) == [3]
-- One-bit constants and address arithmetic are not shape constants.
#guard Cases.intConsts (constFunc (.icmp .eq (.int 1) (.reg 0) (.int 1 1))) == []
#guard Cases.intConsts (constFunc (.gep true .f32 (.reg 1) [(.int 64, .int 64 9)])) == []
#guard Cases.around [0] == [0, 1]

-- H takes every power of two up to four times the largest constant, and no larger value.
def siH (powMax : Nat) : Cases.SpreadInput :=
  { consts := [4], domainLits := [4096], lsizeMax := 1024, hCap := 4097, hPowMax := powMax, mCap := 1, align := 8, elemAlign := 2 }
#guard [1, 2, 4, 8, 16, 32, 64, 128, 256, 512, 1024, 2048, 4096, 8192, 16384].all ((Cases.candidates (siH 16384) "H").contains ·)
#guard ((Cases.candidates (siH 16384) "H").foldl max 0) == 16384
#guard !(Cases.candidates (siH 8192) "H").contains 16384
#guard (Cases.candidates (siH 16384) "lsize").foldl max 0 == 1024

/-! ## The launch-value vocabulary, on the vendored binding -/

open Lean (Json) in
/-- The vendored export, as JSON. -/
def exportJson : IO Json := do
  IO.ofExcept (Input.parseJson exportFile (← Input.readRegularText ("pairs" / exportFile)))

open Lean (Json) in
/-- The value at `path` (object keys, and array indices in decimal). -/
partial def getAt (j : Json) : List String → Option Json
  | [] => some j
  | k :: rest => match j with
    | .obj _ => (j.getObjVal? k).toOption.bind (getAt · rest)
    | .arr xs => (Input.strictNat? k >>= (xs[·]?)).bind (getAt · rest)
    | _ => none

open Lean (Json) in
/-- `j` with the value at `path` replaced by `v`, if the path exists. -/
partial def setAt (j : Json) : List String → Json → Option Json
  | [], v => some v
  | k :: rest, v => match j with
    | .obj _ => do pure (j.setObjVal! k (← setAt (← (j.getObjVal? k).toOption) rest v))
    | .arr xs => do
      let i ← Input.strictNat? k
      pure (.arr (xs.set! i (← setAt (← xs[i]?) rest v)))
    | _ => none

open Lean (Json) in
/-- `j` with the value at `path` changed by `f`; a path the export does not have fails the test. -/
def mutate (j : Json) (path : List String) (f : Json → Json) : IO Json := do
  let some old := getAt j path | throw (IO.userError s!"{path} is not in the export")
  let some j' := setAt j path (f old) | throw (IO.userError s!"{path} is not in the export")
  pure j'

open Lean (Json) in
/-- An object with key `old` renamed `new`. -/
def renameKey (old new : String) : Json → Json
  | .obj kvs => Json.mkObj (kvs.toList.map fun (k, v) => (if k == old then new else k, v))
  | j => j

open Lean (Json) in
def numJ (n : Nat) : Json := Json.mkObj [("num", (n : Json))]

open Lean (Json) in
def identJ (path : List String) : Json := Json.mkObj [("ident", Json.arr (path.map Json.str).toArray)]

open Lean (Json) in
def cmpJ (op : String) (l r : Json) : Json := Json.mkObj [("cmp", op), ("l", l), ("r", r)]

def alignedF32E := "qs_rms_norm_mlx_f32[path=single_row_aligned]"
def loopedE := "qs_rms_norm_mlx_bf16[path=looped]"
def alignedE := "qs_rms_norm_mlx_bf16[path=single_row_aligned]"
def tailE := "qs_rms_norm_mlx_bf16[path=single_row_tail]"

/-- What the extractor says of the QS-order kernels, in export order: `qs_rms_norm_bf16` has a
    `shufflevector`, `qs_rms_norm_f32` calls `@air.fma.f32`; neither is in the meaning table. -/
def refusedWhy : List String :=
  ["Unsupported: instruction in @qs_rms_norm_bf16", "UnknownCallee: @air.fma.f32 in @qs_rms_norm_f32"]

open Lean (Json) in
def resolveJson (j : Json) : IO Binding.Plan := IO.ofExcept (Binding.resolve "rms_norm" j Gen.kernels)

def refusals (p : Binding.Plan) : List String :=
  p.variants.filterMap fun | .error r => some r.reason | .ok _ => none

def contains (s sub : String) : Bool := (s.splitOn sub).length > 1

open Lean (Json) in
/-- Resolving the export with the value at `path` changed by `f` refuses every variant that used
    it, and at least one, naming `want`. -/
def expectRefused (j : Json) (path : List String) (f : Json → Json) (want : String) : IO Unit := do
  let rs := refusals (← resolveJson (← mutate j path f))
  unless !rs.isEmpty && rs.all (contains · want) do
    throw (IO.userError s!"changing {path}: expected every refusal to name `{want}`, got {rs}")

open Lean (Json) in
/-- Resolving the export with the value at `path` changed by `f` fails the run, naming `want`. -/
def expectRunFails (j : Json) (path : List String) (f : Json → Json) (want : String) : IO Unit := do
  match Binding.resolve "rms_norm" (← mutate j path f) Gen.kernels with
  | .ok _ => throw (IO.userError s!"changing {path}: the export resolved")
  | .error e => unless contains e want do throw (IO.userError s!"changing {path}: expected `{want}`, got {e}")

def pairPlan (plan : Binding.Plan) (p : Pair) : IO Binding.PairPlan :=
  match plan.pairs.find? (·.id == ctorId p) with
  | some q => pure q
  | none => throw (IO.userError s!"no pair {ctorId p}")

open Lean (Json) in
#eval show IO Unit from do
  let j ← exportJson
  let base ← IO.ofExcept (Binding.resolve "rms_norm" j Gen.kernels Gen.refusedKernels)
  unless (refusals base).isEmpty do throw (IO.userError s!"the vendored export has refusals: {refusals base}")
  -- Every entry of the export is a pair: the bf16 and f32 MLX-order entries resolve (10
  -- variants), the QS-order entries' kernels the extractor refused, and none is skipped.
  unless base.variants.length == 10 && base.skipped.isEmpty && base.scopeLimit == 4096 do
    throw (IO.userError s!"expected 10 variants, no skipped entry, scope 4096: {base.variants.length}, {base.skipped}")
  unless (base.pairs.map (·.id)) == [ctorId looped, ctorId single, ctorId loopedF32, ctorId singleF32] do
    throw (IO.userError s!"pairs: {base.pairs.map (·.id)}")
  unless (← pairPlan base single).variants.length == 4 && (← pairPlan base singleF32).variants.length == 2 do
    throw (IO.userError "single_row pairs: 4 (bf16) and 2 (f32) variants")
  -- Each pair's launch alignment is the largest its two kernels require (`Func.maxAlign`): 8 for
  -- the bf16 pairs, 4 for the f32 pairs.
  for (p, a) in [(looped, 8), (single, 8), (loopedF32, 4), (singleF32, 4)] do
    let pp ← pairPlan base p
    unless pp.align == a && pp.align == max (Binding.Func.maxAlign pp.qs.func) (Binding.Func.maxAlign pp.mlx.func) do
      throw (IO.userError s!"{ctorId p}: launch alignment {pp.align}, expected {a}")
  -- The generated pairs are exactly the resolved ones (Pair.family lists each once, above).
  unless (Gen.Pairs.Pair.family.map (ctorId ·.1)) == base.pairs.map (·.id) do
    throw (IO.userError s!"Gen.Pairs: {Gen.Pairs.Pair.family.map (ctorId ·.1)}")
  -- A pair whose kernel the extractor refused is UNSUPPORTED with the extractor's message, not
  -- skipped; without the refusal list the entry is only skipped.
  unless (Gen.refusedKernels.map (·.1)) == ["qs_rms_norm_bf16", "qs_rms_norm_f32"] do
    throw (IO.userError s!"refused kernels: {Gen.refusedKernels.map (·.1)}")
  let refusedIds := base.refusedPairs.map (·.1)
  unless refusedIds == ["qs_rms_norm_bf16__rmsbfloat16", "qs_rms_norm_f32__rmsfloat32"] do
    throw (IO.userError s!"refused pairs: {refusedIds}")
  unless base.refusedPairs.length == refusedWhy.length
      && (base.refusedPairs.zip refusedWhy).all fun ((_, _, why), want) =>
        contains why "UNSUPPORTED: extraction refused" && contains why want do
    throw (IO.userError s!"refusal messages: {base.refusedPairs}")
  let noList ← resolveJson j
  unless noList.refusedPairs.isEmpty && noList.skipped.length == 2 do
    throw (IO.userError s!"without the refusal list: {noList.refusedPairs}, {noList.skipped}")
  -- Element types come from the kernels' argument types (`air.arg_type_name`) and the export's
  -- dtype: every float buffer and constant buffer of the f32 pairs is f32, of the bf16 pairs bf16.
  let ftys (p : Binding.PairPlan) : List FTy := (p.variants.filterMap (·.toOption)).flatMap fun v =>
    (v.qsPlan.fills.toList ++ v.mlxPlan.fills.toList).filterMap fun
      | .floats _ t .. => some t
      | .lit _ t .. => some t
      | _ => none
  for (p, t) in [(single, FTy.bf16), (looped, .bf16), (singleF32, .f32), (loopedF32, .f32)] do
    let ts := ftys (← pairPlan base p)
    unless !ts.isEmpty && ts.all (· == t) do throw (IO.userError s!"{ctorId p}: element types {repr ts}")
  -- Another argument type in the QS f32 kernel's metadata changes the plan: `float` read as
  -- `bfloat` no longer matches MLX's `float` (weighted) or the export's dtype (unweighted).
  let retyped := Gen.kernels.map fun k =>
    if k.func.name == "qs_rms_norm_mlx_f32" then
      { k with func := { k.func with argTypes := k.func.argTypes.map fun t => if t == "float" then "bfloat" else t } }
    else k
  let rt ← IO.ofExcept (Binding.resolve "rms_norm" j retyped Gen.refusedKernels)
  let rrs := refusals rt
  unless rrs.length == 4 && rrs.all (contains · "element type") do
    throw (IO.userError s!"QS f32 kernel read as bfloat: {rrs}")
  -- The const_buffer dtype comes from the export through the dtype table: an unknown dtype is
  -- UNSUPPORTED, and a known dtype that is not the QS argument's element type is too.
  expectRefused j ["bindings", alignedF32E, "variants", "unweighted", "buffers", "w", "const_buffer", "dtype"]
    (fun _ => "half") "const_buffer dtype `half` is not in the dtype table"
  expectRefused j ["bindings", alignedE, "variants", "unweighted", "buffers", "w", "const_buffer", "dtype"]
    (fun _ => "float") "the const_buffer dtype is not the element type `bfloat` of QS `w`"
  expectRefused j ["bindings", alignedF32E, "variants", "unweighted", "buffers", "w", "const_buffer", "dtype"]
    (fun _ => "bfloat16_t") "the const_buffer dtype is not the element type `float` of QS `w`"
  unless base.source == "targets/bindings/rms_norm.json" && base.sourceSha.length == 64
      && base.homologyFamily == "norm_rope_softmax" do
    throw (IO.userError s!"source: {base.source} {base.sourceSha} {base.homologyFamily}")
  -- The export's family is a non-empty string; its source is the binding of the file's family;
  -- its source_sha256 is a sha256.
  expectRunFails j ["family"] (fun _ => (3 : Nat)) "`family` is not a string"
  expectRunFails j ["family"] (fun _ => Json.null) "`family` is not a string"
  expectRunFails j ["family"] (fun _ => "") "`family` is empty"
  expectRunFails j ["source"] (fun _ => "targets/bindings/layer_norm.json") "is not `targets/bindings/rms_norm.json`"
  expectRunFails j ["source_sha256"] (fun _ => "3afe") "is not a sha256"
  match Binding.resolve "layer_norm" j Gen.kernels with
  | .ok _ => throw (IO.userError "an export resolved under another file family")
  | .error e => unless contains e "the binding of the file's family `layer_norm`" do throw (IO.userError e)
  -- The export's trees are read as they are: the looped lsize_expr is the tree above.
  unless (getAt j ["bindings", loopedE, "launch_grid", "lsize_expr"] >>= (Expr.ofJson · |>.toOption)) == some lsizeTree do
    throw (IO.userError "the looped lsize_expr is not min(max(32 * ceil(p.H / 128), 32), 1024)")
  -- Domains that disagree on the scope constant are refused.
  expectRunFails j ["bindings", loopedE, "domain", "r"] (fun _ => numJ 5000) "different scope constants"
  -- The export's schema is closed: an unknown key at any level, another schema, or a tree with an
  -- unknown node kind, key, operator or call fails the run.
  expectRunFails j [] (·.setObjVal! "note" "x") "unknown key `note`"
  expectRunFails j ["schema"] (fun _ => "quicksilver/homology-binding-parsed/v2") "schema"
  expectRunFails j ["bindings", alignedE] (·.setObjVal! "note" "x") "unknown key `note`"
  expectRunFails j ["bindings", alignedE, "launch_grid"] (·.setObjVal! "threadgroup_dim_y" (numJ 1)) "unknown key `threadgroup_dim_y`"
  expectRunFails j ["bindings", alignedE, "variants", "weighted"] (·.setObjVal! "note" "x") "unknown key `note`"
  expectRunFails j ["bindings", alignedE, "variants", "weighted", "buffers", "w"] (·.setObjVal! "note" "x") "unknown key `note`"
  expectRunFails j ["bindings", alignedE, "variants", "unweighted", "buffers", "w", "const_buffer"] (·.setObjVal! "note" "x") "unknown key `note`"
  expectRunFails j ["bindings", alignedE, "builtins", "0"] (·.setObjVal! "note" "x") "unknown key `note`"
  expectRunFails j ["bindings", loopedE, "domain"] (fun d => Json.mkObj [("not", d)]) "unknown node"
  expectRunFails j ["bindings", loopedE, "domain"] (·.setObjVal! "note" "x") "unknown node"
  expectRunFails j ["bindings", loopedE, "domain", "cmp"] (fun _ => "=>") "cmp `=>`"
  expectRunFails j ["bindings", loopedE, "launch_grid", "lsize_expr", "call"] (fun _ => "clamp") "call `clamp`"
  expectRunFails j ["bindings", loopedE, "launch_grid", "lsize_expr", "args", "0", "args", "0", "r", "args", "0", "binop"]
    (fun _ => "//") "binop `//`"
  expectRunFails j ["bindings", alignedE, "variants", "weighted", "preconditions", "0", "l", "ident"]
    (fun _ => Json.arr #["p.has_weight"]) "ident segment"
  expectRunFails j ["bindings", alignedE, "variants", "weighted", "scalars", "eps"] (fun _ => "p.eps") "not an object"
  expectRunFails j ["bindings", alignedE, "variants", "weighted", "buffers", "x", "row_slice"]
    (fun _ => Json.mkObj [("expr", "tgid * p.H")]) "unknown node"
  -- A scalar outside the vocabulary.
  expectRefused j ["bindings", alignedE, "variants", "weighted", "scalars", "axis_size"]
    (fun x => Json.mkObj [("binop", "+"), ("l", x), ("r", numJ 1)]) "UNSUPPORTED: scalar expression `(p.H + 1)`"
  -- A struct member the metadata does not have.
  expectRefused j ["bindings", alignedE, "variants", "weighted", "scalars", "eps"]
    (fun _ => identJ ["p", "epsilon"]) "UNSUPPORTED: scalar expression `p.epsilon`"
  -- A binding argument the MLX metadata does not have.
  expectRefused j ["bindings", alignedE, "variants", "weighted", "scalars"] (renameKey "w_stride" "w_strides")
    "binding argument `w_strides` is not an MLX argument"
  -- A QS argument name the metadata does not have.
  expectRefused j ["bindings", alignedE, "variants", "weighted", "buffers", "out", "qs_param"] (fun _ => "y")
    "QS argument `out` has no binding"
  -- A builtin the kernel does not have under that name.
  expectRefused j ["bindings", alignedE, "builtins", "0", "mlx_param"] (fun _ => "group")
    "MLX argument `group` is not in the metadata"
  -- A row slice outside the vocabulary.
  expectRefused j ["bindings", alignedE, "variants", "weighted", "buffers", "x", "row_slice", "binop"] (fun _ => "+")
    "is not `tgid * p.<field>`"
  -- A const_buffer value that bf16 cannot hold exactly.
  let mut tenth := j
  for e in [loopedE, alignedE, tailE] do
    tenth ← mutate tenth ["bindings", e, "variants", "unweighted", "buffers", "w", "const_buffer", "value"]
      (fun _ => Json.num ⟨1, 1⟩)
  let rs := refusals (← resolveJson tenth)
  unless rs.length == 3 && rs.all (contains · "const_buffer value") do
    throw (IO.userError s!"const_buffer 0.1: {rs}")
  -- A switch-arm entry key gives the `_op<N>` pair id; a key with `[op=` and an arm number that is
  -- not strict decimal fails the run.
  let arm ← resolveJson (← mutate j ["bindings"] (renameKey loopedE "qs_rms_norm_mlx_bf16[op=3:looped]"))
  unless (arm.pairs.map (·.id)).contains "qs_rms_norm_mlx_bf16_op3__rms_loopedbfloat16" do
    throw (IO.userError s!"switch arm: {arm.pairs.map (·.id)}")
  for k in ["qs_rms_norm_mlx_bf16[op=03:looped]", "qs_rms_norm_mlx_bf16[op=0_3:looped]", "qs_rms_norm_mlx_bf16[op=3]"] do
    expectRunFails j ["bindings"] (renameKey loopedE k) "without a switch arm"
  -- Integers are below the signed bound of the widest integer type of the kernels (2^31 for
  -- i32): a literal or a const_buffer len of 2^31 is refused, naming the value and the bound;
  -- 2^31 - 1 is not.
  let i32Bound := "is not below 2^31 = 2147483648, the signed bound of i32"
  expectRefused j ["bindings", alignedE, "variants", "weighted", "scalars", "w_stride"] (fun _ => numJ (2 ^ 31))
    "literal 2147483648 in scalar"
  expectRefused j ["bindings", alignedE, "variants", "weighted", "scalars", "w_stride"] (fun _ => numJ (2 ^ 31))
    i32Bound
  expectRefused j ["bindings", tailE, "domain", "and", "1", "l", "r"] (fun _ => numJ (2 ^ 31))
    "literal 2147483648 in domain"
  expectRefused j ["bindings", alignedE, "variants", "weighted", "preconditions", "0", "r"] (fun _ => numJ (2 ^ 40))
    "literal 1099511627776 in precondition"
  expectRefused j ["bindings", alignedE, "variants", "unweighted", "buffers", "w", "const_buffer", "len"]
    (fun _ => ((2 ^ 31 : Nat) : Json)) s!"const_buffer len 2147483648 {i32Bound}"
  for (path, v) in [(["bindings", alignedE, "variants", "weighted", "scalars", "w_stride"], numJ (2 ^ 31 - 1)),
      (["bindings", alignedE, "variants", "unweighted", "buffers", "w", "const_buffer", "len"], ((2 ^ 31 - 1 : Nat) : Json))] do
    let rs := refusals (← resolveJson (← mutate j path fun _ => v))
    unless rs.isEmpty do throw (IO.userError s!"2^31 - 1 at {path} was refused: {rs}")
  -- The generator refuses a duplicate pair id.
  unless (Generate.pairsModule [base] "Gen.Kernels").toOption.isSome do throw (IO.userError "one plan refused")
  unless (Generate.pairsModule [base, base] "Gen.Kernels").toOption.isNone do throw (IO.userError "a duplicate pair id was generated")
  -- A probe that measures another constant than the domains state refuses every variant, naming both.
  let kernels := Gen.kernels.map fun k =>
    if k.func.name == Binding.scopeProbeKernel then { k with func := probeStoring 4000 } else k
  let other ← IO.ofExcept (Binding.resolve "rms_norm" j kernels)
  let ms := refusals other
  unless ms.length == 10 && ms.all (fun m => contains m "4096" && contains m "4000") && other.scopeLimit == 4000 do
    throw (IO.userError s!"probe mismatch: {ms}")
  -- Without the probe kernel there is no scope constant.
  match Binding.resolve "rms_norm" j (Gen.kernels.filter (·.func.name != Binding.scopeProbeKernel)) with
  | .ok _ => throw (IO.userError "resolved without the scope probe")
  | .error _ => pure ()

/-! ## Admission records: the scope probe's manifest row and source pin -/

def probePath := "admission/air/mlx_rms_looped_limit.mlxflags.ll"
def mlxPin := "266a9bd0145351e3c5f95b8341a576ca1d61f1b9"

#eval show IO Unit from do
  -- The extracted probe is recorded with its admitted module.
  unless Gen.kernelSources.lookup "mlxRmsLoopedLimitProbe" == some probePath do
    throw (IO.userError s!"kernel sources: {Gen.kernelSources}")
  let manifest ← Input.readRegularText "../admission/manifest.tsv"
  let pins ← Input.readRegularText "../admission/pins.tsv"
  let sha ← IO.ofExcept (Input.manifestSha manifest probePath)
  unless sha == Sha256.hex (← Input.readRegular (System.FilePath.mk ".." / probePath)) do
    throw (IO.userError "the probe module's bytes are not the manifest's")
  let pin ← IO.ofExcept (Input.pinOf pins probePath)
  unless pin == { repo := "ml-explore/mlx", commit := mlxPin, source := "mlx/backend/metal/kernels/defines.h" } do
    throw (IO.userError s!"pin: {repr pin}")
  -- The manifest row must be one four-field `pass` row.
  let row := s!"{sha}\tpass\t{probePath}\t-"
  unless contains manifest row do throw (IO.userError "the manifest row is not the expected text")
  for (bad, why) in [(manifest.replace row (row.replace "\tpass\t" "\tfail\t"), "a fail row"),
      (manifest ++ row ++ "\n", "two rows"), (manifest.replace row "", "no row"),
      (manifest.replace row (row.replace "\t-" ""), "three fields"),
      (manifest.replace row (row.replace sha (String.ofList (sha.toList.drop 1))), "a short sha256")] do
    if (Input.manifestSha bad probePath).toOption.isSome then throw (IO.userError s!"manifest with {why} accepted")
  -- The pin must be one four-field row with a full commit.
  let prow := s!"{probePath}\tml-explore/mlx\t{mlxPin}\tmlx/backend/metal/kernels/defines.h"
  unless contains pins prow do throw (IO.userError "the pins row is not the expected text")
  for (bad, why) in [(pins.replace prow (prow.replace mlxPin "266a9bd01"), "a short commit"),
      (pins.replace prow "", "no row"), (pins ++ prow ++ "\n", "two rows"),
      (pins.replace prow (prow.replace "\tmlx/backend/metal/kernels/defines.h" ""), "three fields"),
      (pins.replace prow (prow.replace "ml-explore/mlx" ""), "an empty repository")] do
    if (Input.pinOf bad probePath).toOption.isSome then throw (IO.userError s!"pins with {why} accepted")

/-! ## A mutated QS kernel is DIFFERENT, at the mutated instruction -/

/-- `f` with the operands of every `fmul` with two different operands swapped, and the
    locations of the swapped instructions. -/
def swapFmul (f : Func) : Func × List InstLoc :=
  let (blocks, locs) := f.blocks.toList.zipIdx.foldl (fun (bs, ls) (b, bi) =>
    let (insts, ls) := b.insts.toList.zipIdx.foldl (fun (is, ls) ((d, i), pc) =>
      match i with
      | .fbin .fmul t x y => if x != y then (is ++ [(d, .fbin .fmul t y x)], ls ++ [{ blk := bi, pc }]) else (is ++ [(d, i)], ls)
      | _ => (is ++ [(d, i)], ls)) ([], ls)
    (bs ++ [{ b with insts := insts.toArray }], ls)) ([], [])
  ({ f with blocks := blocks.toArray }, locs)

def mutated := swapFmul (qsFunc single)

/-- Locations of the nodes from the root of `t` along `path` (the root first). -/
def pathLocs : Diff.LT → List Nat → List (Option InstLoc)
  | .node _ l _, [] => [l]
  | .node _ l args, i :: p => match args[i]? with
    | some a => l :: pathLocs a p
    | none => [l]

/-- The first difference of the mutated QS kernel against MLX at `s` lies at or below a swapped
    `fmul`. -/
def atSwapped (s : Shape) : Bool :=
  let (f, locs) := mutated
  let ql := qsLaunch single s
  let ml := mlxLaunch single s
  let cmp := (Cases.writableSlots ql).zip (Cases.writableSlots ml)
  match Diff.firstDifference f (mlxFunc single) ql ml cmp with
  | some (.cell slot off (.term path _ _)) =>
    match (run Diff.Traced f ql.trace).run with
    | .ok mem => match mem[slot]? >>= (·.cells[off]?) with
      | some (.val _ (.flt _ t)) => (pathLocs t path).any fun l => l.any (locs.contains ·)
      | _ => false
    | .error _ => false
  | _ => false

#guard Equiv.check (qsFunc single) (mlxFunc single) (qsLaunch single s0) (mlxLaunch single s0)
#guard !mutated.2.isEmpty
#guard !Equiv.check mutated.1 (mlxFunc single) (qsLaunch single s0) (mlxLaunch single s0)
#guard atSwapped s0

-- The traced model erases to the free model.
#guard match (run Diff.Traced (qsFunc single) (qsLaunch single s0).trace).run, runFree (qsFunc single) (qsLaunch single s0) with
  | .ok a, .ok b => a.size == b.size && (a.toList.zip b.toList).all fun (r, r') =>
      r.cells.toList.map (fun | .val _ (.flt _ x) => some x.erase | _ => none) ==
      r'.cells.toList.map (fun | .val _ (.flt _ x) => some x | _ => none)
  | _, _ => false

def runnerOf (p : Pair) (f : Func) : Cases.Runner :=
  { qsFunc := f, mlxFunc := mlxFunc p, qsLaunch := qsLaunch p, mlxLaunch := mlxLaunch p, check := Equiv.check }

open Lean (Json) in
#eval show IO Unit from do
  let j ← exportJson
  let plan ← resolveJson j
  let sp ← pairPlan plan single
  let lp ← pairPlan plan looped
  -- The claimed scope of each pair is its entries' domains.
  unless Cases.inScope sp k0 s0 && !Cases.inScope sp k0 { s0 with H := 4097 } do throw (IO.userError "single_row scope")
  unless Cases.inScope lp k0 { s0 with H := 4097 } && !Cases.inScope lp k0 s0 do throw (IO.userError "looped scope")
  unless Cases.inScope sp k0 { s0 with H := 4095 } && Cases.inScope sp { k0 with scopeLimit := 4000 } { s0 with H := 3999 }
      && !Cases.inScope sp { k0 with scopeLimit := 4000 } { s0 with H := 4095 } do
    throw (IO.userError "the scope follows the scope constant")
  let o := Cases.run sp k0 (runnerOf single (qsFunc single)) s0
  unless o.verdict == .proved do throw (IO.userError s!"original: {o.verdict.name} {o.detail}")
  let m := Cases.run sp k0 (runnerOf single mutated.1) s0
  unless m.verdict == .different && contains m.detail "operand path" do
    throw (IO.userError s!"mutated: {m.verdict.name} {m.detail}")
  -- Two entries of one pair whose domains overlap are UNSUPPORTED, not a verdict on the kernels.
  let overlap ← pairPlan (← resolveJson (← mutate j ["bindings", tailE, "domain"]
    (fun _ => cmpJ "<=" (identJ ["p", "H"]) (numJ 4096)))) single
  let ov := Cases.run overlap k0 (runnerOf single (qsFunc single)) s0
  unless ov.verdict == .unsupported && contains ov.detail "binding domains overlap" do
    throw (IO.userError s!"overlap: {ov.verdict.name} {ov.detail}")
  -- A false precondition excludes the case; the same precondition, true, does not.
  let addPre (c : Json) : IO Json := mutate j ["bindings", alignedE, "variants", "weighted", "preconditions"]
    fun ps => match ps with | .arr xs => .arr (xs.push c) | x => x
  let pre ← pairPlan (← resolveJson (← addPre (cmpJ "<" (identJ ["tgid"]) (numJ 0)))) single
  let p := Cases.run pre k0 (runnerOf single (qsFunc single)) s0
  unless p.verdict == .excluded && contains p.detail "binding precondition false: (tgid < 0)" do
    throw (IO.userError s!"precondition: {p.verdict.name} {p.detail}")
  let preT ← pairPlan (← resolveJson (← addPre (cmpJ ">=" (identJ ["tgid"]) (numJ 0)))) single
  let pt := Cases.run preT k0 (runnerOf single (qsFunc single)) s0
  unless pt.verdict == .proved do throw (IO.userError s!"true precondition: {pt.verdict.name} {pt.detail}")
  -- An unknown ident is refused where it is evaluated: the former device facts are not names.
  let dev ← pairPlan (← resolveJson (← addPre (cmpJ "==" (identJ ["threadgroup_dim_y"]) (numJ 1)))) single
  let d := Cases.run dev k0 (runnerOf single (qsFunc single)) s0
  unless d.verdict == .unsupported && contains d.detail "name `threadgroup_dim_y`" do
    throw (IO.userError s!"unknown ident: {d.verdict.name} {d.detail}")
  let unk ← pairPlan (← resolveJson (← mutate j ["bindings", alignedE, "domain", "and", "1", "l", "l", "ident"]
    (fun _ => Json.arr #["p", "Q"]))) single
  let u := Cases.run unk k0 (runnerOf single (qsFunc single)) s0
  unless u.verdict == .unsupported && contains u.detail "`p.Q`" do
    throw (IO.userError s!"unknown ident in a domain: {u.verdict.name} {u.detail}")
  -- A domain that does not evaluate makes the shape a case, UNSUPPORTED and naming the domain; it
  -- is not counted outside the claimed scope. (No other domain of the pair holds at either shape.)
  unless Cases.inScope unk k0 s0 && contains u.detail "domain ((p.H <= scope_limit) && ((p.Q % 4) == 0))" do
    throw (IO.userError s!"a domain that does not evaluate: in scope {Cases.inScope unk k0 s0}, {u.detail}")
  let byZero ← pairPlan (← resolveJson (← mutate j ["bindings", tailE, "domain", "and", "1", "l"]
    (fun _ => Json.mkObj [("binop", "/"), ("l", identJ ["p", "H"]), ("r", numJ 0)]))) single
  let bz := Cases.run byZero k0 (runnerOf single (qsFunc single)) { s0 with H := 4097 }
  unless Cases.inScope byZero k0 { s0 with H := 4097 } && bz.verdict == .unsupported
      && contains bz.detail "division by zero" && contains bz.detail "(p.H / 0)" do
    throw (IO.userError s!"a domain dividing by zero: {bz.verdict.name} {bz.detail}")
  -- A domain that evaluates to false everywhere is outside the claimed scope, as before.
  unless !Cases.inScope sp k0 { s0 with H := 4097 } && (Cases.scopeOf sp k0 { s0 with H := 4097 }).toOption == some false do
    throw (IO.userError "outside the claimed scope")
  -- A const_buffer longer than the case's float buffers (M * H elements) is UNSUPPORTED, naming
  -- both; one as long is not refused for its length.
  let unweighted : Shape := { s0 with has_weight := 0 }
  for (len, refused) in [(257, true), (256, false), (1, false)] do
    let cb ← pairPlan (← resolveJson (← mutate j ["bindings", alignedE, "variants", "unweighted", "buffers", "w",
      "const_buffer", "len"] fun _ => (len : Json))) single
    let c := Cases.run cb k0 (runnerOf single (qsFunc single)) unweighted
    let named := c.verdict == .unsupported && contains c.detail s!"const_buffer len {len} is above 256"
    unless named == refused do
      throw (IO.userError s!"const_buffer len {len}: {c.verdict.name} {c.detail}")
  -- A tgid outside the binding's grid is excluded too.
  let t := Cases.run sp k0 (runnerOf single (qsFunc single)) { s0 with tgid := 1 }
  unless t.verdict == .excluded do throw (IO.userError s!"tgid = M: {t.verdict.name} {t.detail}")
  -- A runner whose MLX kernel is not the binding variant's is UNSUPPORTED.
  let wrong := Cases.run sp k0 { runnerOf single (qsFunc single) with mlxFunc := mlxFunc looped } s0
  unless wrong.verdict == .unsupported && contains wrong.detail "generated mlxFunc gives" do
    throw (IO.userError s!"MLX kernel mismatch: {wrong.verdict.name} {wrong.detail}")
  -- A runner whose QS kernel is not the binding variant's is UNSUPPORTED.
  let wrongQs := Cases.run sp k0 (runnerOf single (qsFunc singleF32)) s0
  unless wrongQs.verdict == .unsupported
      && contains wrongQs.detail "generated qsFunc gives qs_rms_norm_mlx_f32, the binding qs_rms_norm_mlx_bf16" do
    throw (IO.userError s!"QS kernel mismatch: {wrongQs.verdict.name} {wrongQs.detail}")

-- has_weight takes 0 and 1 only.
#guard Cases.candidates (siH 16384) "has_weight" == [0, 1]

/-! ## `theorems.json` agrees with the generated theorems and the report -/

open Lean Meta in
/-- A natural-number literal as elaborated (`OfNat.ofNat Nat n _` or a raw literal). -/
def natLit? : Lean.Expr → Option Nat
  | .lit (.natVal n) => some n
  | .app (.app (.app (.const ``OfNat.ofNat _) _) (.lit (.natVal n))) _ => some n
  | _ => none

def shapeOf? (j : Lean.Json) : Option Shape :=
  Shape.fieldNames.foldlM (fun s f => (j.getObjValAs? Nat f).toOption.map (s.set f ·)) default

open Lean Meta in
/-- The generated theorems: every constant of a `Gen.Proofs.*` module whose type is a
    `Gen.Pairs.PairClaim`. -/
def generatedTheorems : MetaM (List Name) := do
  let env ← getEnv
  let mut out : List Name := []
  for (m, d) in env.header.moduleNames.toList.zip env.header.moduleData.toList do
    if (`Gen.Proofs).isPrefixOf m then
      for n in d.constNames do
        if let some ci := env.find? n then
          if ci.type.getAppFn.constName? == some ``Gen.Pairs.PairClaim then out := out ++ [n]
  pure out

open Lean Meta in
/-- Problems of a manifest's rows: each row is `{name, module}`; its theorem is in that module and
    has type `Gen.Pairs.PairClaim .<pair> ⟨n₁, …, n₆⟩` with Nat literals; and the rows, the
    generated theorems and the report's PROVED cases correspond one to one. -/
def manifestProblems (rows : List Json) (report : Json) : MetaM (List String) := do
  let env ← getEnv
  let cases := (report.getObjValAs? (Array Json) "cases").toOption.getD #[]
  if rows.isEmpty then return ["no theorems"]
  let mut out : List String := []
  let mut claimed : List (String × Shape) := []
  let names := rows.map fun r => (r.getObjValAs? String "name").toOption.getD ""
  for n in names do
    if names.count n > 1 then out := out ++ [s!"{n}: listed {names.count n} times"]
  for n in ← generatedTheorems do
    unless names.contains n.toString do out := out ++ [s!"{n}: a generated theorem the manifest does not list"]
  for r in rows do
    let get (k : String) : String := (r.getObjValAs? String k).toOption.getD ""
    let name := get "name"
    match r with
    | .obj kvs => if kvs.toList.map (·.1) != ["module", "name"] then out := out ++ [s!"{name}: keys other than name and module"]
    | _ => out := out ++ ["a row is not an object"]
    let some ci := env.find? name.toName | out := out ++ [s!"{name}: no such theorem"]; continue
    let ty ← instantiateMVars ci.type
    let args := ty.getAppArgs
    unless ty.getAppFn.constName? == some ``Gen.Pairs.PairClaim && args.size == 2 do
      out := out ++ [s!"{name}: type is not Gen.Pairs.PairClaim"]; continue
    let pair := match args[0]!.constName? with
      | some n => n.getString!
      | none => ""
    let sargs := args[1]!.getAppArgs.toList.filterMap natLit?
    match args[1]!.getAppFn.constName?, sargs with
    | some ``Llvmlean.Shape.mk, [h, m, l, t, w, x] =>
      let s : Shape := ⟨h, m, l, t, w, x⟩
      claimed := claimed ++ [(pair, s)]
      let proved := cases.any fun c =>
        (c.getObjValAs? String "pair").toOption == some pair &&
        ((c.getObjVal? "shape").toOption.bind shapeOf?) == some s &&
        (c.getObjValAs? String "verdict").toOption == some "PROVED"
      unless proved do out := out ++ [s!"{name}: no PROVED case of {pair} at {s.fields} in the report"]
    | _, _ => out := out ++ [s!"{name}: shape is not six Nat literals"]
    let modName := (env.getModuleIdxFor? ci.name).bind fun i => env.header.moduleNames[i.toNat]?
    if modName.map (·.toString) != some (get "module") then
      out := out ++ [s!"{name}: module {modName} against {get "module"}"]
  for c in cases do
    if (c.getObjValAs? String "verdict").toOption == some "PROVED" then
      let pair := (c.getObjValAs? String "pair").toOption.getD ""
      let s := (c.getObjVal? "shape").toOption.bind shapeOf?
      let n := (claimed.filter fun (p, t) => p == pair && some t == s).length
      unless n == 1 do out := out ++ [s!"PROVED case of {pair} at {s.map (·.fields)}: {n} theorems"]
  pure out

/-- A theorem that is not a pair claim, for the manifest check. -/
theorem notAClaim : True := trivial

def hasProblem (ps : List String) (sub : String) : Bool := ps.any fun p => (p.splitOn sub).length > 1

open Lean Meta in
#eval show MetaM Unit from do
  let j ← IO.ofExcept (Input.parseJson "theorems.json" (← Input.readRegularText "theorems.json"))
  let report ← IO.ofExcept (Input.parseJson "l5-report.json" (← Input.readRegularText "l5-report.json"))
  let rows := ((j.getObjValAs? (Array Json) "theorems").toOption.getD #[]).toList
  -- The report's scope-constant source is the probe's pin and admitted module.
  let reportPairs := ((report.getObjValAs? (Array Json) "pairs").toOption.getD #[]).toList
  let run := reportPairs.filter fun p => (p.getObjVal? "counts").toOption.isSome
  let srcs := run.map fun p =>
    ((p.getObjVal? "scope_constant").bind (·.getObjValAs? String "source")).toOption.getD ""
  unless !srcs.isEmpty && srcs.all (fun s => contains s mlxPin && contains s probePath && contains s "ml-explore/mlx") do
    throwError "scope-constant sources: {srcs}"
  -- Every generated pair has counts in the report, and every pair whose kernel the extractor
  -- refused is there as UNSUPPORTED with the extractor's message.
  let str (p : Json) (k : String) : String := (p.getObjValAs? String k).toOption.getD ""
  unless (run.map (str · "pair")) == Gen.Pairs.Pair.family.map (ctorId ·.1) do
    throwError "report pairs with counts: {run.map (str · "pair")}"
  -- The spread used each pair's own launch alignment: 8 for the bf16 pairs, 4 for the f32 pairs.
  let aligns := run.map fun p => (p.getObjValAs? Nat "launch_alignment").toOption
  unless aligns == [some 8, some 8, some 4, some 4] do throwError "report launch alignments: {aligns}"
  let unsup := reportPairs.filter fun p => str p "verdict" == "UNSUPPORTED"
  unless (unsup.map (str · "pair")) == ["qs_rms_norm_bf16__rmsbfloat16", "qs_rms_norm_f32__rmsfloat32"]
      && unsup.length == refusedWhy.length
      && (unsup.zip refusedWhy).all (fun (p, want) => contains (str p "reason") want)
      && unsup.all (fun p => contains (str p "reason") "extraction refused" && !contains (str p "reason") "//") do
    throwError "UNSUPPORTED pairs in the report: {unsup.map (·.compress)}"
  let ps ← manifestProblems rows report
  unless ps.isEmpty do throwError "theorems.json: {ps}"
  unless (← generatedTheorems).length == rows.length do throwError "the generated theorems are not the rows"
  -- No rows at all.
  unless (← manifestProblems [] report) == ["no theorems"] do throwError "an empty manifest was not refused"
  -- A missing row, and a repeated row, are refused.
  unless hasProblem (← manifestProblems rows.tail report) "does not list" do throwError "a missing row was not caught"
  unless hasProblem (← manifestProblems (rows.head! :: rows) report) "listed 2 times" do throwError "a repeated row was not caught"
  -- A row naming a theorem whose type is not a pair claim is refused.
  let other := Json.mkObj [("module", "L5Test"), ("name", "L5Test.notAClaim")]
  unless hasProblem (← manifestProblems (rows ++ [other]) report) "type is not Gen.Pairs.PairClaim" do
    throwError "a theorem of another type was not caught"
  -- Mutations of one row, or of the report, must each be caught.
  let row := rows.head!
  for (k, v) in [("module", "Gen.Pairs"), ("name", "rms_norm_none"), ("proved_shape", "H=1")] do
    if (← manifestProblems (rows.tail ++ [row.setObjVal! k (Json.str v)]) report).isEmpty then
      throwError "theorems.json mutation {k} := {v} was not caught"
  let cases := (report.getObjValAs? (Array Json) "cases").toOption.getD #[]
  let demoted := Json.mkObj [("cases", Json.arr (cases.map fun c =>
    if (c.getObjValAs? String "verdict").toOption == some "PROVED" then c.setObjVal! "verdict" (Json.str "DIFFERENT") else c))]
  unless hasProblem (← manifestProblems rows demoted) "no PROVED case" do
    throwError "a theorem without a PROVED case was not caught"
  -- A PROVED case without its theorem is refused.
  let extra := Json.mkObj [("cases", Json.arr (cases.push (Json.mkObj [("pair", "qs_rms_norm_mlx_bf16__rmsbfloat16"),
    ("verdict", "PROVED"), ("shape", Json.mkObj (({ s0 with H := 3 } : Shape).fields.map fun (n, v) => (n, (v : Json))))])))]
  unless hasProblem (← manifestProblems rows extra) "0 theorems" do throwError "a PROVED case without a theorem was not caught"

end L5Test
