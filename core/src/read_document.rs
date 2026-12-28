mod extract_text_between;
mod parse_block_line;
mod reading_state;

use crate::document::Document;
use extract_text_between::extract_text_between;
use parse_block_line::parse_block_line;
use reading_state::{BlockContext, ReadingState};

/// 文書全体を読む。`read_include_file` は、実行時はファイル、比較ではメモリ上の表を読む。
/// `include_line_budget` は `include` で足してよい行数の合計。
pub fn read_document(
    read_include_file: impl Fn(&str) -> Option<Vec<String>>,
    document_lines: Vec<String>,
    include_line_budget: usize,
) -> Document {
    let mut state = ReadingState::default();
    let mut remaining_budget = include_line_budget;
    let mut unread_lines = document_lines; // 次に読む行が末尾
    while unread_lines.last().is_some_and(|line| line.is_empty()) {
        unread_lines.pop();
    }
    unread_lines.reverse();
    while let Some(line) = unread_lines.pop() {
        if state.block_context == BlockContext::InsideComment {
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
                unread_lines.extend(included_lines.into_iter().rev());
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
