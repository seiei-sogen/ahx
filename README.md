# ahx

AsciiDoc の文書を HTML に変換するプログラム。[Asciidoctor](https://asciidoctor.org/)(Ruby 製)と同じ結果を出すことを目標に、本体を [Rust](https://www.rust-lang.org/) で、動作の仕様と証明を [Lean 4](https://lean-lang.org/) で書く。

> **計画段階。** 動くのは、リーダーの小さな試作だけである。この README の前半は計画、後半はその試作を手元で動かす [walkthrough](#walkthrough) である。本文の数値と動作は、2026年12月に Rust 1.100.1、Lean 4.35.0、Asciidoctor 2.0.26 で確かめた。

## 進め方

Rust のコードを Lean で直接証明する道具(Aeneas など)は、ahx に使えるかをまだ試していない。そこで、認可エンジン [Cedar](https://github.com/cedar-policy/cedar-spec) の開発で使われている方法を借りる。間違えやすい部分だけを Lean でも小さく書き(以下「モデル」と呼ぶ)、定理はモデルについて証明する。そのうえで、モデルと Rust の本体に同じ文書を大量に読ませ、答えが一致することを確かめる。

モデルが AsciiDoc を誤解していると、定理が通り、本体と一致していても、結果は間違っている。だから Asciidoctor とも比べる。

| 確かめ方 | 見つかる間違い | 見逃す間違い |
|---|---|---|
| モデルの定理 | 処理が終わらない、出力が膨れ上がる、エスケープが漏れる | 本体の間違い、AsciiDoc の誤解 |
| モデルと本体の比較 | 本体の間違い | モデルと本体に共通する誤解、比べていない文書での間違い |
| モデルと Asciidoctor の比較 | AsciiDoc の誤解 | 比べていない文書での誤解 |

[`run_all_checks.sh`](verification/run_all_checks.sh) が、この3つをまとめて動かす。ほかに、Lean の版、証明の穴(`sorry` など)、本体の lint も調べ、最後に、答えと本体に間違いをわざと入れ、比較が見つけるかを確かめる。どれか1つでも失敗すれば、そこで止まる。GitHub Actions は、push と PR のたびに `run_all_checks.sh` を動かし、続けて [`verify_readme_walkthrough.rb`](verification/verify_readme_walkthrough.rb) で、下の [walkthrough](#walkthrough) の出力が記載のとおりかを見る。

ほかの方法も検討した。

| 方法 | 証明が届く範囲 | 判断 |
|---|---|---|
| 上の方法 | モデル。本体とは大量の比較で結ぶ | 採用 |
| [code-proof](https://github.com/facebookresearch/code-proof) の breeze | 選んだ数個の関数。AI エージェントが Lean に書き写して証明する | 補助。エスケープのような小さな関数のバグ探しに使う |
| code-proof の flight | 本体のコードそのもの。機械的に Lean に翻訳して証明する | 見送り。同梱の15言語に Rust があるかは、まだ確かめていない。なければ、意味論を自分で書いて保守することになる |
| Aeneas、Kani、Verus | Rust のプログラム | 候補。本体を Rust に替えたので選べるようになった。文字列や `HashSet` を使う ahx のコードを扱えるかは、まだ試していない |
| code-proof の cert | C のプログラム | 使えない。C 専用である |

## Asciidoctor に合わせるところ、合わせないところ

AsciiDoc の公式仕様は[策定中](https://projects.eclipse.org/projects/asciidoc.asciidoc-lang)で、最初の版が承認されるまでは Asciidoctor の動作が言語の定義とされている。ahx も Asciidoctor 2.0.26 を基準にする。できあがる HTML を変えるのは、証明のための3つだけである(2026年12月28日、所有者の判断。[#1](https://github.com/seiei-sogen/ahx/issues/1))。[エラーと警告](#エラーと警告)にも、違う所がある。

以下の説明には、次の構文が出てくる。

- `:a: 値` は文書属性 `a` を定義し、`:!a:` は取り消す。本文に `{a}` と書くと、値に置き換わる。
- `ifdef::a[]` から `endif::[]` までの行は、`a` が定義されているときだけ読まれる。`ifeval` は条件を式で書く。
- `include::x.adoc[]` は、その行を `x.adoc` の中身に置き換える。

### 証明のために合わせない

証明したい3つの性質を、Asciidoctor 自身は満たしていない。「Asciidoctor と同じ」と「証明できる」が両立しないので、ahx は証明のほうを優先する。

| 証明する性質 | Asciidoctor 2.0.26 | ahx |
|---|---|---|
| 必ず終わり、出力の大きさは、決めた上限に収まる | `include` は深さしか制限しない(上限は64)。5行のファイルの中の1段落が、深さ14で32,767段落に増える。表のセルを `100000*\|x` と繰り返す20バイトの文書は、10.8 MB の HTML になる | `include` や `{a}` の展開で増やしてよい文字数(予算)と、できあがる HTML の文字数に、[上限を置く](#増える量を予算で止める) |
| 生の HTML は、書き手か実行する人が明示した場所にしか出ない | `[quote,<b>x</b>]` の引用元や、`[role='a" onclick="x']` の値がそのまま出る。`http://x.org"onclick="a` のリンクには `onclick` が付く | `[…]` に直接書いたタグは、HTML ではなく文字として出す。`'…'` で囲んだ値の中のリンクや強調と、代替テキストの `(C)` などの置き換えは、Asciidoctor と同じにする。HTML の属性に入る値は、文書属性の値も含めて、その属性の中に収める。リンク先や画像の URL は `"` の手前で切り、表示する文字は変えない |
| 生の HTML の中を除いて、タグは正しく入れ子になる | `*a _b* c_` が `<strong>a <em>b</strong> c</em>` になる | 交わる所でタグを閉じる。`strong`、`em`、`code`、`a`、`b` だけは、後ろに文字か別の開始タグが来たら、その直前で開き直す。例は `<strong>a <em>b</em></strong><em> c</em>` になり、ブラウザが作る DOM は Asciidoctor と変わらない。脚注や画像の代替テキストの中で強調を閉じるような、まれな書き方では、DOM も変わる |

### 読む順序は合わせる

Asciidoctor は、リストや区切りブロックの行をまとめて先読みしてから、その中を解釈する。本文の `{a}` は、文書の全体をブロックに分けた後で、値に置き換える。そのため、上の行で定義した文書属性が、まだ使えない所がある。たとえば、次の文書を Asciidoctor に渡すと `t` が消える。

```asciidoc
====
:a:
ifdef::a[]
t
endif::[]
====
```

ahx も、同じ結果にする。上から1行ずつ読む形は変えずに、文書属性の値を3組持ち、定義が入る時期を、値を使う所ごとに分ける。

| 値を使う所 | 定義が入る時期 |
|---|---|
| 見出し(`id` が付くとき)、`image::` のパス、`[…]` の行など | すぐに入る。文書の題名だけは、ヘッダーを読み終えてから置き換える |
| `ifdef` などの条件の行と、`include` のパス | ブロックの外の定義は、すぐに入る。ブロックかリストの項目の中の定義は、いちばん外側のブロックか項目が終わってから入る。リストの終わりは次の行を読むまで分からないので、リストのすぐ後の行では、まだ入っていない |
| 本文 | 次のブロックか見出しが始まるときに入る。その前に、外側のブロックか項目が終わるか、`[comment]` を付けたブロック(段落か `--`)が来ると、入らずに消える |

場所ごとの規則と例外、確かめた文書の数は、[issue #1 の計画](docs/issues/20261228/issue-1/implementation-plan.adoc)に書いた。

仕様の作業部会には、いまの動作に近い読み方と、[ブロックの中の定義が、次の行の `ifdef` からも見える読み方](https://github.com/ggrossetie/asciidoc-preprocessor/blob/main/SPEC.md)の、両方が提案されている。

### エラーと警告

種類と位置を合わせ、文面は合わせない。予算と HTML の上限を超えたときのエラーのほかに、次の3つが Asciidoctor と違う。

- 定義がまだ入っていない所で、その文書属性が使われたら、ahx は警告を出す。Asciidoctor は何も知らせないので、この警告は、モデルと本体の間でだけ比べる。
- `----` を閉じないまま終わる文書の警告は、`----` を書いた行を指す。Asciidoctor の警告は、取り込んだファイルの0行目のような、ない行を指すことがある。`====` や `....` でも同じことが起きる。それをどうするかは、段階2で決める。
- 閉じていない `ifdef` のエラーは、`ifdef` を書いた行を指す。`asciidoctor` コマンドでは、ふつう文書の最後の行になる。API に `sourcemap: true` を渡せば、Asciidoctor も `ifdef` の行を指す。

### 比較のときの扱い

合わせないと決めた違いは、起きる条件をモデルに書いておく。文書がその条件に当てはまれば、モデルは答えと一緒に印を出す。印のある文書は Asciidoctor との比較から外し、印のない食い違いは、すべて直すべき間違いとして扱う。いまの印は、次の2つである。

| 印 | 付ける文書 |
|---|---|
| `includeExceededBudget` | 予算に収まらない `include` があり、本文として残した |
| `commentContinuedPastIncludedFile` | 取り込んだファイルで開いたコメントが、ファイルの終わりを越えて続いた |

`includeExceededBudget` は本体の答えにもあり、モデルと本体の比較では、これが同じかも見る。

合わせない所が、実在の文書に影響するかも調べた。Git、Quarkus、OpenShift など19のリポジトリから集めた、中身の違う9,101文書である。結果が変わるのは、URL に `"` がある7件だけだった。消えるのは意味のない HTML の属性で、リンク先と表示は変わらない。タグが交わる文書は101件あるが、DOM はどれも Asciidoctor と同じになる。まだ入っていない定義の警告は、Quarkus の1件に出る。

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
core/      Rust。リーダーから HTML まで。ファイルにもネットワークにも触れない
cli/       Rust。コマンドラインと、ファイルの読み書き(段階5で作る)
spec/      Lean。モデルと定理
verification/
  run_all_checks.sh               すべての検査を順に動かす
  verify_readme_walkthrough.rb    この README の walkthrough を動かし、出力が記載のとおりかを見る
  answer_comparison/
    compare_model_core_asciidoctor.rb        3つに同じ文書を読ませ、答えを比べる
    documents_to_compare.rb                  比べる文書を作る
    mismatches_with_model.rb                 モデルと答えの違う文書を見つけ、短くする
    answer_documents_with_asciidoctor.rb     文書を Asciidoctor に渡す
    detect_mistakes_injected_into_answers.rb 答えに間違いを1つずつ入れ、比較が見つけるかを見る
    detect_mistakes_injected_into_core.rb    本体に間違いを1つずつ入れ、比較が見つけるかを見る
development_environment/
  install_tools.sh                Linux(x86_64)に道具を入れる
```

モデルを書くのは、リーダー、インライン、HTML の3つに限る。リーダーの動作は行がどのブロックの中にあるかで変わるので、ブロックの始まりと終わりの規則はリーダーのモデルに含める。残りは本体と Asciidoctor を直接比べる。

### リーダーとブロックは同じ状態を見る

`include` と `ifdef` を C のプリプロセッサのように先に片づけると、Asciidoctor と結果がずれる。`ifdef` は本文の途中で定義された文書属性を参照し、ある行が文書属性の定義かどうかは、その行がどのブロックの中にあるかで決まるからである。

| 行のある場所 | `ifdef::a[]` | `:a:` |
|---|---|---|
| ブロックの外 | 効く | 文書属性の定義 |
| 段落の途中 | 効く | 本文 |
| `----`(コードなどの表示)の中 | 効く | 本文 |
| `////`(コメント)の中 | 効かない。ただし、ほかのブロックやリストの項目の中のコメントでは効く。取り込んだファイルで開いたコメントでも、そのファイルが終わった後の行では効く | 無視される |

そこで両者の状態を1つにまとめ、「状態と1行を受け取って次の状態を返す」関数で、文書を先頭から畳み込む。この形なら Lean でも Rust でもほぼ同じに書け、証明もしやすい。[3組の値](#読む順序は合わせる)も、この状態に持たせる。

取り込んだファイルの中で `ifdef` や `include` が効くのは、Asciidoctor と同じく、拡張子が `.adoc`、`.asciidoc`、`.asc`、`.ad`、`.txt` のときだけにする。ソースコードなどは、書かれたとおりに入る。

### 増える量を予算で止める

深さの制限だけでは足りない。次のファイル `self.adoc` は、深さ10で `t` が2,047段落、深さ14で32,767段落になる。

```asciidoc
t

include::self.adoc[]

include::self.adoc[]
```

文書属性でも同じことが起きる。`:a1: {a0}{a0}`、`:a2: {a1}{a1}` と続けると、1行ごとに値の長さが倍になる。20回重ねた23行の文書を `asciidoctor` コマンドで変換すると、10 MB の HTML になった。

そこで、増やしてよい文字数の合計を「予算」として最初に決める。`include` と文書属性の展開は、写した文字数を予算から引く。足りなければ写さず、元の書き方のまま残してエラーを報告する。1行読むたびに「残りの予算 + 残りの入力」が必ず減るので、処理は必ず終わる。深さの制限も、互換のために残す。

相互参照、目次、表のセルの繰り返し(`100000*|x`)のように、HTML にするときに増えるものは、できあがる HTML の文字数の上限で止める。超えたら、HTML を出さずに、エラーで終わる。同じ中身の繰り返しは、HTML にするまで展開せず、数のまま持つ。カウンターや脚注があって、写しごとに中身が変わるセルの扱いは、段階2で決める。

既定は、予算も HTML の上限も1億文字で、実行するときに変えられる。実在の大きな本が通る値にした。調べた中でいちばん大きい Vulkan の仕様書は、ビルドで作られるファイルを除いて、取り込む量が1,765万文字、HTML が1,835万文字だった。上の `self.adoc` は、1億文字を写した所で止まる。`100000*|x` の表と、値の長さを20回倍にした文書は、10 MB ほどの HTML になるが、既定では止まらない。止めるには、上限を小さくする。

### 生の HTML は別の型にする

エスケープされる文字列と生の HTML を別の型にし、生の HTML を作れる場所を次の4つに絞る。

- passthrough(`+++…+++`、`pass:[…]`、`++++` など)
- `subs` でエスケープを外したブロック
- 初めからある文書属性(`{lt}`、`{nbsp}` など)と、コマンドラインや API から渡された文書属性
- ファイルの中身をそのまま埋め込む機能(docinfo、SVG のインライン展開、スタイルシート)

文書の中で定義された文書属性の値は、書き手が書いた文字と、`{lt}` などから入った生の HTML を、区別して持つ。HTML に書き出すときに、文字だけをエスケープする。Asciidoctor は定義の時点で `<`、`>`、`&` だけをエスケープする。`"` は残るので、`:x: a" onclick="y` と定義して `[.{x}]#t#` と書くと、`<span class="a" onclick="y">` が出る。ahx は、HTML の属性に入れるときに、`"` もエスケープする。`href` や `src` に入れる URL だけは、`"` の手前で切る。

`ifeval` で比べるときと、`include` のパスにするときは、Asciidoctor の値と同じ文字列を使う。書き手が書いた `<`、`>`、`&` を、`&lt;`、`&gt;`、`&amp;` に置き換えたものである。`:a: a<b` のとき、`ifeval::["{a}" == "a<b"]` は偽になり、`include::{a}.adoc[]` は `a&lt;b.adoc` を探す。本文に置いた値の中の文字参照は、Asciidoctor と同じく、`&#8805;` なら ≥ と表示されるようにする(段階3)。

証明では、生の HTML を含まない木について、書き出した文字列をタグ1つ、文字1つの単位(字句)に読み直すと、もとの木から作った字句の列に戻ることを示す。戻るなら、本文や HTML の属性値がタグに化けることはない。

### Rust で書くうえでの決めごと

2026年12月28日に、本体を Blood から Rust に替えた(所有者の判断)。Blood は最初のコミットから3週間たたない言語で、1.0 まで互換性を保たないと明言している。Rust は安定していて、Rust 専用の証明の道具も試せる。Zig も 1.0 の前で、構造体のフィールドを非公開にできないので選ばなかった。

- **版を固定する。** [`core/rust-toolchain.toml`](core/rust-toolchain.toml) と `core/Cargo.lock` で固定し、更新は独立した作業にする。新しい版の clippy が警告を増やしても、関係のない PR の CI は失敗しない。
- **生の HTML の型は、フィールドを非公開にする。** [作れる場所を4つに絞る](#生の-html-は別の型にする)決まりを、コンパイラに確かめさせる。

## 段階

| 段階 | 作るもの | 終わりの条件 |
|---|---|---|
| 1. リーダー | いまの試作を土台に、`ifndef`、`ifeval`、文書属性の値と展開、`include` の `lines` や `tags` を加える。予算は文字数で数え、既定を1億文字にする。各行に元のファイル名と行番号を持たせ、相対パスの解決とエラーの表示に使う | 停止と大きさの定理が通る。3者の比較が CI で動き、印のない食い違いが0件。本体にわざと入れた間違いを、比較がすべて見つける |
| 2. ブロックと ASG | 見出し、リスト、区切りブロック、表。文書属性の[3組の値](#読む順序は合わせる)と、まだ入っていない定義の警告。ASG の JSON 出力 | 公式テストのうち、ブロックのケースに全件合格。[Asciidoctor 自身のドキュメント](https://github.com/asciidoctor/asciidoctor/tree/v2.0.26/docs)の100文書で、ブロックの木が一致。ブロックやリストの中で文書属性を定義する文書も比べて、印のない食い違いが0件 |
| 3. インライン | 強調、リンク、マクロ、本文の `{a}`、passthrough | 公式テストのうち、インラインのケースに全件合格。記号を並べた短い文字列の総当たりで、印のない食い違いが0件 |
| 4. HTML | HTML の木と書き出し。HTML の文字数の上限 | エスケープ、入れ子、文字数の上限の定理が通る。同じ100文書で、HTML が DOM として一致 |
| 5. コマンド | `ahx doc.adoc`。`-a`、`-o`、`-s`、`-S` と、予算と HTML の上限の指定、`include` で読める範囲の制限 | 同じ100文書で、同じ引数の `asciidoctor` と同じ DOM になる |

- 公式テストはまだ十数件しかない([swift-asciidoc の README](https://github.com/osantana-ltda/swift-asciidoc) による)。合格は必要条件にとどまる。
- HTML を文字列ではなく DOM で比べるのは、`"` を `&quot;` と書くかどうかのような、意味の変わらない差を無視するためである。
- 食い違いが最も多く出るのは段階3だと見ている。Asciidoctor のインライン処理は、正規表現の置き換えを決まった順に重ねたものである。文法として書き直すと、記号がもつれた文字列の扱いが変わる。

まず article 文書の HTML5 出力を対象にし、book は段階5のあとに加える。DocBook、man page、PDF、Ruby の拡張 API、テンプレートは扱わない。

参考にする実装:

- [asciidoc-preprocessor](https://github.com/ggrossetie/asciidoc-preprocessor)(JavaScript)。Asciidoctor と動作を比べた108例がある。段階1で比べる文書の下敷きにする。
- [acdc](https://github.com/nlopes/acdc)(Rust)。文法を PEG で書き、`include` の総量にも上限を設けている。
- [asciidoc-parser](https://github.com/asciidoc-rs/asciidoc-parser)(Rust)。article の文法を一通り実装している。

## 次にやること

段階1を issue に分けた。上から順に、1つの issue を1つの PR にして進める。

1. [#4](https://github.com/seiei-sogen/ahx/issues/4) `ifndef` など条件の行の残りの書き方と、行末の空白、1行コメントを読む。
2. [#14](https://github.com/seiei-sogen/ahx/issues/14) 5文字以上の `-----` と `/////` を区切りとして読み、名前に空白のある条件の行を本文として読む。
3. [#5](https://github.com/seiei-sogen/ahx/issues/5) 文書属性に値を持たせ、展開した文字数を予算から引く。
4. [#6](https://github.com/seiei-sogen/ahx/issues/6) `ifeval` の式を読む。
5. [#7](https://github.com/seiei-sogen/ahx/issues/7) 各行に行番号を持たせ、エラーの種類と位置を返す。
6. [#8](https://github.com/seiei-sogen/ahx/issues/8) `include` で本物のファイルを読む。
7. [#9](https://github.com/seiei-sogen/ahx/issues/9) `include` の `lines` と `tags` で、ファイルの一部だけを取り込む。ここまでで段階1が終わる。
8. [#10](https://github.com/seiei-sogen/ahx/issues/10) 段階2に入る前に、公式テストの中身を調べ、段階2と3の終わりの条件を決め直す。

作業の手順は、スキル [`pipe`](.claude/skills/pipe/SKILL.md) にまとめてある。Claude Code で `/pipe 4` のように issue の番号を渡すと、調査から PR まで進む。PR を立てる直前に、作業で分かったことをスキル自体にも反映し、同じ PR に入れる。マージは、所有者が頼んだときだけ行う。

## Walkthrough

リーダーの小さな試作で、上の3つの確かめ方を一通り動かす。扱うのは、段落、`----`、`////`、文書属性の定義と取り消し、`ifdef`、`include` だけである。

### 0. 用意する

- Rust。[rustup](https://rustup.rs/) を入れておけば、必要な版が自動で入る。
- Lean 4。[elan](https://github.com/leanprover/elan) を入れておけば、必要な版が自動で入る。
- Asciidoctor 2.0.26。`gem install asciidoctor -v 2.0.26` で入る。

Linux(x86_64)では、rustup と zstd があれば、`sh development_environment/install_tools.sh` が3つをまとめて入れる。その後、`~/lean/bin` を `PATH` に加える。

以下のコマンドは、このリポジトリのディレクトリで実行する。

### 1. Asciidoctor の動作を見る

[`answer_documents_with_asciidoctor.rb`](verification/answer_comparison/answer_documents_with_asciidoctor.rb) は、1行に1つの文書を JSON で受け取り、Asciidoctor が作ったブロックを JSON で返す。文書は、ファイル名から行の並びへの対応で書く。読ませるのは `main.adoc` で、ほかのファイルはそこから取り込まれる。

```sh
ruby verification/answer_comparison/answer_documents_with_asciidoctor.rb <<'EOS'
{"main.adoc":["////","ifdef::a[]","////","t"]}
{"main.adoc":["----","ifdef::a[]","t","endif::[]","----"]}
{"main.adoc":["t",":a:","ifdef::a[]","u","endif::[]"]}
{"main.adoc":["include::x.adoc[]","include::x.adoc[]","t"],"x.adoc":["////"]}
{"main.adoc":["* t"]}
EOS
```

```json
{"blocks":[{"lines":["t"],"name":"paragraph"}],"includeExceededBudget":false}
{"blocks":[{"lines":[],"name":"listing"}],"includeExceededBudget":false}
{"blocks":[{"lines":["t",":a:"],"name":"paragraph"}],"includeExceededBudget":false}
{"blocks":[{"lines":["t"],"name":"paragraph"}],"includeExceededBudget":false}
{"blocks":[{"name":"ulist"}],"includeExceededBudget":false}
```

1つ目では、`////` の中の `ifdef` は無視された(効いていれば、あとの `t` が消える)。2つ目では、`----` の中の `ifdef` が効いて `t` が消えた。3つ目では、段落の途中の `:a:` が定義にならず、本文として残った。4つ目では、1回目の `include` で開いたコメントの中で、2回目の `include` が効いた。取り込まれた `////` がコメントを閉じたので、`t` が残っている。ahx はここを合わせず、モデルが[印](#比較のときの扱い)を付ける。5つ目のリストのように、モデルがまだ扱わないブロックは、種類だけを答える。

`includeExceededBudget` は、モデルや本体と答えの形をそろえるためにある。Asciidoctor に予算はないので、いつも `false` である。

### 2. モデルの定理を確かめる

モデルは [`spec/Ahx.lean`](spec/Ahx.lean) にある。`ReadingState` が、リーダーとブロックパーサーの共有する状態である。`parseBlockLine` がブロックパーサー、`readLines` がリーダーにあたる。予算に収まらない `include` は本文として残し、`includeExceededBudget` の印を付ける。文書属性の値はまだ扱わないので、予算は行数で数える。もう1つの印 `commentContinuedPastIncludedFile` は、Asciidoctor と比べるためのもので、本体にはない。

`readLines` が必ず終わることは、`termination_by` の行を根拠に Lean が確かめている。`include` で行が増えても、その分だけ予算が減る。

定理 `readDocument_output_is_bounded` は、何を `include` しても、ブロックの数とその中の行数の合計が「予算 + 入力の行数」の2倍を超えないことを述べている。出力が正しいとは言っていない。何も出力しないパーサーでも、この定理は成り立つ。正しさは手順4の比較で確かめる。

[`spec/Main.lean`](spec/Main.lean) は、標準入力の文書に答えるプログラムである。

```sh
(cd spec && lake build)
```

出力の中に、次の行がある。

```text
info: Ahx.lean:152:0: 'readDocument_output_is_bounded' depends on axioms: [propext, Classical.choice, Quot.sound]
```

表示された3つは Lean の標準の公理である。この定理の証明に穴があれば、ここに `sorryAx` が出る。

### 3. 本体を読む

本体は `core/src` にある。

| `core/src` のファイル | 中身 |
|---|---|
| [`main.rs`](core/src/main.rs) | 標準入力の文書に答える、比較用の入り口 |
| [`document.rs`](core/src/document.rs) | 読んだ結果の型 |
| [`read_document.rs`](core/src/read_document.rs) | リーダー |
| [`read_document/reading_state.rs`](core/src/read_document/reading_state.rs) | リーダーとブロックパーサーが共有する状態 |
| [`read_document/parse_block_line.rs`](core/src/read_document/parse_block_line.rs) | ブロックパーサー |
| [`read_document/extract_text_between.rs`](core/src/read_document/extract_text_between.rs) | 行から、文書属性の名前や `include` のパスを取り出す |

関数の名前と場合分けは、モデルにそろえてある。

`read_document` は、`include` 先を読む関数を、引数 `read_include_file` で受け取る。比較では文書と一緒に受け取ったファイルから探し(`main.rs`)、段階5では本物のファイルを読む関数を渡す。

### 4. 3つを突き合わせる

比べる文書は [`documents_to_compare.rb`](verification/answer_comparison/documents_to_compare.rb) が作る。どの文書も、`main.adoc` と、そこから取り込む `x.adoc`、`yあ.txt` の3つのファイルからなる。どのファイルも、次の行を並べたものである。

| 行 | 種類 | 例 |
|---|---|---|
| リーダーの状態を動かす行 | 11 | `----`、`:a:`、`ifdef::a_あ-a[]` |
| そのほかの行 | 3 | 空行、`t`、空白だけの行 |
| 状態を動かす行に似ているが、本文として読む行 | 55 | 後ろに空白を付けた `----`、`ifdef::a[`、`ENDIF::[]`、`::` |

文書属性の名前は `a` と `a_あ-a` の2つである。片方がもう片方で始まって終わるので、名前の一部だけを比べる間違いが答えに表れる。`あ` があるので、文字数とバイト数を取り違える間違いも表れる。

| ファイル | 長さ | 作り方 |
|---|---|---|
| `main.adoc` | 3行まで | 上の2段の14種類の総当たり。2,955通り |
| `main.adoc` | 4行から10行 | 乱数で100,000件。その半分には、定義済みの文書属性と、開いている `ifdef` の数を答えに出す14行を続ける |
| `x.adoc`、`yあ.txt` | 0行から5行 | 文書ごとに乱数 |

乱数で選ぶ行は、8行に1行を、似ている行にする。乱数の種は固定してあるので、いつも同じ文書になる。自分を取り込むファイルや、互いを取り込むファイルもできる。モデルは予算で止まる。予算は4行である。Asciidoctor には、`include` の処理を差し替えて、文書と一緒に渡したファイルを読ませる。差し替えると深さの上限が効かず、こうしたファイルを読み終わらないので、`include` を100回処理したところで打ち切り、答えを `null` にする。

[`compare_model_core_asciidoctor.rb`](verification/answer_comparison/compare_model_core_asciidoctor.rb) が、3つに同じ文書を読ませて、答えを比べる。[印](#比較のときの扱い)が付いた文書は、Asciidoctor とは比べない。食い違いが1件でもあれば、失敗で終わる。そのときは、行の最も少ない1件を選び、食い違いが残るかぎり行を消して、短くしてから表示する。

```sh
ruby verification/answer_comparison/compare_model_core_asciidoctor.rb
```

最後に、次の5行が出る。

```text
比べる文書: 102955 件
本体の答えがモデルと違う文書: 0 件
Asciidoctor の答えがモデルと違う文書: 0 件
commentContinuedPastIncludedFile の印: 2856 件。うち、ブロックが違う文書: 855 件
includeExceededBudget の印: 15031 件。うち、ブロックが違う文書: 15031 件
```

`commentContinuedPastIncludedFile` の印は、コメントがファイルの終わりを越えた文書のすべてに付く。越えた先に `ifdef` などがなければ、Asciidoctor と同じ答えになるので、2つの件数には差がある。この差が大きく開いたら、印が広すぎて、比べるべき文書まで外している。比較は差では失敗しないが、件数が変われば上の記載と合わなくなり、`verify_readme_walkthrough.rb` が失敗する。

かかる時間は、4コアで12秒ほどである。総当たりの行を30種類に増やしても、4コアで15秒、1コアで33秒だった。

### 5. わざと間違える

**本体だけの間違い。** 予算を引き忘れたことにする。`core/src/read_document.rs` から `remaining_budget -= included_lines.len()` の行を消して比べる。

```sh
sed -i.bak '/remaining_budget -= included_lines.len()/d' core/src/read_document.rs
ruby verification/answer_comparison/compare_model_core_asciidoctor.rb || echo "終了コード $?"
```

ビルドの表示と、`mut` が要らなくなったという警告に続けて、次の行が出る。

```text
比べる文書: 102955 件
本体の答えがモデルと違う文書: 7248 件
  文書: {"main.adoc":["include::x.adoc[]"],"x.adoc":["include::x.adoc[]"],"yあ.txt":[]}
  モデルの答え: {"blocks":[{"lines":["include::x.adoc[]"],"name":"paragraph"}],"includeExceededBudget":true}
  本体の答え: null
Asciidoctor の答えがモデルと違う文書: 0 件
commentContinuedPastIncludedFile の印: 2856 件。うち、ブロックが違う文書: 855 件
includeExceededBudget の印: 15031 件。うち、ブロックが違う文書: 15031 件
終了コード 1
```

表示された文書の `x.adoc` は、自分を取り込む。モデルは、4回取り込んだところで予算が尽き、次の `include` を本文として残した。本体は止まらないので、比較用の入り口が100回で打ち切り、`null` と答えた。定理はモデルについてのものなので、本体が間違えても通ったままである。見つけたのは、モデルと本体の比較だけである。

**モデルと本体に共通の誤解。** 消した行を戻す。次に「`----` と `////` は、段落の途中でもブロックを始める」という規則を知らなかったことにして、両方を書き換え、もう一度比べる。

```sh
mv core/src/read_document.rs.bak core/src/read_document.rs
sed -i.bak 's/| .insideParagraph, some delimiter => .*/| .insideParagraph, some _ => appendLineToLastBlock state line/' spec/Ahx.lean
sed -i.bak 's/(InsideParagraph, Some(delimiter)) => .*/(InsideParagraph, Some(_)) => append_line_to_last_block(state, line),/' core/src/read_document/parse_block_line.rs
ruby verification/answer_comparison/compare_model_core_asciidoctor.rb || echo "終了コード $?"
```

ビルドの表示に続けて、次の行が出る。

```text
比べる文書: 102955 件
本体の答えがモデルと違う文書: 0 件
Asciidoctor の答えがモデルと違う文書: 15325 件
  文書: {"main.adoc":["　  \t　","////"],"x.adoc":[],"yあ.txt":[]}
  モデルの答え: {"blocks":[{"lines":["　  \t　","////"],"name":"paragraph"}],"includeExceededBudget":false}
  Asciidoctor の答え: {"blocks":[{"lines":["　  \t　"],"name":"paragraph"}],"includeExceededBudget":false}
commentContinuedPastIncludedFile の印: 1446 件。うち、ブロックが違う文書: 383 件
includeExceededBudget の印: 15950 件。うち、ブロックが違う文書: 15950 件
終了コード 1
```

表示された文書の1行目は、空白だけの行である。空行ではないので段落になり、次の `////` は、その途中でコメントを始める。定理はそのまま通り、モデルと本体も全件一致する。見つけたのは Asciidoctor との比較だけである。確かめたら、両方を元に戻す。

```sh
mv spec/Ahx.lean.bak spec/Ahx.lean
mv core/src/read_document/parse_block_line.rs.bak core/src/read_document/parse_block_line.rs
```

**比べる文書の不足。** 比べる文書が足りなければ、間違いは見つからない。その不足に気づくために、[`detect_mistakes_injected_into_core.rb`](verification/answer_comparison/detect_mistakes_injected_into_core.rb) が、本体に43種類の間違いを1つずつ入れ、どれかを比較が見逃せば失敗する。`run_all_checks.sh` が毎回動かす。取り込むファイルを、いつも4行にして動かしてみる。

```sh
sed -i.bak 's/(0\.\.5)/(4..4)/g' verification/answer_comparison/documents_to_compare.rb
ruby verification/answer_comparison/detect_mistakes_injected_into_core.rb || echo "終了コード $?"
```

```text
比較が見逃した間違い:
  include 1回につき、予算から1行しか引かない
  予算が0になったら、空のファイルも断る
  予算より長いファイルは、予算の行数だけ取り込む
  断った include も、予算を使い切る
終了コード 1
```

予算も4行なので、最初の `include` で使い切る。その先の数え方だけが違う間違いは、答えに表れない。予算より長いファイルもなくなるので、その扱いだけが違う間違いも表れない。確かめたら、元に戻す。

```sh
mv verification/answer_comparison/documents_to_compare.rb.bak verification/answer_comparison/documents_to_compare.rb
```

### 6. 食い違いが出たら

1. 本体の間違いなら、本体を直す。
2. モデルの間違いなら、モデルを直し、定理をもう一度通してから、本体を合わせる。
3. [合わせないと決めた違い](#asciidoctor-に合わせるところ合わせないところ)なら、起きる条件をモデルに書き、印を付ける。

段階1以降は、扱う行の種類を増やしながら、手順1から6を繰り返す。
