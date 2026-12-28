mod extract_text_between;
mod parse_block_line;
mod reading_state;

use crate::document::Document;
use extract_text_between::extract_text_between;
use parse_block_line::parse_block_line;
use reading_state::{BlockContext, DirectivesInComment, ReadingState};

/// まだ読んでいない行。`include_depth` は、もとの文書の行なら 0 で、`include` を1段たどるごとに1増える。
struct UnreadLine {
    text: String,
    include_depth: usize,
}

/// 次に読む行が末尾に来るように、逆の順に並べる。
fn list_unread_lines(lines: Vec<String>, include_depth: usize) -> impl Iterator<Item = UnreadLine> {
    let lines_from_last = lines.into_iter().rev();
    lines_from_last.map(move |text| UnreadLine {
        text,
        include_depth,
    })
}

/// 次の行の深さが前の行より小さければ、取り込んだファイルが終わっている。そのファイルで開いたコメントが
/// まだ続いていれば、残りの行では `ifdef`、`endif`、`include` を処理する。
fn resume_directives_when_included_file_ends(
    mut state: ReadingState,
    include_depth: usize,
) -> ReadingState {
    let included_file_ended = include_depth < state.previous_line_include_depth;
    state.previous_line_include_depth = include_depth;
    if included_file_ended && matches!(state.block_context, BlockContext::InsideComment(_)) {
        state.block_context = BlockContext::InsideComment(DirectivesInComment::Processed);
    }
    state
}

/// 文書全体を読む。`read_include_file` は、実行時はファイル、比較ではメモリ上の表を読む。
/// `include_line_budget` は `include` で足してよい行数の合計。
pub fn read_document(
    read_include_file: impl Fn(&str) -> Option<Vec<String>>,
    mut document_lines: Vec<String>,
    include_line_budget: usize,
) -> Document {
    let mut state = ReadingState::default();
    let mut remaining_budget = include_line_budget;
    while document_lines.last().is_some_and(|line| line.is_empty()) {
        document_lines.pop();
    }
    let mut unread_lines: Vec<_> = list_unread_lines(document_lines, 0).collect();
    while let Some(unread_line) = unread_lines.pop() {
        state = resume_directives_when_included_file_ends(state, unread_line.include_depth);
        let line = unread_line.text;
        if state.block_context == BlockContext::InsideComment(DirectivesInComment::Ignored) {
            state = parse_block_line(state, line);
        } else if let Some(attribute_name) = extract_text_between("ifdef::", "[]", &line) {
            let attribute_is_defined = state.defined_attributes.contains(attribute_name);
            state.open_ifdef_results.push(attribute_is_defined);
        } else if line == "endif::[]" {
            state.open_ifdef_results.pop();
        } else if state.open_ifdef_results.contains(&false) {
            // 読み飛ばす
        } else if let Some(included_lines) =
            extract_text_between("include::", "[]", &line).and_then(&read_include_file)
        {
            if included_lines.len() <= remaining_budget {
                remaining_budget -= included_lines.len();
                let include_depth = unread_line.include_depth + 1;
                unread_lines.extend(list_unread_lines(included_lines, include_depth));
            } else {
                state.include_exceeded_budget = true;
                state = parse_block_line(state, line);
            }
        } else {
            state = parse_block_line(state, line);
        }
    }
    Document {
        blocks: state.blocks,
        include_exceeded_budget: state.include_exceeded_budget,
    }
}
