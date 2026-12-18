/-
  How the claim generator reads its inputs. Every rule fails closed and has one owner here:
  - `strictNat?`: decimal digits only, no `_`, no leading zero but in `0`;
  - `signedBound`: a stated integer of a `w`-bit type is below `2^(w-1)`;
  - `parseJson`: the one JSON reader (`Lean.Json.parse`);
  - `readRegular`: a path is read only if it is a regular file (not a symlink, a FIFO or a
    directory), so a read cannot hang or leave the folder;
  - `manifestSha`, `pinOf`: the admission manifest row and the source pin of an admitted module.
-/
import Lean.Data.Json

namespace Llvmlean.Input

open Lean (Json)

/-! ## Numbers -/

/-- A natural number in strict decimal: one or more ASCII digits, no sign, no `_`, and no
    leading zero but in `0` itself. -/
def strictNat? (s : String) : Option Nat :=
  if s.isEmpty || !s.all Char.isDigit || (s.length > 1 && s.front == '0') then none
  else some (s.foldl (fun n c => n * 10 + (c.toNat - '0'.toNat)) 0)

/-- The bound of a stated integer for a `w`-bit integer type: `n < 2^(w-1)`, so the value is the
    same read signed or unsigned. -/
def signedBound (w : Nat) : Nat := 2 ^ (w - 1)

/-! ## JSON -/

/-- The JSON reader of every generator input: `Lean.Json.parse`, its error naming `what`. -/
def parseJson (what text : String) : Except String Json :=
  (Json.parse text).mapError fun e => s!"{what}: {e}"

/-! ## Regular files -/

def fileTypeName : IO.FS.FileType → String
  | .dir => "a directory"
  | .file => "a regular file"
  | .symlink => "a symbolic link"
  | .other => "not a regular file (a FIFO, socket or device)"

/-- Fails unless `path` itself (not what a symlink names) is a regular file. -/
def checkRegular (path : System.FilePath) : IO Unit := do
  let md ← try path.symlinkMetadata
    catch e => throw (IO.userError s!"{path} is absent or unreadable: {e}")
  unless md.type == .file do throw (IO.userError s!"{path} is {fileTypeName md.type}, not a regular file")

/-- The bytes of a regular file (`checkRegular`). -/
def readRegular (path : System.FilePath) : IO ByteArray := do
  checkRegular path
  IO.FS.readBinFile path

/-- The text of a regular file (`checkRegular`), which must be UTF-8. -/
def readRegularText (path : System.FilePath) : IO String := do
  match String.fromUTF8? (← readRegular path) with
  | some s => pure s
  | none => throw (IO.userError s!"{path} is not UTF-8")

/-! ## Admission manifest and source pins -/

/-- The rows of a tab-separated file: its non-empty lines that do not start with `#`. -/
def tsvRows (text : String) : List (List String) :=
  ((text.splitOn "\n").filter fun l => !l.isEmpty && !l.startsWith "#").map (·.splitOn "\t")

def isHex (n : Nat) (s : String) : Bool :=
  s.length == n && s.all fun c => c.isDigit || ('a' ≤ c && c ≤ 'f')

/-- The sha256 the admission manifest (`admission/manifest.tsv`: sha256, verdict, path,
    expected) records for `path`: exactly one row, and a `pass` row. -/
def manifestSha (manifest path : String) : Except String String :=
  match (tsvRows manifest).filter (·[2]? == some path) with
  | [[sha, "pass", _, _]] =>
    if isHex 64 sha then pure sha else throw s!"admission manifest: `{sha}` is not a sha256 ({path})"
  | [_] => throw s!"admission manifest: the row of {path} is not a four-field pass row"
  | [] => throw s!"admission manifest: no row for {path}"
  | _ => throw s!"admission manifest: several rows for {path}"

/-- Where an admitted module comes from (`admission/pins.tsv`). -/
structure Pin where
  repo : String
  commit : String
  /-- The file in that repository the module was compiled from (or with). -/
  source : String
  deriving Repr, BEq

/-- The pin of `path` (`admission/pins.tsv`: path, repository, commit, source file): exactly one
    row with a 40-digit commit. -/
def pinOf (pins path : String) : Except String Pin :=
  match (tsvRows pins).filter (·.head? == some path) with
  | [[_, repo, commit, source]] =>
    if !isHex 40 commit then throw s!"admission pins: `{commit}` is not a full commit ({path})"
    else if repo.isEmpty || source.isEmpty then throw s!"admission pins: empty field ({path})"
    else pure { repo, commit, source }
  | [_] => throw s!"admission pins: the row of {path} does not have four fields"
  | [] => throw s!"admission pins: no row for {path}"
  | _ => throw s!"admission pins: several rows for {path}"

end Llvmlean.Input
