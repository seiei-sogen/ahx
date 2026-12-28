import Ahx
import Lean.Data.Json
open Lean

deriving instance ToJson for Block

def includeLineBudget := 4

/-- 1行に1文書(ファイル名から、行の並びへの対応)を読み、`main.adoc` を読んだ答えを、JSON で1行ずつ書く。 -/
def main : IO Unit := do
  let stdin ← IO.getStdin
  repeat
    let filesJson ← stdin.getLine
    if filesJson.isEmpty then break
    let files : Std.TreeMap String (List String) ← IO.ofExcept (Json.parse filesJson >>= fromJson?)
    let some documentLines := files["main.adoc"]? | throw (.userError "main.adoc がない")
    let document := readDocument files.get? includeLineBudget documentLines
    IO.println (json% {
      document: { blocks: $(document.blocks), includeExceededBudget: $(document.includeExceededBudget) },
      intendedDifferencesFromAsciidoctor: {
        includeExceededBudget: $(document.includeExceededBudget),
        commentContinuedPastIncludedFile: $(document.commentContinuedPastIncludedFile)
      }
    }).compress
