import Ahx
import Lean.Data.Json
open Lean

deriving instance ToJson for Block, Document

/-- リーダーの状態を動かす行を、1つずつ選んだ。 -/
def linesToCompare : List String :=
  ["", "t", "----", "////", ":a:", ":!a:", "ifdef::a[]", "ifdef::b[]", "endif::[]",
   "include::x.adoc[]"]

def enumerateDocuments : (lineCount : Nat) → List (List String)
  | 0 => [[]]
  | n + 1 => (enumerateDocuments n).flatMap fun document =>
    linesToCompare.map fun line => document ++ [line]

def readIncludeFileForComparison : String → Option (List String)
  | "x.adoc" => some [":a:", "ifdef::a[]", "t", "endif::[]"]
  | _        => none

def includeLineBudget := 4   -- include 1回分

def main : List String → IO Unit
  | ["cases", maxLineCount] => do
    for lineCount in List.range (maxLineCount.toNat! + 1) do
      for document in enumerateDocuments lineCount do IO.println (toJson document).compress
  | _ => do
    let stdin ← IO.getStdin
    repeat
      let documentJson ← stdin.getLine
      if documentJson.isEmpty then break
      let lines ← IO.ofExcept (Json.parse documentJson >>= fromJson? (α := List String))
      let document := readDocument readIncludeFileForComparison includeLineBudget lines
      IO.println (toJson document).compress
