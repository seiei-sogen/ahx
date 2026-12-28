# 本体に間違いを1つずつ入れ、モデルとの比較が見つけるかを見る。リポジトリの直下で動かす
require 'fileutils'
require 'tmpdir'
require_relative 'mismatches_with_model'

# [間違いの名前, 元のコード, 間違えたコード]
MISTAKES_TO_INJECT = [
  # include と予算
  ['include で増えた行を、予算から引かない', 'remaining_budget -= included_lines.len();', ''],
  ['include 1回につき、予算から1行しか引かない', 'remaining_budget -= included_lines.len();', 'remaining_budget = remaining_budget.saturating_sub(1);'],
  ['予算ちょうどの include を断る', 'included_lines.len() <= remaining_budget', 'included_lines.len() < remaining_budget'],
  ['予算が0になったら、空のファイルも断る', 'included_lines.len() <= remaining_budget', 'remaining_budget > 0 && included_lines.len() <= remaining_budget'],
  ['予算より長いファイルは、予算の行数だけ取り込む', '.and_then(&read_include_file)', '.and_then(&read_include_file).map(|lines| lines.into_iter().take(include_line_budget).collect::<Vec<_>>())'],
  ['断った include も、予算を使い切る', 'state.include_exceeded_budget = true;', 'state.include_exceeded_budget = true; remaining_budget = 0;'],
  ['予算を超えても、超えた印を付けない', 'state.include_exceeded_budget = true;', ''],
  ['取り込んだ行を逆の順に読む', 'list_unread_lines(included_lines, include_depth)', 'list_unread_lines(included_lines.into_iter().rev().collect(), include_depth)'],
  ['取り込んだファイルの末尾の空行を捨てる', 'list_unread_lines(included_lines, include_depth)', 'list_unread_lines(included_lines, include_depth).skip_while(|line| line.text.is_empty())'],
  ['取り込んだファイルの中の include を捨てる', 'list_unread_lines(included_lines, include_depth)', 'list_unread_lines(included_lines, include_depth).filter(|line| extract_text_between("include::", "[]", &line.text).is_none())'],
  ['拡張子が .adoc でないファイルを取り込まない', '.and_then(&read_include_file)', '.filter(|path| path.ends_with(".adoc")).and_then(&read_include_file)'],
  ['ファイル名の文字数を、バイト数と取り違える', '.and_then(&read_include_file)', '.map(|path| &path[..path.chars().count()]).and_then(&read_include_file)'],
  # 取り込んだファイルで開き、その後も続くコメント
  ['取り込んだファイルで開いたコメントを、ファイルの終わりで閉じる', 'state.block_context = BlockContext::InsideComment(DirectivesInComment::Processed)', 'state.block_context = BlockContext::OutsideBlock'],
  ['入れ子の include で、内側のファイルの終わりに気づかない', 'unread_line.include_depth + 1', '1'],
  ['2つのファイルが同時に終わると、終わりに気づかない', 'include_depth < state.previous_line_include_depth', 'include_depth + 1 == state.previous_line_include_depth'],
  ['ファイルが1度終わると、後で開いたコメントの中でも ifdef を処理する', 'state.previous_line_include_depth = include_depth;', 'state.previous_line_include_depth = state.previous_line_include_depth.max(include_depth);'],
  ['続くコメントの中で取り込んだファイルでは、ifdef を処理しない', 'remaining_budget -= included_lines.len();', 'remaining_budget -= included_lines.len(); if matches!(state.block_context, BlockContext::InsideComment(_)) { state.block_context = BlockContext::InsideComment(DirectivesInComment::Ignored); }'],
  ['続くコメントの中の ifdef を処理しない', 'if let Some(attribute_name) = extract_text_between("ifdef::", "[]", &line)', 'if let Some(attribute_name) = extract_text_between("ifdef::", "[]", &line).filter(|_| !matches!(state.block_context, BlockContext::InsideComment(_)))'],
  ['続くコメントの中の endif を処理しない', 'line == "endif::[]"', 'line == "endif::[]" && !matches!(state.block_context, BlockContext::InsideComment(_))'],
  ['続くコメントの中の include を、予算から引かない', 'remaining_budget -= included_lines.len();', 'if !matches!(state.block_context, BlockContext::InsideComment(_)) { remaining_budget -= included_lines.len(); }'],
  ['続くコメントの中で断った include に、印を付けない', 'state.include_exceeded_budget = true;', 'state.include_exceeded_budget |= !matches!(state.block_context, BlockContext::InsideComment(_));'],
  ['続くコメントの中の :a: を、文書属性の定義と読む', '(InsideComment(_), _) => state', '(InsideComment(DirectivesInComment::Processed), None) if extract_text_between(":", ":", &line).is_some() => parse_line_outside_block(state, line), (InsideComment(_), _) => state'],
  # ifdef と文書属性
  ['コメントの中でも ifdef を処理する', 'if state.block_context == BlockContext::InsideComment(DirectivesInComment::Ignored)', 'if false'],
  ['endif::[] が、何も閉じない', 'state.open_ifdef_results.pop();', ''],
  ['最も内側の ifdef だけを見る', 'state.open_ifdef_results.contains(&false)', 'state.open_ifdef_results.last() == Some(&false)'],
  ['読み飛ばしている間の ifdef を数えない', 'if let Some(attribute_name) = extract_text_between("ifdef::"', 'if !state.open_ifdef_results.contains(&false) && let Some(attribute_name) = extract_text_between("ifdef::"'],
  ['開いている ifdef を、4つまでしか覚えない', 'state.open_ifdef_results.push(attribute_is_defined);', 'if state.open_ifdef_results.len() < 4 { state.open_ifdef_results.push(attribute_is_defined); }'],
  ['ifdef::a[] が、:a_あ-a: を定義しても真になる', 'state.defined_attributes.contains(attribute_name)', 'state.defined_attributes.iter().any(|name| name.starts_with(attribute_name))'],
  [':!a: を無視する', 'state.defined_attributes.remove(attribute_name);', ''],
  [':!a: が、a_あ-a も取り消す', 'state.defined_attributes.remove(attribute_name);', 'state.defined_attributes.retain(|name| !name.starts_with(attribute_name));'],
  [':!a_あ-a: が、a も取り消す', 'state.defined_attributes.remove(attribute_name);', 'state.defined_attributes.retain(|name| !attribute_name.ends_with(name.as_str()));'],
  ['名前の文字数を、バイト数と取り違える', 'insert(attribute_name.into())', 'insert(attribute_name[..attribute_name.chars().count()].into())'],
  ['- のある名前を、文書属性の定義と読まない', 'extract_text_between(":", ":", &line)', 'extract_text_between(":", ":", &line).filter(|name| !name.contains("-"))'],
  ['段落の途中の :a: を、文書属性の定義と読む', '(InsideParagraph, None) if line.is_empty()', '(InsideParagraph, None) if extract_text_between(":", ":", &line).is_some() => parse_line_outside_block(state, line), (InsideParagraph, None) if line.is_empty()'],
  # ブロックと、空白
  ['段落の途中の ---- で、ブロックを始めない', '(InsideParagraph, Some(delimiter)) => start_delimited_block(state, delimiter)', '(InsideParagraph, Some(_)) => append_line_to_last_block(state, line)'],
  ['---- で閉じた後も、ブロックの中にいる扱いにする', '(InsideListing, Some(BlockDelimiter::Listing)) => leave_block(state)', '(InsideListing, Some(BlockDelimiter::Listing)) => state'],
  ['---- のブロックの種類を、段落と答える', '"listing"', '"paragraph"'],
  ['文書の末尾の空行を捨てない', 'while document_lines.last().is_some_and(|line| line.is_empty())', 'while false'],
  ['空白だけの行も、空行と読む', '(InsideParagraph, None) if line.is_empty()', '(InsideParagraph, None) if line.trim().is_empty()'],
  ['行の中で続いた空白を、1つにまとめる', 'let line = unread_line.text;', 'let line = unread_line.text.replace("  ", " ");'],
  # 似た行を、状態を動かす行と取り違える
  ['行の途中から始まる ifdef や文書属性も読む', 'line.strip_prefix(prefix)?', 'line.split_once(prefix)?.1'],
  ['---- で始まる行を、すべて ---- と読む', '"----" => Some(BlockDelimiter::Listing)', 'line if line.starts_with("----") => Some(BlockDelimiter::Listing)'],
  ['//// で始まる行を、すべて //// と読む', '"////" => Some(BlockDelimiter::Comment)', 'line if line.starts_with("////") => Some(BlockDelimiter::Comment)'],
  ['3文字の /// も、//// と読む', '"////" => Some(BlockDelimiter::Comment)', '"///" | "////" => Some(BlockDelimiter::Comment)'],
  ['コロンが1つの endif:[] も、endif::[] と読む', 'line == "endif::[]"', 'line.replace("::", ":") == "endif:[]"'],
  ['[ のない endif::] も、endif::[] と読む', 'line == "endif::[]"', 'line.starts_with("endif::") && line.ends_with("]")'],
  ['] のない endif::[ も、endif::[] と読む', 'line == "endif::[]"', 'line.trim_end_matches("]") == "endif::["'],
  ['[] のない include::x.adoc も取り込む', 'extract_text_between("include::", "[]", &line)', 'line.strip_prefix("include::").map(|path| path.trim_end_matches("[]"))'],
  ['大文字の ENDIF::[] も、endif::[] と読む', 'line == "endif::[]"', 'line.eq_ignore_ascii_case("endif::[]")'],
  ['名前が空の :: も、文書属性の定義と読む', '(!text.is_empty()).then_some(text)', 'Some(text)'],
  ['1文字だけの : も、文書属性の定義と読む', 'extract_text_between(":", ":", &line)', 'extract_text_between(":", ":", &line).or((line == ":").then_some(""))'],
  ['閉じる : のない :a も、文書属性の定義と読む', 'extract_text_between(":", ":", &line)', 'extract_text_between(":", ":", &line).or(line.strip_prefix(":").filter(|name| !name.is_empty() && !name.contains(":")))'],
]

# 「見つけた」と答えてはいけない変更。この検査の判定が壊れて、答えなかった文書まで数えたり、何でも「見つけた」と答えたりすれば、ここで分かる
CHANGES_NOT_TO_FIND = [
  ['t を読むと、答えずに止まる', 'let line = unread_line.text;', 'let line = unread_line.text; if line == "t" { std::process::exit(1) }'],
  ['何も変えない', '"listing"', '"listing"'],
]

system 'lake', 'build', '-q', chdir: 'spec', exception: true
document_groups = generate_documents_to_compare.each_slice(10_000).map { |documents| [documents, collect_answers(MODEL_PROGRAM, documents)] }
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
