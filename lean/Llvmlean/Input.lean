/-
  How the claim generator reads its inputs. Every rule fails closed and has one owner here:
  - `strictNat?`: decimal digits only, no `_`, no leading zero but in `0`;
  - `signedBound`: a stated integer of a `w`-bit type is below `2^(w-1)`;
  - `parseJson`: JSON with no duplicate key in any object (`Lean.Json` would keep the last);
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

/-! ## JSON without duplicate keys -/

private def isWs (c : Char) : Bool := c == ' ' || c == '\t' || c == '\n' || c == '\r'

private partial def skipWs (cs : Array Char) (i : Nat) : Nat :=
  match cs[i]? with
  | some c => if isWs c then skipWs cs (i + 1) else i
  | none => i

private def hexVal (c : Char) : Option Nat :=
  if c.isDigit then some (c.toNat - '0'.toNat)
  else if 'a' ≤ c && c ≤ 'f' then some (c.toNat - 'a'.toNat + 10)
  else if 'A' ≤ c && c ≤ 'F' then some (c.toNat - 'A'.toNat + 10)
  else none

private def hex4 (cs : Array Char) (i : Nat) : Except String Nat :=
  match (List.range 4).mapM (fun k => cs[i + k]? >>= hexVal) with
  | some ds => pure (ds.foldl (fun n d => n * 16 + d) 0)
  | none => throw s!"JSON: bad \\u escape at {i}"

/-- The JSON string at `i` (a `"`), decoded to code points (a surrogate pair is one code point,
    a lone surrogate stays a number), and the index after it. -/
private partial def jstr (cs : Array Char) (i : Nat) : Except String (List Nat × Nat) :=
  go (i + 1) #[]
where
  go (j : Nat) (acc : Array Nat) : Except String (List Nat × Nat) := do
    match cs[j]? with
    | none => throw s!"JSON: unterminated string at {i}"
    | some '"' => pure (acc.toList, j + 1)
    | some '\\' =>
      match cs[j + 1]? with
      | some 'u' =>
        let u ← hex4 cs (j + 2)
        if 0xD800 ≤ u && u < 0xDC00 && cs[j + 6]? == some '\\' && cs[j + 7]? == some 'u' then
          let l ← hex4 cs (j + 8)
          if 0xDC00 ≤ l && l < 0xE000 then
            go (j + 12) (acc.push (0x10000 + (u - 0xD800) * 0x400 + (l - 0xDC00)))
          else go (j + 6) (acc.push u)
        else go (j + 6) (acc.push u)
      | some c =>
        let v := match c with
          | 'b' => some 8 | 'f' => some 12 | 'n' => some 10 | 'r' => some 13 | 't' => some 9
          | '"' => some 34 | '\\' => some 92 | '/' => some 47 | _ => none
        match v with
        | some v => go (j + 2) (acc.push v)
        | none => throw s!"JSON: bad escape at {j}"
      | none => throw s!"JSON: unterminated string at {i}"
    | some c => go (j + 1) (acc.push c.toNat)

private def keyText (k : List Nat) : String := String.ofList (k.map Char.ofNat)

/-- Checks the JSON value at `i` and returns the index after it; an object with a key twice
    fails, naming the key. -/
private partial def jvalue (cs : Array Char) (i : Nat) : Except String Nat := do
  let i := skipWs cs i
  match cs[i]? with
  | some '{' =>
    let mut j := skipWs cs (i + 1)
    if cs[j]? == some '}' then return j + 1
    let mut keys : List (List Nat) := []
    repeat
      unless cs[j]? == some '"' do throw s!"JSON: expected a key at {j}"
      let (k, j') ← jstr cs j
      if keys.contains k then throw s!"JSON: duplicate key `{keyText k}` at {j}"
      keys := k :: keys
      j := skipWs cs j'
      unless cs[j]? == some ':' do throw s!"JSON: expected `:` at {j}"
      j := skipWs cs (← jvalue cs (j + 1))
      match cs[j]? with
      | some ',' => j := skipWs cs (j + 1)
      | some '}' => return j + 1
      | _ => throw s!"JSON: expected `,` or `}` at {j}"
    throw "JSON: unreachable"
  | some '[' =>
    let mut j := skipWs cs (i + 1)
    if cs[j]? == some ']' then return j + 1
    repeat
      j := skipWs cs (← jvalue cs j)
      match cs[j]? with
      | some ',' => j := j + 1
      | some ']' => return j + 1
      | _ => throw s!"JSON: expected `,` or `]` at {j}"
    throw "JSON: unreachable"
  | some '"' => pure (← jstr cs i).2
  | some _ =>
    let mut j := i
    while (cs[j]?.map fun c => !(isWs c || c == ',' || c == ']' || c == '}')).getD false do j := j + 1
    if j == i then throw s!"JSON: expected a value at {i}"
    pure j
  | none => throw "JSON: expected a value at the end"

/-- The text is one JSON value and no object in it has a key twice (keys compare decoded, so
    `"a"` and `"\u0061"` are the same key). -/
def noDuplicateKeys (text : String) : Except String Unit := do
  let cs := text.toList.toArray
  let j := skipWs cs (← jvalue cs 0)
  unless j == cs.size do throw s!"JSON: text after the value at {j}"

/-- The JSON reader of every generator input: `Lean.Json.parse` after `noDuplicateKeys`. -/
def parseJson (what text : String) : Except String Json := do
  (noDuplicateKeys text).mapError fun e => s!"{what}: {e}"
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
