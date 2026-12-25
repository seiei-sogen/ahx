# ahx

AsciiDoc の文書を HTML に変換するプログラム。[Asciidoctor](https://asciidoctor.org/)(Ruby 製)と同じ結果を出すことを目標に、本体を [Blood](https://github.com/anomalyco/blood) で、動作の仕様と証明を [Lean 4](https://lean-lang.org/) で書く。

> **計画段階。** 実装はまだない。この README の前半は計画、後半は最初の一歩を手元で動かす [walkthrough](#walkthrough) である。本文の数値と動作は、2026年12月に Blood 0.0.22、Lean 4.35.0、Asciidoctor 2.0.26 で確かめた。

## 進め方

Blood のコードを Lean で直接証明する手段は、いまのところない。そこで、認可エンジン [Cedar](https://github.com/cedar-policy/cedar-spec) の開発で使われている方法を借りる。間違えやすい部分だけを Lean でも小さく書き(以下「モデル」と呼ぶ)、定理はモデルについて証明する。そのうえで、モデルと Blood の本体に同じ文書を大量に読ませ、答えが一致することを確かめる。

モデルが AsciiDoc を誤解していると、定理が通り、本体と一致していても、結果は間違っている。だから Asciidoctor とも比べる。

| 確かめ方 | 見つかる間違い | 見逃す間違い |
|---|---|---|
| モデルの定理 | 処理が終わらない、出力が膨れ上がる、エスケープが漏れる | 本体の間違い、AsciiDoc の誤解 |
| モデルと Blood の比較 | 本体の間違い | モデルと本体に共通する誤解、比べていない文書での間違い |
| モデルと Asciidoctor の比較 | AsciiDoc の誤解 | 比べていない文書での誤解 |

ほかの方法も検討した。

| 方法 | 証明が届く範囲 | 判断 |
|---|---|---|
| 上の方法 | モデル。本体とは大量の比較で結ぶ | 採用 |
| [code-proof](https://github.com/facebookresearch/code-proof) の breeze | 選んだ数個の関数。AI エージェントが Lean に書き写して証明する | 補助。エスケープのような小さな関数のバグ探しに使う |
| code-proof の flight | 本体のコードそのもの。機械的に Lean に翻訳して証明する | 見送り。同梱の15言語に Blood はなく、変化の速い言語の意味論を自分で書いて保守することになる |
| code-proof の cert、Kani、Verus、Aeneas | C または Rust のプログラム | 使えない。cert は C 専用、ほかの3つは Rust 専用である |

## Asciidoctor に合わせるところ、合わせないところ

合わせない所は、まだ案である。所有者の答えを [#1](https://github.com/seiei-sogen/ahx/issues/1) で待っている。

AsciiDoc の公式仕様は[策定中](https://projects.eclipse.org/projects/asciidoc.asciidoc-lang)で、最初の版が承認されるまでは Asciidoctor の動作が言語の定義とされている。ahx も Asciidoctor 2.0.26 を基準にする。

以下の説明には、次の構文が出てくる。

- `:a: 値` は文書属性 `a` を定義し、`:!a:` は取り消す。本文に `{a}` と書くと、値に置き換わる。
- `ifdef::a[]` から `endif::[]` までの行は、`a` が定義されているときだけ読まれる。`ifeval` は条件を式で書く。
- `include::x.adoc[]` は、その行を `x.adoc` の中身に置き換える。

### 証明のために合わせない

証明したい3つの性質を、Asciidoctor 自身は満たしていない。「Asciidoctor と同じ」と「証明できる」が両立しないので、ahx は証明のほうを優先する。

| 証明する性質 | Asciidoctor 2.0.26 | ahx |
|---|---|---|
| 必ず終わり、出力の大きさは「入力 + 予算」に比例する範囲に収まる | `include` は深さしか制限しない(上限は64)。5行のファイルの中の1段落が、深さ14で32,767段落に増える | 増やしてよい文字数の合計(予算)を制限する |
| 生の HTML は、書き手か実行する人が明示した場所にしか出ない | `[quote,<b>x</b>]` の引用元や、`[role='a" onclick="x']` の値がそのまま出る | エスケープする |
| 同上 | 文書属性の値を、定義の時点でエスケープする。`:a: a<b` のとき、`ifeval::["{a}" == "a<b"]` は偽になり、`include::{a}.adoc[]` は `a<b.adoc` を取り込まない | 値は書かれたとおりに持つので、真になり、取り込む |
| 生の HTML の中を除いて、タグは正しく入れ子になる | `*a _b* c_` が `<strong>a <em>b</strong> c</em>` になる | 入れ子になる形で出す。どの記号を優先するかは段階3で決める |

### 読む順序が違うので合わない

Asciidoctor は、リストや区切りブロックの行をまとめて先読みしてから、その中を解釈する。ahx は上から1行ずつ解釈するので、結果が変わる書き方がある。いま分かっているのは、次のものである。段階2で増えるかもしれない。

| 書き方 | Asciidoctor 2.0.26 | ahx |
|---|---|---|
| ブロックの中で文書属性を定義し、同じブロックの中の `ifdef`、`ifeval`、`include` のパスで使う | まだ見えない | 見える |
| リストの中で文書属性を定義し、リストのすぐ後の `ifdef`、`ifeval`、`include` のパスで使う | まだ見えない | 見える |
| ブロックの最後の行か、`[comment]` を付けたブロックの直前で文書属性を定義し、後の本文に `{a}` と書く | 見えない | 見える |
| ブロックの中のコメント(`////`)や、取り込んだファイルから続くコメントに `ifdef` を書く | 効く | 効かない |
| `----` を閉じないまま、文書を終える | 警告の位置がずれることがある | 開いた行を報告する |

1つ目の例として、次の文書を Asciidoctor に渡すと `t` が消える。

```asciidoc
====
:a:
ifdef::a[]
t
endif::[]
====
```

ahx の規則は「上の行で定義した文書属性はどこからでも見える」と「コメントの中では `ifdef` が効かない」の2つで済む。仕様策定の場に向けても、[文書を上から順に評価する提案](https://github.com/ggrossetie/asciidoc-preprocessor)が出ている。

### 比較のときの扱い

合わせないと決めた違いは、起きる条件をモデルに書いておく。文書がその条件に当てはまれば、モデルは答えに印を付ける。印のある文書は Asciidoctor との比較から外し、印のない食い違いは、すべて直すべき間違いとして扱う。walkthrough に出てくる `over` が、その最初の例である。

[Asciidoctor 自身のドキュメント](https://github.com/asciidoctor/asciidoctor/tree/v2.0.26/docs)にある `.adoc` ファイル100個をすべて調べたところ、読む順序の違いとタグの入れ子の違いが表れる文書は1つもなかった。引用ブロックは使われていないので、引用元をエスケープする影響はわかっていない。文書属性の値の持ち方が変わる文書は、1つある。`:ge: &#8805;` と定義し、本文に `{ge}` と書いて ≥ を表示している。この表示は変えない。本文に置いた値の中の文字参照を、段階3で文字として読む。

## 設計

```text
文書 → リーダー ⇄ ブロック → インライン → ASG → HTML の木 → 文字列
```

| 段 | すること |
|---|---|
| リーダー | 文書属性を管理し、`include` や `ifdef` を処理して、行を1つずつ渡す |
| ブロック | 段落、リスト、表などに分ける |
| インライン | 本文の `{a}` を値に置き換え、強調やリンクを読む |
| ASG | 文書の意味を表す木(Abstract Semantic Graph)。JSON にすると、[公式の互換性テスト](https://gitlab.eclipse.org/eclipse/asciidoc-lang/asciidoc-tck)(TCK)の期待値と照合できる |
| HTML の木 | 要素と文字列を型で組み立て、最後に一度だけ文字列にする |

```text
core/          Blood。リーダーから HTML まで。ファイルにもネットワークにも触れない
cli/           Blood。コマンドラインと、ファイルの読み書き
spec/          Lean。モデルと定理
reference.rb   Ruby。同じ文書を Asciidoctor に渡す
```

モデルを書くのは、リーダー、インライン、HTML の3つに限る。リーダーの動作は行がどのブロックの中にあるかで変わるので、ブロックの始まりと終わりの規則はリーダーのモデルに含める。残りは Blood と Asciidoctor を直接比べる。

### リーダーとブロックは同じ状態を見る

`include` と `ifdef` を C のプリプロセッサのように先に片づけると、Asciidoctor と結果がずれる。`ifdef` は本文の途中で定義された文書属性を参照し、ある行が文書属性の定義かどうかは、その行がどのブロックの中にあるかで決まるからである。

| 行のある場所 | `ifdef::a[]` | `:a:` |
|---|---|---|
| ブロックの外 | 効く | 文書属性の定義 |
| 段落の途中 | 効く | 本文 |
| `----`(コードなどの表示)の中 | 効く | 本文 |
| `////`(コメント)の中 | 効かない | 無視される |

そこで両者の状態を1つにまとめ、「状態と1行を受け取って次の状態を返す」関数で、文書を先頭から畳み込む。この形なら Lean でも Blood でもほぼ同じに書け、証明もしやすい。

取り込んだファイルの中で `ifdef` や `include` が効くのは、Asciidoctor と同じく、拡張子が `.adoc`、`.asciidoc`、`.asc`、`.ad`、`.txt` のときだけにする。ソースコードなどは、書かれたとおりに入る。

### 増える量を予算で止める

深さの制限だけでは足りない。次のファイル `self.adoc` は、深さ10で `t` が2,047段落、深さ14で32,767段落になる。

```asciidoc
t

include::self.adoc[]

include::self.adoc[]
```

文書属性でも同じことが起きる。`:a1: {a0}{a0}`、`:a2: {a1}{a1}` と続けると、1行ごとに値の長さが倍になる。20回重ねた23行の文書を `asciidoctor` コマンドで変換すると、10 MB の HTML になった。

そこで、増やしてよい文字数の合計を「予算」として最初に決める。`include`、文書属性の展開、相互参照のように、ほかの場所の文字列を写す処理は、写した文字数を予算から引く。足りなければ写さず、元の書き方のまま残してエラーを報告する。1行読むたびに「残りの予算 + 残りの入力」が必ず減るので、処理は必ず終わる。深さの制限も、互換のために残す。

### 生の HTML は別の型にする

エスケープされる文字列と生の HTML を別の型にし、生の HTML を作れる場所を次の4つに絞る。

- passthrough(`+++…+++`、`pass:[…]`、`++++` など)
- `subs` でエスケープを外したブロック
- コマンドラインや API から渡された文書属性
- ファイルの中身をそのまま埋め込む機能(docinfo、SVG のインライン展開、スタイルシート)

文書の中で定義された文書属性は、書かれたとおりの文字列として持ち、HTML に書き出すときにエスケープする。Asciidoctor は定義の時点で `<`、`>`、`&` だけをエスケープする。`"` は残るので、`:x: a" onclick="y` と定義して `[.{x}]#t#` と書くと、`<span class="a" onclick="y">` が出る。

証明では、生の HTML を含まない木について、書き出した文字列をタグ1つ、文字1つの単位(字句)に読み直すと、もとの木から作った字句の列に戻ることを示す。戻るなら、本文や HTML の属性値がタグに化けることはない。

### Blood で書くうえでの決めごと

- **版を固定する。** Blood は [1.0 まで互換性を保たない](https://github.com/anomalyco/blood#readme)と明言している。`package.blood` の `toolchain` で 0.0.22 に固定し、更新は独立した作業にする。本体を書き直すことになっても、Lean のモデルと比較用の文書は残る。
- **文法規則は1つずつ関数にする。** Blood の[クロージャは引数の位置に直接書くことしかできない](https://github.com/anomalyco/blood/blob/v0.0.22/docs/guide/language.md)ので、小さなパーサーを値として組み合わせるライブラリ(パーサーコンビネータ)は作れない。
- **HTML の型は自作する。** 開発版にある `pkg/html` は、0.0.22 には含まれていない。
- **`requires` と `ensures` を証明の代わりにしない。** これは実行時の検査で、違反した入力が来たときに停止するだけである。

## 段階

| 段階 | 作るもの | 終わりの条件 |
|---|---|---|
| 1. リーダー | walkthrough のコードを土台に、`ifndef`、`ifeval`、文書属性の値と展開、`include` の `lines` や `tags` を加える。予算は文字数で数える。各行に元のファイル名と行番号を持たせ、相対パスの解決とエラーの表示に使う | 停止と大きさの定理が通る。3者の比較が CI で動き、印のない食い違いが0件。本体にわざと入れた間違いを、比較がすべて見つける |
| 2. ブロックと ASG | 見出し、リスト、区切りブロック、表。ASG の JSON 出力 | 公式テストのうち、ブロックのケースに全件合格。上の100文書で、ブロックの木が一致 |
| 3. インライン | 強調、リンク、マクロ、本文の `{a}`、passthrough | 公式テストのうち、インラインのケースに全件合格。記号を並べた短い文字列の総当たりで、印のない食い違いが0件 |
| 4. HTML | HTML の木と書き出し | エスケープと入れ子の定理が通る。同じ100文書で、HTML が DOM として一致 |
| 5. コマンド | `ahx doc.adoc`。`-a`、`-o`、`-s`、`-S` と、予算の指定、`include` で読める範囲の制限 | 同じ100文書で、同じ引数の `asciidoctor` と同じ DOM になる |

- 行の種類が30に増えると、5行までの総当たりは約2,500万通りになる。種類が増えたら総当たりは3行までにし、それより長い文書は乱数で作る。
- 公式テストはまだ十数件しかない([swift-asciidoc の README](https://github.com/osantana-ltda/swift-asciidoc) による)。合格は必要条件にとどまる。
- HTML を文字列ではなく DOM で比べるのは、`"` を `&quot;` と書くかどうかのような、意味の変わらない差を無視するためである。
- 食い違いが最も多く出るのは段階3だと見ている。Asciidoctor のインライン処理は、正規表現の置き換えを決まった順に重ねたものである。文法として書き直すと、記号がもつれた文字列の扱いが変わる。

まず article 文書の HTML5 出力を対象にし、book は段階5のあとに加える。DocBook、man page、PDF、Ruby の拡張 API、テンプレートは扱わない。

参考にする実装:

- [asciidoc-preprocessor](https://github.com/ggrossetie/asciidoc-preprocessor)(JavaScript)。Asciidoctor と動作を比べた108例がある。段階1で比べる文書の下敷きにする。
- [acdc](https://github.com/nlopes/acdc)(Rust)。文法を PEG で書き、`include` の総量にも上限を設けている。
- [asciidoc-parser](https://github.com/asciidoc-rs/asciidoc-parser)(Rust)。article の文法を一通り実装している。
- [`pkg/md`](https://github.com/anomalyco/blood/tree/v0.0.22/pkg/md)(Blood)。Blood に付属する Markdown パーサーで、コードの組み立て方の手本にする。

## 次にやること

段階1を issue に分けた。上から順に、1つの issue を1つの PR にして進める。

1. [#1](https://github.com/seiei-sogen/ahx/issues/1) **所有者が決める。** Asciidoctor に[合わせない所](#asciidoctor-に合わせるところ合わせないところ)を、案のとおりにするか。答えが出るまでは、案のとおりに進める。
2. [#2](https://github.com/seiei-sogen/ahx/issues/2) walkthrough のコードをファイルにし、3者の比較を CI で動かす。
3. [#3](https://github.com/seiei-sogen/ahx/issues/3) 比べる文書を、短い総当たりと乱数に分け、取り込むファイルの中身も変える。
4. [#4](https://github.com/seiei-sogen/ahx/issues/4) `ifndef` など条件の行の残りの書き方と、行末の空白、1行コメントを読む。
5. [#5](https://github.com/seiei-sogen/ahx/issues/5) 文書属性に値を持たせ、展開した文字数を予算から引く。
6. [#6](https://github.com/seiei-sogen/ahx/issues/6) `ifeval` の式を読む。
7. [#7](https://github.com/seiei-sogen/ahx/issues/7) 各行に行番号を持たせ、エラーの種類と位置を返す。
8. [#8](https://github.com/seiei-sogen/ahx/issues/8) `include` で本物のファイルを読む。
9. [#9](https://github.com/seiei-sogen/ahx/issues/9) `include` の `lines` と `tags` で、ファイルの一部だけを取り込む。ここまでで段階1が終わる。
10. [#10](https://github.com/seiei-sogen/ahx/issues/10) 段階2に入る前に、公式テストの中身を調べ、段階2と3の終わりの条件を決め直す。

作業の手順は、スキル [`pipe`](.claude/skills/pipe/SKILL.md) にまとめてある。Claude Code で `/pipe 2` のように issue の番号を渡すと、調査から PR まで進む。PR を立てる直前に、作業で分かったことをスキル自体にも反映し、同じ PR に入れる。マージは、所有者が頼んだときだけ行う。

## Walkthrough

リーダーの小さな試作で、上の3つの確かめ方を一通り動かす。扱うのは、段落、`----`、`////`、文書属性の定義と取り消し、`ifdef`、`include` だけである。

### 0. 用意する

- Blood 0.0.22(macOS 15 以降の Apple Silicon、または Linux。Clang 16 以降が必要)

  ```sh
  curl -fsSLO https://raw.githubusercontent.com/anomalyco/blood/HEAD/tools/install/install.sh
  sh install.sh --version 0.0.22
  export PATH="$HOME/.blood/bin:$PATH"
  ```

- Lean 4。[elan](https://github.com/leanprover/elan) を入れておけば、必要な版が自動で入る。
- Asciidoctor 2.0.26。`gem install asciidoctor -v 2.0.26` で入る。

このリポジトリのディレクトリで次を実行すると、隣に作業用のディレクトリができ、以下に出てくるファイルが README から取り出されて入る。手で写す必要はない。

```sh
mkdir -p ../ahx-walkthrough/spec ../ahx-walkthrough/core && cd ../ahx-walkthrough &&
awk '/^<!-- file:/ { f = $3; next }
     /^```/ && f   { if (p) f = ""; p = !p; next }
     p             { print > f }' "$OLDPWD/README.md"
```

### 1. Asciidoctor の動作を見る

文書を行の配列で受け取り、Asciidoctor が作ったブロックを JSON で返すスクリプトを用意する。`include::x.adoc[]` は、4行の決まった中身に置き換わるようにしてある。

<!-- file: reference.rb -->
`reference.rb`

```ruby
# 1行に1文書(行の JSON 配列)を読み、Asciidoctor の結果を JSON で1行ずつ書く
require 'asciidoctor'
require 'json'

Asciidoctor::LoggerManager.logger.level = 5   # 警告を表示しない
X = [':a:', 'ifdef::a[]', 't', 'endif::[]']
include_x = proc do
  include_processor do
    handles? { |target| target == 'x.adoc' }
    process { |_doc, reader, target, attrs| reader.push_include X, target, target, 1, attrs }
  end
end
$stdin.each_line do |line|
  doc = Asciidoctor.load JSON.parse(line), safe: :safe, extensions: include_x
  blocks = doc.blocks.map { |b| { lines: b.lines, name: b.context } }
  puts JSON.generate(blocks: blocks, over: false)   # Asciidoctor に予算はない
end
```

```sh
ruby reference.rb <<'EOS'
["////","ifdef::a[]","////","t"]
["----","ifdef::a[]","t","endif::[]","----"]
["t",":a:","ifdef::a[]","u","endif::[]"]
EOS
```

```json
{"blocks":[{"lines":["t"],"name":"paragraph"}],"over":false}
{"blocks":[{"lines":[],"name":"listing"}],"over":false}
{"blocks":[{"lines":["t",":a:"],"name":"paragraph"}],"over":false}
```

1つ目では、`////` の中の `ifdef` は無視された(効いていれば、あとの `t` が消える)。2つ目では、`----` の中の `ifdef` が効いて `t` が消えた。3つ目では、段落の途中の `:a:` が定義にならず、本文として残った。

### 2. モデルを書き、定理を証明する

`St` が、リーダーとブロックパーサーの共有する状態である。`feed` がブロックパーサー、`run` がリーダーにあたる。予算に収まらない `include` は本文として残し、`over` の印を付ける。文書属性の値はまだ扱わないので、予算は行数で数える。

<!-- file: spec/Ahx.lean -->
`spec/Ahx.lean`

```lean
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
```

`run` が必ず終わることは、`termination_by` の行を根拠に Lean が確かめている。`include` で行が増えても、その分だけ予算が減る。

定理 `parse_size` は、何を `include` しても、ブロックの数とその中の行数の合計が「予算 + 入力の行数」の2倍を超えないことを述べている。出力が正しいとは言っていない。何も出力しないパーサーでも、この定理は成り立つ。正しさは手順4の比較で確かめる。

残りは、比較用の文書を作り、標準入力の文書に答えるプログラムである。

<details>
<summary><code>spec/Main.lean</code> とビルド設定</summary>

<!-- file: spec/Main.lean -->
`spec/Main.lean`

```lean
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
```

<!-- file: spec/lakefile.toml -->
`spec/lakefile.toml`

```toml
name = "spec"
defaultTargets = ["ahx-spec"]

[[lean_lib]]
name = "Ahx"

[[lean_exe]]
name = "ahx-spec"
root = "Main"
```

<!-- file: spec/lean-toolchain -->
`spec/lean-toolchain`

```text
leanprover/lean4:v4.35.0
```

</details>

```sh
(cd spec && lake build)
```

出力の中に、次の行がある。

```text
info: Ahx.lean:97:0: 'parse_size' depends on axioms: [propext, Classical.choice, Quot.sound]
```

表示された3つは Lean の標準の公理である。この定理の証明に穴があれば、ここに `sorryAx` が出る。

### 3. 本体を書く

関数の名前と場合分けは、モデルにそろえてある。

<!-- file: core/reader.blood -->
`core/reader.blood`

```rust
namespace ahx

/// リーダーが知る必要のある、ブロックの文脈。
@derive(Copy, Eq) priv enum Ctx { Boundary, Para, Listing, Comment }

@derive(std.Json) pub struct Block { lines: Vec<str>, name: str }

@derive(std.Json) pub struct Doc {
    blocks: Vec<Block>
    over: bool            // 予算に収まらない include があった
}

priv struct State {
    attrs: Set<str>
    conds: Vec<bool>      // 開いている ifdef の真偽。内側が末尾
    ctx: Ctx
    blocks: Vec<Block>
    over: bool
}

/// `include` 先を読む。実行時はファイル、テストではメモリ上の表を渡す。
pub service Files { fn read(path: str) -> Option<Vec<str>> }

priv fn between(pre: str, post: str, l: str) -> Option<str> {
    if l.starts_with(pre) && l.ends_with(post) && pre.len() + post.len() < l.len() {
        .Some(l[pre.len()..l.len() - post.len()].clone())
    } else { .None }
}

priv fn State.start(mut st: State, ctx: Ctx, name: str, move lines: Vec<str>) {
    st.ctx = ctx
    st.blocks.push(Block { lines, name: name.clone() })
}

priv fn State.push(mut st: State, l: str) {
    let last = st.blocks.len() - 1
    st.blocks[last].lines.push(l.clone())
}

/// 段落の途中でもブロックを始める行なら、始めて true を返す。
priv fn State.fence(mut st: State, l: str) -> bool {
    if l == "----" { st.start(.Listing, "listing", []); return true }
    if l == "////" { st.ctx = .Comment; return true }
    false
}

/// ブロックパーサー。1行で状態を1歩進める。
priv fn State.feed(mut st: State, l: str) {
    match st.ctx {
        .Listing => { if l == "----" { st.ctx = .Boundary } else { st.push(l) } }
        .Comment => { if l == "////" { st.ctx = .Boundary } }
        .Para => { if l == "" { st.ctx = .Boundary } else if !st.fence(l) { st.push(l) } }
        .Boundary => {
            if l == "" || st.fence(l) { return }
            if between(":!", ":", l) is .Some(a) { let _ = st.attrs.remove(a); return }
            if between(":", ":", l) is .Some(a) { let _ = st.attrs.insert(a); return }
            st.start(.Para, "paragraph", [l.clone()])
        }
    }
}

/// 文書全体を読む。`budget` は `include` で足してよい行数の合計。
pub fn parse(move doc: Vec<str>, budget: u64) -> Doc needs { Files } {
    let st = State { attrs: Set.new(), conds: [], ctx: .Boundary, blocks: [], over: false }
    let left = budget
    let todo = move doc
    while todo.len() > 0 && todo[todo.len() - 1] == "" { let _ = todo.pop() ?? "" }  // 末尾の空行は捨てる
    todo.reverse()
    while (try todo.pop()) is .Ok(l) {
        if st.ctx == .Comment { st.feed(l); continue }
        if between("ifdef::", "[]", l) is .Some(a) { st.conds.push(st.attrs.contains(a)); continue }
        if l == "endif::[]" { let _ = st.conds.pop() ?? true; continue }
        if st.conds.contains(false) { continue }
        if between("include::", "[]", l) is .Some(path) {
            if Files.read(path) is .Some(body) {
                if body.len() <= left {
                    left -= body.len()
                    body.reverse()
                    todo.append_move(move body)
                    continue
                }
                st.over = true
            }
        }
        st.feed(l)
    }
    Doc { blocks: move st.blocks, over: st.over }
}
```

`Files` は、`include` 先の読み方を外から渡すための service である。`needs { Files }` と書いた関数は、呼び出し側が実装を渡さなければコンパイルできない。比較では固定の表を渡し、段階5ではファイルを読む実装を渡す。

<details>
<summary><code>core/main.blood</code> とパッケージ設定</summary>

<!-- file: core/main.blood -->
`core/main.blood`

```rust
namespace ahx

pub layer Table: Files {
    fn read(path: str) -> Option<Vec<str>> {
        if path == "x.adoc" { .Some([":a:", "ifdef::a[]", "t", "endif::[]"]) } else { .None }
    }
}

/// 1行に1文書(行の JSON 配列)を読み、結果の JSON を1行ずつ書く。
pub fn main() needs { std.sys.Stdio } fails { std.sys.IoError, std.Malformed, std.json.Bad } {
    let input = std.sys.Stdio.read_all_bytes(std.u64.MAX)?.to_str()?
    let out = std.bytes.Bytes.new()
    provide { Table } {
        for line in input.lines() {
            out.push_str(std.json.encode(parse(std.json.decode<Vec<str>>(line)?, 4)))
            out.push_byte('\n')
        }
    }
    std.sys.Stdio.write_out(out.view_of())?
}
```

<!-- file: core/package.blood -->
`core/package.blood`

```rust
Package {
    name: "ahx"
    entry: "ahx.main"
    toolchain: "0.0.22"
}
```

</details>

### 4. 3つを突き合わせる

10種類の行を5行まで並べた文書は、全部で111,111通りある。乱数で選ばず、短い順にすべて試す。こうすれば、最初に見つかった食い違いが最短の例になる。

予算は `include` 1回分の4行にしてあるので、2回目の `include` で予算が尽きる文書も含まれる。Asciidoctor には予算がないので、`over` の印が付いた文書は、その比較から外す。

<!-- file: compare.sh -->
`compare.sh`

```sh
set -e
(cd spec && lake build)
(cd core && blood build -o ../ahx)
spec/.lake/build/bin/ahx-spec cases 5 > cases.jsonl
spec/.lake/build/bin/ahx-spec < cases.jsonl > lean.jsonl
./ahx < cases.jsonl > blood.jsonl
ruby reference.rb < cases.jsonl > ruby.jsonl
paste cases.jsonl lean.jsonl blood.jsonl | awk -F'\t' '$2 != $3' > diff-blood.tsv
# 予算を超えた文書は、Asciidoctor と違ってよい
paste cases.jsonl lean.jsonl ruby.jsonl | awk -F'\t' '$2 != $3 && $2 !~ /"over":true/' > diff-ruby.tsv
for other in blood ruby; do
  echo "lean と $other の食い違い: $(wc -l < diff-$other.tsv) 件"
  head -1 diff-$other.tsv
done
echo "予算を超え、ruby と比べなかった文書: $(grep -c '"over":true' lean.jsonl) 件"
```

```sh
sh compare.sh
```

最後に、次の3行が出る。

```text
lean と blood の食い違い: 0 件
lean と ruby の食い違い: 0 件
予算を超え、ruby と比べなかった文書: 5317 件
```

かかる時間のほとんどは Asciidoctor の約10秒である。`cases 5` を `cases 6` にした1,111,111通りでも、食い違いは0件だった。

### 5. わざと間違える

**本体だけの間違い。** 予算を引き忘れたことにする。`core/reader.blood` から次の1行を消し、`sh compare.sh` を実行する。

```rust
                    left -= body.len()
```

```text
lean と blood の食い違い: 5317 件
["include::x.adoc[]","include::x.adoc[]"]	{"blocks":[{"lines":["t","include::x.adoc[]"],"name":"paragraph"}],"over":true}	{"blocks":[{"lines":["t",":a:","t"],"name":"paragraph"}],"over":false}
lean と ruby の食い違い: 0 件
予算を超え、ruby と比べなかった文書: 5317 件
```

左から、文書、モデルの答え、本体の答えである。止まるはずの2回目の `include` が、本体では展開された。定理はモデルについてのものなので、本体が間違えても通ったままである。見つけたのは、モデルと本体の比較だけである。

**モデルと本体に共通の誤解。** 消した行を戻す。次に「`----` は段落の途中でもブロックを始める」という規則を知らなかったことにして、両方を書き換え、もう一度 `sh compare.sh` を実行する。

- `spec/Ahx.lean` の `(st.fence l).getD (st.push l)` を `st.push l` にする。
- `core/reader.blood` の `else if !st.fence(l) { st.push(l) }` を `else { st.push(l) }` にする。

```text
lean と blood の食い違い: 0 件
lean と ruby の食い違い: 12440 件
["t","----"]	{"blocks":[{"lines":["t","----"],"name":"paragraph"}],"over":false}	{"blocks":[{"lines":["t"],"name":"paragraph"},{"lines":[],"name":"listing"}],"over":false}
予算を超え、ruby と比べなかった文書: 5845 件
```

定理はそのまま通り、モデルと本体も全件一致する。見つけたのは Asciidoctor との比較だけである。確かめたら、両方を元に戻す。

**比べる行の不足。** 比較に使う行が足りなければ、間違いは見つからない。その不足も、わざと間違えることで見つけられる。本体に13種類の間違いを1つずつ入れて試したところ、行の一覧に `ifdef::b[]` がないと、「最も内側の `ifdef` だけを見る」という間違いを見逃した。この行を加えると、13種類すべてで食い違いが出た。

### 6. 食い違いが出たら

1. 本体の間違いなら、本体を直す。
2. モデルの間違いなら、モデルを直し、定理をもう一度通してから、本体を合わせる。
3. [合わせないと決めた違い](#asciidoctor-に合わせるところ合わせないところ)なら、起きる条件をモデルに書き、印を付ける。

段階1以降は、扱う行の種類を増やしながら、手順1から6を繰り返す。
