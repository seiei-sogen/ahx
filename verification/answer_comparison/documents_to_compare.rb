# 比べる文書を作り、短くする。文書は、ファイル名から行の並びへの対応で表す。main.adoc を読ませ、x.adoc と y.adoc は、そこから取り込む

LINES_TO_COMPARE = [
  # リーダーの状態を動かす行
  '', 't', '----', '////', ':a:', ':b:', ':!a:', 'ifdef::a[]', 'ifdef::b[]', 'endif::[]', 'include::x.adoc[]', 'include::y.adoc[]',
  # それに似ているが、本文として読む行。最後の行には、全角の空白とタブしかない
  ':a', '::', '----ではない行', '////ではない行', 'endif::ではない行', "\u3000\t\u3000"
].freeze

# main.adoc は、3行までを総当たりにし、それより長いものを乱数で作る。取り込むファイルは、どれも乱数で作る
def generate_documents_to_compare
  random = Random.new 3   # 種を固定し、毎回同じ文書を作る
  generate_file = ->(line_counts) { Array.new(random.rand(line_counts)) { LINES_TO_COMPARE.sample(random: random) } }
  short_main_files = (0..3).flat_map { |line_count| LINES_TO_COMPARE.repeated_permutation(line_count).to_a }
  long_main_files = Array.new(100_000) { generate_file.(4..10) }
  (short_main_files + long_main_files).map do |main_file|
    { 'main.adoc' => main_file, 'x.adoc' => generate_file.(0..4), 'y.adoc' => generate_file.(0..4) }
  end
end

# 1行か2行を消した文書を、すべて返す。//// の組のように、2行をまとめて消さないと短くならないものがある
def remove_one_or_two_lines(document)
  line_positions = document.flat_map { |path, lines| lines.each_index.map { |index| [path, index] } }
  (line_positions.combination(1).to_a + line_positions.combination(2).to_a).map do |removed_positions|
    document.to_h { |path, lines| [path, lines.reject.with_index { |_, index| removed_positions.include? [path, index] }] }
  end
end
