/-
  Tests of the claim generator. Each rule has a test, and a mutation that must change its
  result: the typed inputs (schema, fields and constructors are compile errors), the builtin
  table and the builtin names of an entry, the launch region, the scope constant and its
  admission records, pair ids and `Pair.family`, strict decimal numbers, regular-file reads, the
  vendored set, the device profile and the `lsize` bound, integer and `const_buffer` bounds, the
  claimed scope (and domains that do not evaluate), spread extraction, the launch-value
  vocabulary, the verdict and location of a mutated kernel, and the agreement of the manifest
  rows (`Gen.Manifest`) with the generated theorems and the report's cases (`Gen.Report`).
  `test-lean.sh` tests the command-line numbers and a symlink, a FIFO and a directory in place of
  each vendored input. Nothing here reads JSON.
-/
import Llvmlean
import Vendored
import Gen.Pairs
import Gen.Proofs.All
import Gen.Manifest
import Gen.Report

open Llvmlean
open Gen.Pairs (Pair qsFunc mlxFunc qsLaunch mlxLaunch)

namespace L5Test

def single : Pair := .qs_rms_norm_mlx_bf16__rmsbfloat16
def looped : Pair := .qs_rms_norm_mlx_bf16__rms_loopedbfloat16

def s0 : Shape := { H := 256, M := 1, lsize := 64, tgid := 0, has_weight := 1, x_align := 0 }

def k0 : Cases.Consts := { scopeLimit := 4096 }

/-- The builtin names of the RMSNorm MLX-order entries' QS kernel. -/
def names0 : List (String × Bind) := [("tgid", .tgid), ("lsize", .lsize)]

/-- The vendored binding export module. -/
def exportFile : String := "RmsNorm.lean"

/-! ## The typed inputs: the compiler is the reader -/

-- A duplicate field, an unknown field and an unknown constructor are compile errors.
/--
error: field `chip` has already been specified
-/
#guard_msgs in
example : Binding.Device := { Vendored.device with chip := "a", chip := "b" }

/--
error: `note` is not a field of structure `Binding.Device`
-/
#guard_msgs in
example : Binding.Device := { Vendored.device with note := "x" }

/--
error: Unknown constant `Llvmlean.Binding.Origin.measured`

Note: Inferred this name from the expected resulting type of `.measured`:
  Binding.Origin
-/
#guard_msgs in
example : Binding.Device := { Vendored.device with maxThreadsPerGroupOrigin := .measured }

-- `Vendored` checks each module's schema with `rfl`: the vendored schema checks, another does
-- not elaborate.
example : Bindings.RmsNorm.exported.schema = Binding.exportSchema := rfl
example : True := by
  fail_if_success
    have : ({ Bindings.RmsNorm.exported with schema := "quicksilver/homology-binding-parsed/v1" } : Binding.Export).schema
      = Binding.exportSchema := rfl
  trivial
example : True := by
  fail_if_success
    have : ({ Vendored.device with schema := "quickdevice/probe-lean/v0" } : Binding.Device).schema
      = Binding.deviceSchema := rfl
  trivial

-- A float is its exact bit pattern: -0.0 keeps its sign.
#guard (Binding.FloatBits.bf16 0x8000).bits == 0x8000 && (Binding.FloatBits.f32 0x80000000).bits == 0x80000000
#guard (Binding.FloatBits.bf16 0x3F80).fty == .bf16 && (Binding.FloatBits.f32 0x3F800000).fty == .f32

/-! ## Binding trees: the closed vocabulary, evaluated -/

def H : Expr.Ex := .var "p.H"
def lsizeTree : Expr.Ex :=
  .call .min [.call .max [.binop .mul (.num 32) (.call .ceil [.binop .div H (.num 128)]), .num 32], .num 1024]

def evalAt (e : Expr.Ex) (h : Nat) : Option Nat :=
  (Expr.evalNat (Cases.env k0 names0 { s0 with H := h }) Cases.noDisjoint e).toOption

#guard evalAt lsizeTree 256 == some 64
#guard evalAt lsizeTree 200 == some 64
#guard evalAt lsizeTree 129 == some 64
#guard evalAt lsizeTree 128 == some 32
#guard evalAt lsizeTree 4352 == some 1024
#guard evalAt (.binop .div H (.num 128)) 256 == some 2
#guard evalAt (.binop .div H (.num 128)) 200 == none
#guard evalAt (.binop .add (.var "scope_limit") (.num 1)) 0 == some 4097
#guard evalAt (.neg (.num 3)) 0 == none
#guard evalAt (.binop .add (.neg (.num 3)) (.num 4)) 0 == some 1
-- `%` by a positive divisor is floor mod (Python's), also for a negative dividend; a negative
-- divisor is refused, naming the expression, and so is a zero one.
#guard evalAt (.binop .mod H (.num 4)) 6 == some 2
#guard evalAt (.binop .mod (.neg (.num 3)) (.num 4)) 0 == some 1
#guard evalAt (.binop .mod H (.neg (.num 4))) 6 == none
#guard evalAt (.binop .mod H (.num 0)) 6 == none
#guard match Expr.eval (Cases.env k0 names0 { s0 with H := 6 }) Cases.noDisjoint (.binop .mod H (.neg (.num 4))) with
  | .error m => m == "% by a negative divisor in (p.H % -4)"
  | .ok _ => false
#guard (Expr.toLean (Generate.fieldLean 4096 names0)
    (.and [.cmp .le H (.var "scope_limit"), .cmp .eq (.binop .mod H (.num 4)) (.num 0)])).toOption
  == some "((decide (s.H <= 4096)) && ((s.H % 4) == 0))"
#guard (Expr.toLean (Generate.fieldLean 4096 names0) (.cmp .gt (.binop .sub H (.num 1)) (.num 0))).toOption.isNone
-- An unknown name is refused where it is evaluated; the device facts are not names.
#guard evalAt (.var "p.Q") 1 == none
#guard evalAt (.var "threadgroup_dim_y") 1 == none
#guard evalAt (.var "mlx_max_total_threads_per_threadgroup") 1 == none
#guard evalAt (.var "tgid") 1 == some 0

/-! ## Builtins: one table, read by role -/

/-- The scope atom of the MLX-order single-row entries. -/
def atom : Expr.Ex := .cmp .ge (.binop .mul (.var "lsize") (.num 4)) H

def evalNames (names : List (String × Bind)) (e : Expr.Ex) (s : Shape) : Option Nat :=
  (Expr.evalNat (Cases.env k0 names s) Cases.noDisjoint e).toOption

-- An entry's builtin names are the QS arguments its rows name, with the role's `Bind`.
#guard Binding.builtinNames [
    { role := "threads_per_threadgroup", qsParam := some "threads", mlxParam := none },
    { role := "threadgroup_position_in_grid", qsParam := some "g", mlxParam := some "gid" },
    { role := "thread_in_threadgroup", qsParam := some "tid", mlxParam := some "lid" },
    { role := "no_such_role", qsParam := some "x", mlxParam := none }]
  == [("threads", .lsize), ("g", .tgid), ("tid", .tid)]
-- A builtin is the shape field of its role, under the name its row gives it; the role decides,
-- not the name; a name with no row, or a role without a shape field, is refused.
#guard evalNames [("threads", .lsize)] (.var "threads") { s0 with lsize := 96 } == some 96
#guard evalNames [("g", .tgid)] (.var "g") { s0 with M := 3, tgid := 2 } == some 2
#guard evalNames [("lsize", .tgid)] (.var "lsize") s0 == some 0
#guard evalNames [] (.var "lsize") s0 == none
#guard evalNames [] (.var "tgid") s0 == none
#guard evalNames [("tid", .tid)] (.var "tid") s0 == none
#guard (Expr.evalBool (Cases.env k0 names0 { s0 with lsize := 64 }) Cases.noDisjoint atom).toOption == some true
#guard (Expr.evalBool (Cases.env k0 names0 { s0 with lsize := 63 }) Cases.noDisjoint atom).toOption == some false
-- The generated launch renders a builtin as its shape field.
#guard (Expr.toLean (Generate.fieldLean 4096 names0) atom).toOption == some "(decide ((s.lsize * 4) >= s.H))"
#guard (Expr.toLean (Generate.fieldLean 4096 []) atom).toOption.isNone
-- The launch region drops the atoms that read a builtin, and nothing else.
#guard Cases.dropBuiltinAtoms names0 (.and [.cmp .le H (.num 4096), atom]) == .and [.cmp .le H (.num 4096)]
#guard Cases.dropBuiltinAtoms names0 atom == .and []
#guard Cases.dropBuiltinAtoms names0 (.cmp .gt H (.num 4096)) == .cmp .gt H (.num 4096)
#guard Cases.dropBuiltinAtoms [] (.and [atom]) == .and [atom]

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

def aligned (n : Nat) : Expr.Ex := .and [.cmp .le H (.num n), .cmp .eq (.binop .mod H (.num 4)) (.num 0)]
def tail (n : Nat) : Expr.Ex := .and [.cmp .le H (.num n), .cmp .ne (.binop .mod H (.num 4)) (.num 0)]

#guard (Binding.domainLimit [.cmp .gt H (.num 4096), aligned 4096, tail 4096]).toOption == some 4096
#guard (Binding.domainLimit [.cmp .gt H (.num 5000), aligned 4096]).toOption == none
#guard (Binding.domainLimit [.cmp .eq (.binop .mod H (.num 4)) (.num 0)]).toOption == none
#guard (Binding.domainLimit [.cmp .ge (.num 4096) H]).toOption == some 4096
-- The scope atom states no scope constant.
#guard (Binding.domainLimit [.cmp .gt H (.num 4096), .and [.cmp .le H (.num 4096), atom]]).toOption == some 4096
-- The domain names the constant; other literals stay.
#guard (Binding.withScopeLimit 4096 (aligned 4096)).text == "((p.H <= scope_limit) && ((p.H % 4) == 0))"
#guard (Binding.withScopeLimit 4096 (.cmp .le H (.num 4095))).text == "(p.H <= 4095)"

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
  unless ctors.length == 2 && listed.length == ctors.length && ctors.all (fun c => listed.count c == 1) do
    throwError "Pair.family does not list every pair once: {ctors} against {listed}"

/-! ## The device profile: `max_threads_per_group` measured on the device, or nothing -/

def dev0 : Binding.Device := Vendored.device

def maxOf (d : Binding.Device) : Option Nat := (Binding.deviceMaxThreads d).toOption

#guard dev0.deviceId == "apple-m5-max" && dev0.chip == "Apple M5 Max" && maxOf dev0 == some 1024
#guard maxOf { dev0 with maxThreadsPerGroup := 512 } == some 512
#guard maxOf { dev0 with maxThreadsPerGroupOrigin := .catalog } == none
#guard maxOf { dev0 with maxThreadsPerGroupOrigin := .host } == none
#guard maxOf { dev0 with maxThreadsPerGroupOrigin := .declared } == none
#guard maxOf { dev0 with maxThreadsPerGroup := 0 } == none
-- At most 2^16.
#guard maxOf { dev0 with maxThreadsPerGroup := 65536 } == some 65536
#guard maxOf { dev0 with maxThreadsPerGroup := 65537 } == none
#guard (match Binding.deviceMaxThreads { dev0 with maxThreadsPerGroup := 1000000 } with
  | .error e => (e.splitOn "1000000").length > 1
  | .ok _ => false)
#guard (match Binding.deviceMaxThreads { dev0 with maxThreadsPerGroupOrigin := .catalog } with
  | .error e => (e.splitOn "provenance `catalog`, not `metal`").length > 1
  | .ok _ => false)

/-! ## SHA-256 and the vendored set -/

def hexOf (s : String) : String := Sha256.hex s.toUTF8

#guard hexOf "" == "e3b0c44298fc1c149afbf4c8996fb92427ae41e4649b934ca495991b7852b855"
#guard hexOf "abc" == "ba7816bf8f01cfea414140de5dae2223b00361a396177a9cb410ff61f20015ad"
#guard hexOf "abcdbcdecdefdefgefghfghighijhijkijkljklmklmnlmnomnopnopq"
  == "248d6a61d20638b8e5c026930c3e6039a33ce45964ff2167f6ecedd419db06c1"
#guard hexOf "abd" != hexOf "abc"

-- An export's family and module file come from its source, `targets/bindings/<family>.json`.
#guard (Binding.familyOf "targets/bindings/rms_norm.json").toOption == some "rms_norm"
#guard ["targets/bindings/sub/x.json", "targets/x.json", "targets/bindings/x.yaml", "targets/bindings/.json",
    "targets/bindings/Rms.json", "/targets/bindings/x.json", "targets/bindings/x.json.json"].all
  fun s => (Binding.familyOf s).toOption.isNone
#guard Binding.moduleFile "rms_norm" == "RmsNorm.lean"
#guard (Binding.inputFiles Vendored.exports).toOption == some ["RmsNorm.lean", "Device.lean"]

/-- `Binding.vendored` accepts the folder. -/
def accepts (dir : System.FilePath) : IO Bool := (do discard <| Binding.vendored dir; pure true) <|> pure false

/-- `Binding.loadPlans` accepts the folder against the compiled inputs. -/
def loads (dir : System.FilePath) (exports : List Binding.Export := Vendored.exports) : IO Bool :=
  (do discard <| Binding.loadPlans dir exports Gen.kernels; pure true) <|> pure false

#eval show IO Unit from do
  let dir ← IO.FS.createTempDir
  for f in [exportFile, Binding.deviceFile, Binding.sumsFile] do
    IO.FS.writeBinFile (dir / f) (← IO.FS.readBinFile ("pairs" / f))
  unless ← accepts dir do throw (IO.userError "a copy of pairs/ was refused")
  unless ← loads dir do throw (IO.userError "a copy of pairs/ does not load")
  -- The folder must be the modules the compiled inputs come from: an export with another family
  -- does not load against it.
  if ← loads dir [{ Bindings.RmsNorm.exported with source := "targets/bindings/layer_norm.json" }] then
    throw (IO.userError "an export of another family loaded against RmsNorm.lean")
  -- A README is not an input.
  IO.FS.writeFile (dir / "README.md") "notes"
  unless ← accepts dir do throw (IO.userError "a README was refused")
  -- An unlisted file of any name is refused.
  for extra in ["Extra.lean", "extra.json", "notes.txt"] do
    IO.FS.writeFile (dir / extra) "{}"
    if ← accepts dir then throw (IO.userError s!"an unlisted {extra} was accepted")
    IO.FS.removeFile (dir / extra)
  -- A listed file that is not an input module passes the sums but does not load.
  let sums ← IO.FS.readFile (dir / Binding.sumsFile)
  IO.FS.writeFile (dir / "Extra.lean") "{}"
  IO.FS.writeFile (dir / Binding.sumsFile) (sums ++ s!"{hexOf "{}"}  Extra.lean\n")
  unless ← accepts dir do throw (IO.userError "a listed Extra.lean was refused")
  if ← loads dir then throw (IO.userError "a vendored file that is not an input module loaded")
  IO.FS.writeFile (dir / Binding.sumsFile) sums
  IO.FS.removeFile (dir / "Extra.lean")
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
-- has_weight takes 0 and 1 only.
#guard Cases.candidates (siH 16384) "has_weight" == [0, 1]

/-! ## The launch-value vocabulary, on the vendored binding -/

def ex0 : Binding.Export := Bindings.RmsNorm.exported

def loopedE := "qs_rms_norm_mlx_bf16[path=looped]"
def alignedE := "qs_rms_norm_mlx_bf16[path=single_row_aligned]"
def tailE := "qs_rms_norm_mlx_bf16[path=single_row_tail]"

/-- The export with entry `key` changed by `f`. -/
def modEntry (ex : Binding.Export) (key : String) (f : Binding.Entry → Binding.Entry) : Binding.Export :=
  { ex with entries := ex.entries.map fun (k, e) => if k == key then (k, f e) else (k, e) }

/-- The export with variant `vname` of entry `key` changed by `f`. -/
def modVariant (ex : Binding.Export) (key vname : String) (f : Binding.VariantSpec → Binding.VariantSpec) :
    Binding.Export :=
  modEntry ex key fun e => { e with variants := e.variants.map fun (n, v) => if n == vname then (n, f v) else (n, v) }

def setBuf (name : String) (b : Binding.BufferBinding) (v : Binding.VariantSpec) : Binding.VariantSpec :=
  { v with buffers := v.buffers.map fun (n, x) => if n == name then (n, b) else (n, x) }

def setScalar (name : String) (e : Expr.Ex) (v : Binding.VariantSpec) : Binding.VariantSpec :=
  { v with scalars := v.scalars.map fun (n, x) => if n == name then (n, e) else (n, x) }

def renameKey {α} (old new : String) (xs : List (String × α)) : List (String × α) :=
  xs.map fun (k, x) => (if k == old then new else k, x)

def addPre (c : Expr.Ex) (v : Binding.VariantSpec) : Binding.VariantSpec :=
  { v with preconditions := v.preconditions ++ [c] }

def resolveEx (ex : Binding.Export) : IO Binding.Plan := IO.ofExcept (Binding.resolve ex Gen.kernels)

def refusals (p : Binding.Plan) : List String :=
  p.variants.filterMap fun | .error r => some r.reason | .ok _ => none

def contains (s sub : String) : Bool := (s.splitOn sub).length > 1

/-- Resolving `ex` refuses at least one variant, and every refusal names `want`. -/
def expectRefused (what : String) (ex : Binding.Export) (want : String) : IO Unit := do
  let rs := refusals (← resolveEx ex)
  unless !rs.isEmpty && rs.all (contains · want) do
    throw (IO.userError s!"{what}: expected every refusal to name `{want}`, got {rs}")

/-- Resolving `ex` fails the run, naming `want`. -/
def expectRunFails (what : String) (ex : Binding.Export) (want : String) : IO Unit := do
  match Binding.resolve ex Gen.kernels with
  | .ok _ => throw (IO.userError s!"{what}: the export resolved")
  | .error e => unless contains e want do throw (IO.userError s!"{what}: expected `{want}`, got {e}")

def pairPlan (plan : Binding.Plan) (p : Pair) : IO Binding.PairPlan :=
  match plan.pairs.find? (·.id == ctorId p) with
  | some q => pure q
  | none => throw (IO.userError s!"no pair {ctorId p}")

/-- The constant buffer fills of variant `vname` of entry `key`, QS side then MLX side. -/
def litFills (plan : Binding.Plan) (key vname : String) : List (FTy × Nat × Nat) :=
  (plan.variants.filterMap (·.toOption)).filter (fun v => v.entry == key && v.variant == vname) |>.flatMap fun v =>
    (v.qsPlan.fills.toList ++ v.mlxPlan.fills.toList).filterMap fun
      | .lit _ t len bits => some (t, len, bits)
      | _ => none

#eval show IO Unit from do
  let base ← resolveEx ex0
  unless (refusals base).isEmpty do throw (IO.userError s!"the vendored export has refusals: {refusals base}")
  unless base.variants.length == 6 && base.skipped.length == 4 && base.scopeLimit == 4096 do
    throw (IO.userError s!"expected 6 variants, 4 skipped entries, scope 4096")
  unless (base.pairs.map (·.id)) == [ctorId looped, ctorId single] do
    throw (IO.userError s!"pairs: {base.pairs.map (·.id)}")
  unless (← pairPlan base single).variants.length == 4 do throw (IO.userError "single_row pair: 4 variants")
  unless base.source == "targets/bindings/rms_norm.json" && base.sourceSha.length == 64 && base.family == "rms_norm"
      && base.file == "RmsNorm.lean" && base.homologyFamily == "norm_rope_softmax" do
    throw (IO.userError s!"source: {base.source} {base.sourceSha} {base.homologyFamily}")
  -- The single-row entries carry the scope atom, read through their builtin rows.
  for v in (← pairPlan base single).variants do
    let some d := Cases.domainOf v | throw (IO.userError "no domain")
    unless contains d.text "((lsize * 4) >= p.H)" && Cases.builtinsOf v == [("tgid", .tgid), ("tid", .tid), ("lsize", .lsize), ("lane", .lane), ("sgi", .sgi)] do
      throw (IO.userError s!"single-row domain {d.text}")
  -- A constant buffer holds the export's bits on both sides: 1.0, and -0.0 with its sign.
  unless litFills base alignedE "unweighted" == [(.bf16, 1, 0x3F80), (.bf16, 1, 0x3F80)] do
    throw (IO.userError s!"const fills: {repr (litFills base alignedE "unweighted")}")
  let negZero ← resolveEx (modVariant ex0 alignedE "unweighted" (setBuf "w" (.const (.bf16 0x8000) 1 (some "w"))))
  unless litFills negZero alignedE "unweighted" == [(.bf16, 1, 0x8000), (.bf16, 1, 0x8000)] do
    throw (IO.userError s!"-0.0 fills: {repr (litFills negZero alignedE "unweighted")}")
  -- A constant buffer of another format than its MLX buffer is refused.
  expectRefused "f32 const in a bf16 buffer" (modVariant ex0 alignedE "unweighted" (setBuf "w" (.const (.f32 0x3F800000) 1 (some "w"))))
    "const_buffer type differs"
  -- The export's source is `targets/bindings/<family>.json`, its sha a sha256, its homology
  -- family non-empty.
  expectRunFails "source" { ex0 with source := "targets/rms_norm.json" } "is not `targets/bindings/<family>.json`"
  expectRunFails "sha" { ex0 with sourceSha256 := "3afe" } "is not a sha256"
  expectRunFails "family" { ex0 with family := "" } "homology family is empty"
  -- The export's trees are taken as they are: the looped lsize_expr is the tree above.
  unless ((ex0.entries.lookup loopedE).map (·.launchGrid.lsizeExpr)) == some lsizeTree do
    throw (IO.userError "the looped lsize_expr is not min(max(32 * ceil(p.H / 128), 32), 1024)")
  -- Domains that disagree on the scope constant are refused.
  expectRunFails "scope" (modEntry ex0 loopedE fun e => { e with domain := .cmp .gt H (.num 5000) }) "different scope constants"
  -- A name listed twice refuses the run.
  expectRunFails "entry twice" { ex0 with entries := ex0.entries ++ [ex0.entries.head!] } "is listed twice"
  expectRunFails "variant twice" (modEntry ex0 alignedE fun e => { e with variants := e.variants ++ [e.variants.head!] }) "is listed twice"
  expectRunFails "buffer twice" (modVariant ex0 alignedE "weighted" fun v => { v with buffers := v.buffers ++ [v.buffers.head!] })
    "is listed twice"
  expectRunFails "scalar twice" (modVariant ex0 alignedE "weighted" fun v => { v with scalars := v.scalars ++ [v.scalars.head!] })
    "is listed twice"
  -- A scalar outside the vocabulary.
  expectRefused "scalar" (modVariant ex0 alignedE "weighted" (setScalar "axis_size" (.binop .add H (.num 1))))
    "UNSUPPORTED: scalar expression `(p.H + 1)`"
  -- A struct member the metadata does not have.
  expectRefused "member" (modVariant ex0 alignedE "weighted" (setScalar "eps" (.var "p.epsilon")))
    "UNSUPPORTED: scalar expression `p.epsilon`"
  -- A binding argument the MLX metadata does not have.
  expectRefused "mlx arg" (modVariant ex0 alignedE "weighted" fun v => { v with scalars := renameKey "w_stride" "w_strides" v.scalars })
    "binding argument `w_strides` is not an MLX argument"
  -- A QS argument name the metadata does not have.
  expectRefused "qs arg" (modVariant ex0 alignedE "weighted" (setBuf "out" (.qs "y" (some (.binop .mul (.var "tgid") H)))))
    "QS argument `out` has no binding"
  -- A builtin the kernel does not have under that name.
  expectRefused "builtin" (modEntry ex0 alignedE fun e => { e with builtins := e.builtins.map fun r =>
      if r.role == "threadgroup_position_in_grid" then { r with mlxParam := some "group" } else r })
    "MLX argument `group` is not in the metadata"
  -- A row slice outside the vocabulary, or over a name that is not the tgid builtin.
  expectRefused "row slice" (modVariant ex0 alignedE "weighted" (setBuf "x" (.qs "x" (some (.binop .add (.var "tgid") H)))))
    "is not `tgid * p.<field>`"
  expectRefused "row slice name" (modVariant ex0 alignedE "weighted" (setBuf "x" (.qs "x" (some (.binop .mul (.var "tid") H)))))
    "`tid` is not the threadgroup_position_in_grid builtin"
  -- A switch-arm entry key gives the `_op<N>` pair id; a key with `[op=` and an arm number that is
  -- not strict decimal fails the run.
  let arm ← resolveEx { ex0 with entries := renameKey loopedE "qs_rms_norm_mlx_bf16[op=3:looped]" ex0.entries }
  unless (arm.pairs.map (·.id)).contains "qs_rms_norm_mlx_bf16_op3__rms_loopedbfloat16" do
    throw (IO.userError s!"switch arm: {arm.pairs.map (·.id)}")
  for k in ["qs_rms_norm_mlx_bf16[op=03:looped]", "qs_rms_norm_mlx_bf16[op=0_3:looped]", "qs_rms_norm_mlx_bf16[op=3]"] do
    expectRunFails k { ex0 with entries := renameKey loopedE k ex0.entries } "without a switch arm"
  -- Integers are below the signed bound of the widest integer type of the kernels (2^31 for
  -- i32): a literal or a const_buffer len of 2^31 is refused, naming the value and the bound;
  -- 2^31 - 1 is not.
  let i32Bound := "is not below 2^31 = 2147483648, the signed bound of i32"
  let big (n : Nat) := modVariant ex0 alignedE "weighted" (setScalar "w_stride" (.num n))
  expectRefused "scalar 2^31" (big (2 ^ 31)) "literal 2147483648 in scalar"
  expectRefused "scalar 2^31 bound" (big (2 ^ 31)) i32Bound
  let bigDomain : Expr.Ex := .and [.cmp .le H (.num 4096), .cmp .ne (.binop .mod H (.num (2 ^ 31))) (.num 0), atom]
  expectRefused "domain 2^31" (modEntry ex0 tailE fun e => { e with domain := bigDomain })
    "literal 2147483648 in domain"
  expectRefused "precondition 2^40" (modVariant ex0 alignedE "weighted" fun v => { v with preconditions :=
      (.cmp .ne (.var "p.has_weight") (.num (2 ^ 40))) :: v.preconditions.tail })
    "literal 1099511627776 in precondition"
  let len (n : Nat) := modVariant ex0 alignedE "unweighted" (setBuf "w" (.const (.bf16 0x3F80) n (some "w")))
  expectRefused "len 2^31" (len (2 ^ 31)) s!"const_buffer len 2147483648 {i32Bound}"
  for ex in [big (2 ^ 31 - 1), len (2 ^ 31 - 1)] do
    let rs := refusals (← resolveEx ex)
    unless rs.isEmpty do throw (IO.userError s!"2^31 - 1 was refused: {rs}")
  -- The generator refuses a duplicate pair id.
  unless (Generate.pairsModule [base] "Gen.Kernels").toOption.isSome do throw (IO.userError "one plan refused")
  unless (Generate.pairsModule [base, base] "Gen.Kernels").toOption.isNone do throw (IO.userError "a duplicate pair id was generated")
  -- A probe that measures another constant than the domains state refuses every variant, naming both.
  let kernels := Gen.kernels.map fun k =>
    if k.func.name == Binding.scopeProbeKernel then { k with func := probeStoring 4000 } else k
  let other ← IO.ofExcept (Binding.resolve ex0 kernels)
  let ms := refusals other
  unless ms.length == 6 && ms.all (fun m => contains m "4096" && contains m "4000") && other.scopeLimit == 4000 do
    throw (IO.userError s!"probe mismatch: {ms}")
  -- Without the probe kernel there is no scope constant.
  match Binding.resolve ex0 (Gen.kernels.filter (·.func.name != Binding.scopeProbeKernel)) with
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

#eval show IO Unit from do
  let plan ← resolveEx ex0
  let sp ← pairPlan plan single
  let lp ← pairPlan plan looped
  let big : Shape := { s0 with lsize := 1024 }
  -- The claimed scope of each pair is its entries' domains.
  unless Cases.inScope sp k0 s0 && !Cases.inScope sp k0 { big with H := 4097 } do throw (IO.userError "single_row scope")
  unless Cases.inScope lp k0 { big with H := 4097 } && !Cases.inScope lp k0 s0 do throw (IO.userError "looped scope")
  unless Cases.inScope sp k0 { big with H := 4095 } && Cases.inScope sp { k0 with scopeLimit := 4000 } { big with H := 3999 }
      && !Cases.inScope sp { k0 with scopeLimit := 4000 } { big with H := 4095 } do
    throw (IO.userError "the scope follows the scope constant")
  -- The single-row scope is where QS's loop runs once: lsize * 4 >= H. Below it the case is
  -- outside the claimed scope, but inside the launch region, where it is still run.
  let low : Shape := { s0 with lsize := 63 }
  unless !Cases.inScope sp k0 low && Cases.inScope sp k0 { s0 with lsize := 64 } do
    throw (IO.userError "the lsize atom")
  unless !Cases.inScope sp k0 { s0 with H := 4095, lsize := 1023 } && Cases.inScope sp k0 { s0 with H := 4092, lsize := 1023 } do
    throw (IO.userError "the lsize atom at the scope constant")
  let region := Cases.launchRegion sp
  unless Cases.inScope region k0 low && !Cases.inScope region k0 { big with H := 4097 } do
    throw (IO.userError "the single-row launch region")
  let info := Cases.run region k0 (runnerOf single (qsFunc single)) low
  unless (info.verdict == .proved || info.verdict == .different) && contains info.entry "single_row_aligned" do
    throw (IO.userError s!"information run: {info.verdict.name} {info.detail}")
  -- The looped entries have no builtin atom: their region is their scope.
  unless !Cases.inScope (Cases.launchRegion lp) k0 s0 && Cases.inScope (Cases.launchRegion lp) k0 { big with H := 4097 } do
    throw (IO.userError "the looped launch region")
  -- The atom reads the builtin by its role: under another QS argument name in the builtin rows,
  -- the same atom over that name means the same; over a name no row gives, it does not evaluate.
  let threadsAtom : Expr.Ex := .cmp .ge (.binop .mul (.var "threads") (.num 4)) H
  let renamedDomain : Expr.Ex := .and [.cmp .le H (.num 4096), .cmp .eq (.binop .mod H (.num 4)) (.num 0), threadsAtom]
  let renameRow (r : Binding.BuiltinRow) : Binding.BuiltinRow :=
    if r.role == "threads_per_threadgroup" then { r with qsParam := some "threads" } else r
  let renamed := modEntry ex0 alignedE fun e => { e with domain := renamedDomain, builtins := e.builtins.map renameRow }
  let rp ← pairPlan (← resolveEx renamed) single
  unless !Cases.inScope rp k0 low && Cases.inScope rp k0 s0 do throw (IO.userError "the atom under a renamed builtin")
  let unnamedDomain : Expr.Ex := .and [.cmp .le H (.num 4096), threadsAtom]
  let unnamed := modEntry ex0 alignedE fun e => { e with domain := unnamedDomain }
  let up ← pairPlan (← resolveEx unnamed) single
  let u0 := Cases.run up k0 (runnerOf single (qsFunc single)) s0
  unless Cases.inScope up k0 s0 && u0.verdict == .unsupported && contains u0.detail "name `threads`" do
    throw (IO.userError s!"an atom over a name no row gives: {u0.verdict.name} {u0.detail}")
  let o := Cases.run sp k0 (runnerOf single (qsFunc single)) s0
  unless o.verdict == .proved do throw (IO.userError s!"original: {o.verdict.name} {o.detail}")
  let m := Cases.run sp k0 (runnerOf single mutated.1) s0
  unless m.verdict == .different && contains m.detail "operand path" do
    throw (IO.userError s!"mutated: {m.verdict.name} {m.detail}")
  -- Two entries of one pair whose domains overlap are UNSUPPORTED, not a verdict on the kernels.
  let overlap ← pairPlan (← resolveEx (modEntry ex0 tailE fun e => { e with domain := .cmp .le H (.num 4096) })) single
  let ov := Cases.run overlap k0 (runnerOf single (qsFunc single)) s0
  unless ov.verdict == .unsupported && contains ov.detail "binding domains overlap" do
    throw (IO.userError s!"overlap: {ov.verdict.name} {ov.detail}")
  -- A false precondition excludes the case; the same precondition, true, does not.
  let withPre (c : Expr.Ex) : IO Binding.PairPlan := do pairPlan (← resolveEx (modVariant ex0 alignedE "weighted" (addPre c))) single
  let p := Cases.run (← withPre (.cmp .lt (.var "tgid") (.num 0))) k0 (runnerOf single (qsFunc single)) s0
  unless p.verdict == .excluded && contains p.detail "binding precondition false: (tgid < 0)" do
    throw (IO.userError s!"precondition: {p.verdict.name} {p.detail}")
  let pt := Cases.run (← withPre (.cmp .ge (.var "tgid") (.num 0))) k0 (runnerOf single (qsFunc single)) s0
  unless pt.verdict == .proved do throw (IO.userError s!"true precondition: {pt.verdict.name} {pt.detail}")
  -- An unknown name is refused where it is evaluated: the former device facts are not names.
  let d := Cases.run (← withPre (.cmp .eq (.var "threadgroup_dim_y") (.num 1))) k0 (runnerOf single (qsFunc single)) s0
  unless d.verdict == .unsupported && contains d.detail "name `threadgroup_dim_y`" do
    throw (IO.userError s!"unknown name: {d.verdict.name} {d.detail}")
  let qDomain : Expr.Ex := .and [.cmp .le H (.num 4096), .cmp .eq (.binop .mod (.var "p.Q") (.num 4)) (.num 0), atom]
  let unk ← pairPlan (← resolveEx (modEntry ex0 alignedE fun e => { e with domain := qDomain })) single
  let u := Cases.run unk k0 (runnerOf single (qsFunc single)) s0
  unless u.verdict == .unsupported && contains u.detail "`p.Q`" do
    throw (IO.userError s!"unknown name in a domain: {u.verdict.name} {u.detail}")
  -- A domain that does not evaluate makes the shape a case, UNSUPPORTED and naming the domain; it
  -- is not counted outside the claimed scope. (No other domain of the pair holds at either shape.)
  unless Cases.inScope unk k0 s0 && contains u.detail "((p.Q % 4) == 0)" && contains u.detail "does not evaluate" do
    throw (IO.userError s!"a domain that does not evaluate: in scope {Cases.inScope unk k0 s0}, {u.detail}")
  let zeroDomain : Expr.Ex := .and [.cmp .le H (.num 4096), .cmp .ne (.binop .div H (.num 0)) (.num 0)]
  let byZero ← pairPlan (← resolveEx (modEntry ex0 tailE fun e => { e with domain := zeroDomain })) single
  let bz := Cases.run byZero k0 (runnerOf single (qsFunc single)) { big with H := 4097 }
  unless Cases.inScope byZero k0 { big with H := 4097 } && bz.verdict == .unsupported
      && contains bz.detail "division by zero" && contains bz.detail "(p.H / 0)" do
    throw (IO.userError s!"a domain dividing by zero: {bz.verdict.name} {bz.detail}")
  -- A domain that evaluates to false everywhere is outside the claimed scope, as before.
  unless !Cases.inScope sp k0 { big with H := 4097 } && (Cases.scopeOf sp k0 { big with H := 4097 }).toOption == some false do
    throw (IO.userError "outside the claimed scope")
  -- A const_buffer longer than the case's float buffers (M * H elements) is UNSUPPORTED, naming
  -- both; one as long is not refused for its length.
  let unweighted : Shape := { s0 with has_weight := 0 }
  for (len, refused) in [(257, true), (256, false), (1, false)] do
    let cb ← pairPlan (← resolveEx (modVariant ex0 alignedE "unweighted" (setBuf "w" (.const (.bf16 0x3F80) len (some "w"))))) single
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

/-! ## The manifest agrees with the generated theorems and the report

`Gen.Manifest.rows` and `Gen.Report.cases` are written by `l5-claims` from the same records as the
theorems, `theorems.json` and `l5-report.json`. -/

open Lean Meta in
/-- A natural-number literal as elaborated (`OfNat.ofNat Nat n _` or a raw literal). -/
def natLit? : Lean.Expr → Option Nat
  | .lit (.natVal n) => some n
  | .app (.app (.app (.const ``OfNat.ofNat _) _) (.lit (.natVal n))) _ => some n
  | _ => none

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
/-- Problems of manifest rows: each row's theorem is in its module and has type
    `Gen.Pairs.PairClaim .<pair> ⟨n₁, …, n₆⟩` with Nat literals; and the rows, the generated
    theorems and the report's PROVED cases correspond one to one. -/
def manifestProblems (rows : List Cases.ManifestRow) (cases : List Cases.ReportCase) : MetaM (List String) := do
  let env ← getEnv
  if rows.isEmpty then return ["no theorems"]
  let mut out : List String := []
  let mut claimed : List (String × Shape) := []
  let names := rows.map (·.name)
  for n in names do
    if names.count n > 1 then out := out ++ [s!"{n}: listed {names.count n} times"]
  for n in ← generatedTheorems do
    unless names.contains n.toString do out := out ++ [s!"{n}: a generated theorem the manifest does not list"]
  for r in rows do
    let name := r.name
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
      unless cases.any (fun c => c.pair == pair && c.shape == s && c.verdict == .proved) do
        out := out ++ [s!"{name}: no PROVED case of {pair} at {s.fields} in the report"]
    | _, _ => out := out ++ [s!"{name}: shape is not six Nat literals"]
    let modName := (env.getModuleIdxFor? ci.name).bind fun i => env.header.moduleNames[i.toNat]?
    if modName.map (·.toString) != some r.module then
      out := out ++ [s!"{name}: module {modName} against {r.module}"]
  for c in cases do
    if c.verdict == .proved then
      let n := (claimed.filter fun (p, t) => p == c.pair && t == c.shape).length
      unless n == 1 do out := out ++ [s!"PROVED case of {c.pair} at {c.shape.fields}: {n} theorems"]
  pure out

/-- A theorem that is not a pair claim, for the manifest check. -/
theorem notAClaim : True := trivial

def hasProblem (ps : List String) (sub : String) : Bool := ps.any fun p => (p.splitOn sub).length > 1

open Lean Meta in
#eval show MetaM Unit from do
  let rows := Gen.Manifest.rows
  let cases := Gen.Report.cases
  -- The report's scope-constant source is the probe's pin and admitted module.
  let srcs := Gen.Report.scopeSources
  unless !srcs.isEmpty && srcs.all (fun s => contains s mlxPin && contains s probePath && contains s "ml-explore/mlx") do
    throwError "scope-constant sources: {srcs}"
  let ps ← manifestProblems rows cases
  unless ps.isEmpty do throwError "manifest: {ps}"
  unless (← generatedTheorems).length == rows.length do throwError "the generated theorems are not the rows"
  -- No rows at all.
  unless (← manifestProblems [] cases) == ["no theorems"] do throwError "an empty manifest was not refused"
  -- A missing row, and a repeated row, are refused.
  unless hasProblem (← manifestProblems rows.tail cases) "does not list" do throwError "a missing row was not caught"
  unless hasProblem (← manifestProblems (rows.head! :: rows) cases) "listed 2 times" do throwError "a repeated row was not caught"
  -- A row naming a theorem whose type is not a pair claim is refused.
  unless hasProblem (← manifestProblems (rows ++ [{ name := "L5Test.notAClaim", module := "L5Test" }]) cases)
      "type is not Gen.Pairs.PairClaim" do
    throwError "a theorem of another type was not caught"
  -- Mutations of one row, or of the report, must each be caught.
  let row := rows.head!
  for r in [{ row with module := "Gen.Pairs" }, { row with name := "rms_norm_none" }] do
    if (← manifestProblems (rows.tail ++ [r]) cases).isEmpty then
      throwError "manifest mutation {repr r} was not caught"
  let demoted := cases.map fun c => if c.verdict == .proved then { c with verdict := .different } else c
  unless hasProblem (← manifestProblems rows demoted) "no PROVED case" do
    throwError "a theorem without a PROVED case was not caught"
  -- A PROVED case without its theorem is refused.
  let extra := cases ++ [{ pair := "qs_rms_norm_mlx_bf16__rmsbfloat16", shape := { s0 with H := 3 }, verdict := .proved }]
  unless hasProblem (← manifestProblems rows extra) "0 theorems" do throwError "a PROVED case without a theorem was not caught"

end L5Test
