# 比べる文書を作る。文書は、ファイル名から行の並びへの対応で表す。main.adoc を読ませ、x.adoc と yあ.txt は、そこから取り込む

# 行の端にある半角の空白とタブは、まだ扱わない。全角の空白で挟む
BLANKS = "\u3000  \t\u3000".freeze
# リーダーかブロックパーサーの状態を動かす行。名前の片方は、もう片方で始まって終わり、ASCII でない文字を含む。
# 名前の一部だけを比べる間違いと、文字数とバイト数を取り違える間違いが、答えに表れる
LINES_CHANGING_STATE = [
  '----', '////', ':a:', ':!a:', 'ifdef::a[]', ':a_あ-a:', ':!a_あ-a:', 'ifdef::a_あ-a[]', 'endif::[]', 'include::x.adoc[]', 'include::yあ.txt[]'
].freeze
LINES_TO_ENUMERATE = [*LINES_CHANGING_STATE, '', 't', BLANKS].freeze
# 状態を動かす行に似ているが、本文として読む行。前か後ろに空白がある、記号が1つ足りない、[] がない、大文字で書いてある、名前がない
lookalike_lines = LINES_CHANGING_STATE.flat_map do |line|
  lines_without_symbol = [*%w[: \[ \] \[\] /].map { |symbol| line.sub(symbol, '') }, line.delete_suffix(':')]
  [BLANKS + line, line + BLANKS, *lines_without_symbol, line.sub(/\A\w+/, &:upcase)]
end
# 英数字のある3文字から5文字の行は、下の ---- とまとめて見出しと読まれ、endif:: は説明リストと読まれる。段階2まで使わない
LOOKALIKE_TEXT_LINES = ([*lookalike_lines, '::', ':'].uniq - [*LINES_CHANGING_STATE, 'endif::']).reject { |line| line.match?(/\w/) && line.size.between?(3, 5) }.freeze
# 定義済みの文書属性と、開いている ifdef の数を、答えに出す行。どちらも、後に続く行の読み方にしか表れない
LINES_REVEALING_STATE = ['ifdef::a[]', 't', 'endif::[]', 'ifdef::a_あ-a[]', 't', 'endif::[]', *['endif::[]', 't'] * 4].freeze

def generate_documents_to_compare
  random = Random.new 3   # 種を固定し、毎回同じ文書を作る
  # 似た行は8行に1行にする。増やすと、状態を動かす行の組み合わせが減り、まれな間違いが見つかりにくくなる
  generate_line = -> { (random.rand(8).zero? ? LOOKALIKE_TEXT_LINES : LINES_TO_ENUMERATE).sample(random: random) }
  generate_file = ->(line_counts) { Array.new(random.rand(line_counts)) { generate_line.() } }
  short_main_files = (0..3).flat_map { |line_count| LINES_TO_ENUMERATE.repeated_permutation(line_count).to_a }
  long_main_files = Array.new(100_000) { |index| generate_file.(4..10) + (index.even? ? LINES_REVEALING_STATE : []) }
  (short_main_files + long_main_files).map do |main_file|
    { 'main.adoc' => main_file, 'x.adoc' => generate_file.(0..5), 'yあ.txt' => generate_file.(0..5) }
  end
end

# //// の組のように、2行をまとめて消さないと短くならないものがある
def list_documents_with_one_or_two_lines_removed(document)
  line_positions = document.flat_map { |path, lines| lines.each_index.map { |index| [path, index] } }
  (line_positions.combination(1).to_a + line_positions.combination(2).to_a).map do |removed_positions|
    document.to_h { |path, lines| [path, lines.reject.with_index { |_, index| removed_positions.include? [path, index] }] }
  end
end
