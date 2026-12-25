/-- リーダーが知る必要のある、ブロックの文脈。 -/
inductive Ctx where
  | boundary | para | listing | comment
  deriving DecidableEq

structure Block where
  lines : List String
  name  : String

structure Doc where
  blocks : List Block
  over   : Bool                 -- 予算に収まらない include があった

structure St where
  attrs  : List String := []
  conds  : List Bool := []      -- 開いている ifdef の真偽。内側が先頭
  ctx    : Ctx := .boundary
  blocks : List Block := []     -- 新しいものが先頭
  over   : Bool := false

def between (pre post l : String) : Option String :=
  if l.startsWith pre && l.endsWith post && pre.length + post.length < l.length then
    some ((l.drop pre.length).dropEnd post.length).toString
  else none

def St.start (st : St) (ctx : Ctx) (name : String) (lines : List String) : St :=
  { st with ctx, blocks := ⟨lines, name⟩ :: st.blocks }

def St.push (st : St) (l : String) : St :=
  match st.blocks with
  | [] => st
  | b :: bs => { st with blocks := { b with lines := b.lines ++ [l] } :: bs }

/-- 段落の途中でもブロックを始める行。 -/
def St.fence (st : St) (l : String) : Option St :=
  if l = "----" then some (st.start .listing "listing" [])
  else if l = "////" then some { st with ctx := .comment }
  else none

/-- ブロックパーサー。1行で状態を1歩進める。 -/
def feed (st : St) (l : String) : St :=
  match st.ctx with
  | .listing => if l = "----" then { st with ctx := .boundary } else st.push l
  | .comment => if l = "////" then { st with ctx := .boundary } else st
  | .para    => if l = "" then { st with ctx := .boundary } else (st.fence l).getD (st.push l)
  | .boundary =>
    if l = "" then st
    else (st.fence l).getD <| match between ":!" ":" l, between ":" ":" l with
      | some a, _ => { st with attrs := st.attrs.erase a }
      | _, some a => { st with attrs := a :: st.attrs.erase a }
      | _, _      => st.start .para "paragraph" [l]

/-- リーダー。`budget` は `include` で足してよい行数の合計。 -/
def run (files : String → Option (List String)) (budget : Nat) (st : St) : List String → St
  | [] => st
  | l :: rest =>
    if st.ctx = .comment then run files budget (feed st l) rest
    else if let some a := between "ifdef::" "[]" l then
      run files budget { st with conds := st.attrs.contains a :: st.conds } rest
    else if l = "endif::[]" then
      run files budget { st with conds := st.conds.tail } rest
    else if st.conds.contains false then run files budget st rest
    else match (between "include::" "[]" l).bind files with
      | some body =>
        if body.length ≤ budget then run files (budget - body.length) st (body ++ rest)
        else run files budget (feed { st with over := true } l) rest
      | none => run files budget (feed st l) rest
termination_by lines => budget + lines.length
decreasing_by all_goals simp <;> omega

/-- 文書全体を読む。末尾の空行は捨てる。 -/
def parse (files : String → Option (List String)) (budget : Nat) (doc : List String) : Doc :=
  let st := run files budget {} (doc.reverse.dropWhile (· = "")).reverse
  { blocks := st.blocks.reverse, over := st.over }

/-- ブロックの数と、その中の行数の合計。 -/
def size (bs : List Block) : Nat := (bs.map (·.lines.length + 1)).sum

theorem feed_size (st : St) (l : String) : size (feed st l).blocks ≤ size st.blocks + 2 := by
  unfold feed St.fence St.push St.start size
  repeat' split
  all_goals simp_all <;> omega

theorem run_size (files) (budget : Nat) (st : St) (ls : List String) :
    size (run files budget st ls).blocks ≤ size st.blocks + 2 * (budget + ls.length) := by
  fun_induction run files budget st ls
  all_goals grind [feed_size]

/-- 何を `include` しても、`size` は「予算 + 入力の行数」の2倍を超えない。 -/
theorem parse_size (files) (budget : Nat) (doc : List String) :
    size (parse files budget doc).blocks ≤ 2 * (budget + doc.length) := by
  have h := run_size files budget {} (doc.reverse.dropWhile (· = "")).reverse
  have := (List.dropWhile_sublist (p := (· = "")) (l := doc.reverse)).length_le
  simp_all [parse, size, List.sum_reverse]
  omega

#print axioms parse_size
