/-- コメントの中の `ifdef`、`endif`、`include` の扱い。 -/
inductive DirectivesInComment where
  | ignored | processed
  deriving DecidableEq

/-- いま読んでいる行が、どのブロックの中にあるか。 -/
inductive BlockContext where
  | outsideBlock | insideParagraph | insideListing
  | insideComment (directives : DirectivesInComment)
  deriving DecidableEq

inductive BlockDelimiter where
  | listing | comment

structure Block where
  lines : List String
  name  : String

structure Document where
  blocks : List Block
  includeExceededBudget : Bool

/-- まだ読んでいない行。`includeDepth` は、もとの文書の行なら 0 で、`include` を1段たどるごとに1増える。 -/
structure UnreadLine where
  text : String
  includeDepth : Nat

/-- リーダーとブロックパーサーが共有する状態。 -/
structure ReadingState where
  definedAttributes : List String := []
  openIfdefResults : List Bool := []   -- 内側が先頭
  blockContext : BlockContext := .outsideBlock
  blocks : List Block := []            -- 新しいものが先頭
  includeExceededBudget : Bool := false
  previousLineIncludeDepth : Nat := 0

/-- `line` が `pre` で始まり `suffix` で終わるなら、間の文字列を返す。間が空なら返さない。 -/
def extractTextBetween (pre suffix line : String) : Option String :=
  if line.startsWith pre && line.endsWith suffix && pre.length + suffix.length < line.length then
    some ((line.drop pre.length).dropEnd suffix.length).toString
  else none

def recognizeBlockDelimiter (line : String) : Option BlockDelimiter :=
  if line = "----" then some .listing
  else if line = "////" then some .comment
  else none

def startBlock (state : ReadingState) (blockContext : BlockContext) (name : String)
    (lines : List String) : ReadingState :=
  { state with blockContext, blocks := ⟨lines, name⟩ :: state.blocks }

def startDelimitedBlock (state : ReadingState) : BlockDelimiter → ReadingState
  | .listing => startBlock state .insideListing "listing" []
  | .comment => { state with blockContext := .insideComment .ignored }

def leaveBlock (state : ReadingState) : ReadingState :=
  { state with blockContext := .outsideBlock }

def appendLineToLastBlock (state : ReadingState) (line : String) : ReadingState :=
  match state.blocks with
  | [] => state
  | last :: earlier =>
    { state with blocks := { last with lines := last.lines ++ [line] } :: earlier }

def parseLineOutsideBlock (state : ReadingState) (line : String) : ReadingState :=
  if line = "" then state
  else match extractTextBetween ":!" ":" line, extractTextBetween ":" ":" line with
    | some attributeName, _ =>
      { state with definedAttributes := state.definedAttributes.erase attributeName }
    | _, some attributeName =>
      { state with definedAttributes := attributeName :: state.definedAttributes.erase attributeName }
    | _, _ => startBlock state .insideParagraph "paragraph" [line]

/-- ブロックパーサー。1行を読んだ後の状態を返す。 -/
def parseBlockLine (state : ReadingState) (line : String) : ReadingState :=
  match state.blockContext, recognizeBlockDelimiter line with
  | .insideListing, some .listing => leaveBlock state
  | .insideListing, _ => appendLineToLastBlock state line
  | .insideComment _, some .comment => leaveBlock state
  | .insideComment _, _ => state
  | .insideParagraph, some delimiter => startDelimitedBlock state delimiter
  | .insideParagraph, none =>
    if line = "" then leaveBlock state else appendLineToLastBlock state line
  | .outsideBlock, some delimiter => startDelimitedBlock state delimiter
  | .outsideBlock, none => parseLineOutsideBlock state line

/-- 次の行の深さが前の行より小さければ、取り込んだファイルが終わっている。そのファイルで開いたコメントが
まだ続いていれば、残りの行では `ifdef`、`endif`、`include` を処理する。 -/
def resumeDirectivesWhenIncludedFileEnds (state : ReadingState) (includeDepth : Nat) : ReadingState :=
  let includedFileEnded : Bool := includeDepth < state.previousLineIncludeDepth
  let state := { state with previousLineIncludeDepth := includeDepth }
  match includedFileEnded, state.blockContext with
  | true, .insideComment _ => { state with blockContext := .insideComment .processed }
  | _, _ => state

/-- リーダー。`remainingBudget` は、`include` でまだ足してよい行数。 -/
def readLines (readIncludeFile : String → Option (List String)) (remainingBudget : Nat)
    (state : ReadingState) : List UnreadLine → ReadingState
  | [] => state
  | ⟨line, includeDepth⟩ :: unreadLines =>
    let state := resumeDirectivesWhenIncludedFileEnds state includeDepth
    if state.blockContext = .insideComment .ignored then
      readLines readIncludeFile remainingBudget (parseBlockLine state line) unreadLines
    else if let some attributeName := extractTextBetween "ifdef::" "[]" line then
      let attributeIsDefined := state.definedAttributes.contains attributeName
      readLines readIncludeFile remainingBudget
        { state with openIfdefResults := attributeIsDefined :: state.openIfdefResults } unreadLines
    else if line = "endif::[]" then
      readLines readIncludeFile remainingBudget
        { state with openIfdefResults := state.openIfdefResults.tail } unreadLines
    else if state.openIfdefResults.contains false then
      readLines readIncludeFile remainingBudget state unreadLines
    else match (extractTextBetween "include::" "[]" line).bind readIncludeFile with
      | some includedLines =>
        if includedLines.length ≤ remainingBudget then
          readLines readIncludeFile (remainingBudget - includedLines.length) state
            (includedLines.map (⟨·, includeDepth + 1⟩) ++ unreadLines)
        else
          readLines readIncludeFile remainingBudget
            (parseBlockLine { state with includeExceededBudget := true } line) unreadLines
      | none => readLines readIncludeFile remainingBudget (parseBlockLine state line) unreadLines
termination_by lines => remainingBudget + lines.length
decreasing_by all_goals simp <;> omega

/-- 文書全体を読む。末尾の空行は捨てる。`includeLineBudget` は `include` で足してよい行数の合計。 -/
def readDocument (readIncludeFile : String → Option (List String)) (includeLineBudget : Nat)
    (documentLines : List String) : Document :=
  let state := readLines readIncludeFile includeLineBudget {}
    ((documentLines.reverse.dropWhile (· = "")).reverse.map (⟨·, 0⟩))
  { blocks := state.blocks.reverse, includeExceededBudget := state.includeExceededBudget }

def countBlocksAndLines (blocks : List Block) : Nat := (blocks.map (·.lines.length + 1)).sum

theorem parseBlockLine_adds_at_most_two (state : ReadingState) (line : String) :
    countBlocksAndLines (parseBlockLine state line).blocks
      ≤ countBlocksAndLines state.blocks + 2 := by
  unfold parseBlockLine parseLineOutsideBlock startDelimitedBlock startBlock leaveBlock
    appendLineToLastBlock countBlocksAndLines
  repeat' split
  all_goals simp_all <;> omega

theorem readLines_output_is_bounded (readIncludeFile) (remainingBudget : Nat)
    (state : ReadingState) (lines : List UnreadLine) :
    countBlocksAndLines (readLines readIncludeFile remainingBudget state lines).blocks
      ≤ countBlocksAndLines state.blocks + 2 * (remainingBudget + lines.length) := by
  fun_induction readLines readIncludeFile remainingBudget state lines
  all_goals grind [parseBlockLine_adds_at_most_two, resumeDirectivesWhenIncludedFileEnds]

/-- 何を `include` しても、ブロックの数とその中の行数の合計は、「予算 + 入力の行数」の2倍を超えない。 -/
theorem readDocument_output_is_bounded (readIncludeFile) (includeLineBudget : Nat)
    (documentLines : List String) :
    countBlocksAndLines (readDocument readIncludeFile includeLineBudget documentLines).blocks
      ≤ 2 * (includeLineBudget + documentLines.length) := by
  have bound := readLines_output_is_bounded readIncludeFile includeLineBudget {}
    ((documentLines.reverse.dropWhile (· = "")).reverse.map (⟨·, 0⟩))
  have := (List.dropWhile_sublist (p := (· = "")) (l := documentLines.reverse)).length_le
  simp_all [readDocument, countBlocksAndLines, List.sum_reverse]
  omega

#print axioms readDocument_output_is_bounded
