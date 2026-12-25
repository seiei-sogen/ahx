import Ahx
import Lean.Data.Json
open Lean

deriving instance ToJson for Block, Doc

/-- 比較に使う行。リーダーの状態を動かすものを1つずつ選んだ。 -/
def vocab : List String :=
  ["", "t", "----", "////", ":a:", ":!a:", "ifdef::a[]", "ifdef::b[]", "endif::[]",
   "include::x.adoc[]"]

def docs : Nat → List (List String)
  | 0 => [[]]
  | n + 1 => (docs n).flatMap fun d => vocab.map fun l => d ++ [l]

def files : String → Option (List String)
  | "x.adoc" => some [":a:", "ifdef::a[]", "t", "endif::[]"]
  | _        => none

def main : List String → IO Unit
  | ["cases", n] => do
    for k in List.range (n.toNat! + 1) do
      for d in docs k do IO.println (toJson d).compress
  | _ => do
    let stdin ← IO.getStdin
    repeat
      let line ← stdin.getLine
      if line.isEmpty then break
      let doc ← IO.ofExcept (Json.parse line >>= fromJson? (α := List String))
      IO.println (toJson (parse files 4 doc)).compress   -- 予算4は include 1回分
