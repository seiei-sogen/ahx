# 本体に間違いを1つずつ入れ、モデルとの比較が見つけるかを見る。compare_model_core_asciidoctor.sh の後に、リポジトリの直下で動かす
Encoding.default_external = Encoding::UTF_8   # LANG がなくても読めるように
require 'fileutils'
require 'open3'
require 'tmpdir'

RESULTS = 'verification/answer_comparison/results'

MISTAKES_TO_INJECT = [
  ['コメントの中でも ifdef を処理する', 'if state.block_context == BlockContext::InsideComment', 'if false'],
  ['include で増えた行を、予算から引かない', 'remaining_budget -= included_lines.len();', ''],
  ['予算ちょうどの include を断る', 'included_lines.len() <= remaining_budget', 'included_lines.len() < remaining_budget'],
  ['予算を超えても、超えた印を付けない', 'state.include_exceeded_budget = true;', ''],
  ['取り込んだ行を逆の順に読む', 'included_lines.into_iter().rev()', 'included_lines'],
  ['endif::[] が、何も閉じない', 'state.open_ifdef_results.pop();', ''],
  ['最も内側の ifdef だけを見る', 'state.open_ifdef_results.contains(&false)', 'state.open_ifdef_results.last() == Some(&false)'],
  ['読み飛ばしている間の ifdef を数えない', 'if let Some(attribute_name) = extract_text_between("ifdef::"', 'if !state.open_ifdef_results.contains(&false) && let Some(attribute_name) = extract_text_between("ifdef::"'],
  ['文書の末尾の空行を捨てない', 'while unread_lines.last().is_some_and(|line| line.is_empty())', 'while false'],
  ['段落の途中の ---- で、ブロックを始めない', '(InsideParagraph, Some(delimiter)) => start_delimited_block(state, delimiter)', '(InsideParagraph, Some(_)) => append_line_to_last_block(state, line)'],
  ['---- で閉じた後も、ブロックの中にいる扱いにする', '(InsideListing, Some(BlockDelimiter::Listing)) => leave_block(state)', '(InsideListing, Some(BlockDelimiter::Listing)) => state'],
  [':!a: を無視する', 'state.defined_attributes.remove(attribute_name);', ''],
  ['段落の途中の :a: を、文書属性の定義と読む', '(InsideParagraph, None) if line.is_empty()', '(InsideParagraph, None) if extract_text_between(":", ":", &line).is_some() => parse_line_outside_block(state, line), (InsideParagraph, None) if line.is_empty()'],
]

def core_answers_like_model?(core_copy, mistake_name)
  log, built = Open3.capture2e('cargo', 'build', '-q', '--locked', chdir: core_copy)
  built.success? or abort "#{mistake_name}: ビルドできない\n#{log}"
  answers = "#{core_copy}/rust_answers.jsonl"
  system('cargo', 'run', '-q', '--locked', chdir: core_copy, in: File.expand_path("#{RESULTS}/documents.jsonl"), out: answers, err: File::NULL) &&
    FileUtils.identical?(answers, "#{RESULTS}/lean_answers.jsonl")
end

missed_mistakes = Dir.mktmpdir do |core_copy|
  FileUtils.cp_r %w[Cargo.toml Cargo.lock rust-toolchain.toml src].map { |file| "core/#{file}" }, core_copy
  core_answers_like_model?(core_copy, '間違いを入れない本体') or abort '間違いを入れなくても、モデルと答えが違う。先に compare_model_core_asciidoctor.sh を通す'
  source_by_path = Dir["#{core_copy}/src/**/*.rs"].to_h { |path| [path, File.read(path)] }
  MISTAKES_TO_INJECT.select do |mistake_name, original, mutated|
    source_by_path.values.sum { |source| source.scan(original).size } == 1 or abort "#{mistake_name}: 元のコードが、core/src に1か所ではない"
    path, source = source_by_path.find { |_, text| text.include? original }
    File.write path, source.sub(original) { mutated }
    missed = core_answers_like_model? core_copy, mistake_name
    File.write path, source
    missed
  end
end
abort "比較が見逃した間違い: #{missed_mistakes.map(&:first).join('、')}" if missed_mistakes.any?
puts "わざと入れた#{MISTAKES_TO_INJECT.size}種類の間違いを、すべて見つけた"
