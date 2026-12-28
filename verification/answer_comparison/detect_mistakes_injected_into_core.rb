# 本体に間違いを1つずつ入れ、モデルとの比較が見つけるかを見る。リポジトリの直下で動かす
Encoding.default_external = Encoding::UTF_8   # LANG がなくても読めるように
require 'fileutils'
require 'tmpdir'
require_relative 'mismatches_with_model'

# [間違いの名前, 元のコード, 間違えたコード]
MISTAKES_TO_INJECT = [
  ['コメントの中でも ifdef を処理する', 'if state.block_context == BlockContext::InsideComment', 'if false'],
  ['include で増えた行を、予算から引かない', 'remaining_budget -= included_lines.len();', ''],
  ['include 1回につき、予算から1行しか引かない', 'remaining_budget -= included_lines.len();', 'remaining_budget = remaining_budget.saturating_sub(1);'],
  ['予算ちょうどの include を断る', 'included_lines.len() <= remaining_budget', 'included_lines.len() < remaining_budget'],
  ['予算が0になったら、空のファイルも断る', 'included_lines.len() <= remaining_budget', 'remaining_budget > 0 && included_lines.len() <= remaining_budget'],
  ['断った include も、予算を使い切る', 'state.include_exceeded_budget = true;', 'state.include_exceeded_budget = true; remaining_budget = 0;'],
  ['予算を超えても、超えた印を付けない', 'state.include_exceeded_budget = true;', ''],
  ['取り込んだ行を逆の順に読む', 'included_lines.into_iter().rev()', 'included_lines'],
  ['取り込んだファイルの末尾の空行を捨てる', 'included_lines.into_iter().rev()', 'included_lines.into_iter().rev().skip_while(|line| line.is_empty())'],
  ['取り込んだファイルの中の include を捨てる', 'included_lines.into_iter().rev()', 'included_lines.into_iter().rev().filter(|line| !line.starts_with("include::"))'],
  ['取り込んだファイルで開いたコメントを、ファイルの終わりで閉じる', 'remaining_budget -= included_lines.len();', 'remaining_budget -= included_lines.len(); if included_lines.iter().filter(|line| *line == "////").count() % 2 == 1 { unread_lines.push("////".to_string()); }'],
  ['endif::[] が、何も閉じない', 'state.open_ifdef_results.pop();', ''],
  ['最も内側の ifdef だけを見る', 'state.open_ifdef_results.contains(&false)', 'state.open_ifdef_results.last() == Some(&false)'],
  ['読み飛ばしている間の ifdef を数えない', 'if let Some(attribute_name) = extract_text_between("ifdef::"', 'if !state.open_ifdef_results.contains(&false) && let Some(attribute_name) = extract_text_between("ifdef::"'],
  ['文書の末尾の空行を捨てない', 'while unread_lines.last().is_some_and(|line| line.is_empty())', 'while false'],
  ['段落の途中の ---- で、ブロックを始めない', '(InsideParagraph, Some(delimiter)) => start_delimited_block(state, delimiter)', '(InsideParagraph, Some(_)) => append_line_to_last_block(state, line)'],
  ['---- で閉じた後も、ブロックの中にいる扱いにする', '(InsideListing, Some(BlockDelimiter::Listing)) => leave_block(state)', '(InsideListing, Some(BlockDelimiter::Listing)) => state'],
  ['---- のブロックの種類を、段落と答える', '"listing"', '"paragraph"'],
  [':!a: を無視する', 'state.defined_attributes.remove(attribute_name);', ''],
  [':!a: が、すべての文書属性を取り消す', 'state.defined_attributes.remove(attribute_name);', 'let _ = attribute_name; state.defined_attributes.clear();'],
  ['段落の途中の :a: を、文書属性の定義と読む', '(InsideParagraph, None) if line.is_empty()', '(InsideParagraph, None) if extract_text_between(":", ":", &line).is_some() => parse_line_outside_block(state, line), (InsideParagraph, None) if line.is_empty()'],
  ['行の前後の空白を取る', 'while let Some(line) = unread_lines.pop() {', 'while let Some(line) = unread_lines.pop().map(|line| line.trim().to_string()) {'],
  ['空白だけの行も、空行と読む', '(InsideParagraph, None) if line.is_empty()', '(InsideParagraph, None) if line.trim().is_empty()'],
  ['[] や : で終わらない行も、ifdef や文書属性と読む', 'strip_suffix(suffix)?;', 'strip_suffix(suffix).or(line.strip_prefix(prefix))?;'],
  ['名前が空の :: も、文書属性の定義と読む', '(!text.is_empty()).then_some(text)', 'Some(text)'],
  ['endif:: で始まる行を、すべて endif::[] と読む', 'line == "endif::[]"', 'line.starts_with("endif::")'],
  ['---- で始まる行を、すべて ---- と読む', '"----" => Some(BlockDelimiter::Listing)', 'line if line.starts_with("----") => Some(BlockDelimiter::Listing)'],
  ['//// で始まる行を、すべて //// と読む', '"////" => Some(BlockDelimiter::Comment)', 'line if line.starts_with("////") => Some(BlockDelimiter::Comment)'],
]

# 「見つけた」と答えてはいけない変更。この検査の判定が壊れて、答えなかった文書まで数えたり、何でも「見つけた」と答えたりすれば、ここで分かる
CHANGES_NOT_TO_FIND = [
  ['t を読むと、答えずに止まる', 'while let Some(line) = unread_lines.pop() {', 'while let Some(line) = unread_lines.pop() { if line == "t" { std::process::exit(1) }'],
  ['何も変えない', '"listing"', '"listing"'],
]

system 'lake', 'build', '-q', chdir: 'spec', exception: true
document_groups = generate_documents_to_compare.each_slice(10_000).map { |documents| [documents, collect_answers(MODEL, documents)] }
unnoticed_changes = Dir.mktmpdir do |core_copy|
  FileUtils.cp_r %w[Cargo.toml Cargo.lock rust-toolchain.toml].map { |file| "core/#{file}" }, core_copy
  (MISTAKES_TO_INJECT + CHANGES_NOT_TO_FIND).reject do |change_name, original, changed|
    FileUtils.cp_r 'core/src', core_copy   # 前に入れた間違いを消す
    source_by_path = Dir["#{core_copy}/src/**/*.rs"].to_h { |path| [path, File.read(path)] }
    source_by_path.values.sum { |source| source.scan(original).size } == 1 or abort "#{change_name}: 元のコードが、core/src に1か所ではない"
    path, source = source_by_path.find { |_, text| text.include? original }
    File.write path, source.sub(original) { changed }
    log, built = Open3.capture2e('cargo', 'build', '-q', '--locked', chdir: core_copy)
    built.success? or abort "#{change_name}: ビルドできない\n#{log}"
    # 1万件ずつ比べ、違う答えが見つかったら、残りは読ませない。本体が途中で止まるか、include を打ち切って null と答えた文書は数えない
    document_groups.any? do |documents, model_answers|
      find_mismatches(["#{core_copy}/target/debug/ahx"], documents, model_answers).any? { |_, _, core_answer| core_answer }
    end
  end
end
missed_mistakes = MISTAKES_TO_INJECT & unnoticed_changes
wrongly_found_changes = CHANGES_NOT_TO_FIND - unnoticed_changes
abort "比較が見逃した間違い:\n#{missed_mistakes.map { |name, *| "  #{name}\n" }.join}" if missed_mistakes.any?
abort "見つけるはずのないものを、見つけたと答えた: #{wrongly_found_changes.map(&:first).join('、')}\nこの検査が壊れているか、本体の答えがもともとモデルと違う" if wrongly_found_changes.any?
puts "わざと入れた#{MISTAKES_TO_INJECT.size}種類の間違いを、すべて見つけた"
