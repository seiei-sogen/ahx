use super::extract_text_between::extract_text_between;
use super::reading_state::{BlockContext, DirectivesInComment, ReadingState};
use crate::document::Block;

enum BlockDelimiter {
    Listing,
    Comment,
}

fn recognize_block_delimiter(line: &str) -> Option<BlockDelimiter> {
    match line {
        "----" => Some(BlockDelimiter::Listing),
        "////" => Some(BlockDelimiter::Comment),
        _ => None,
    }
}

fn start_block(
    mut state: ReadingState,
    block_context: BlockContext,
    name: &'static str,
    lines: Vec<String>,
) -> ReadingState {
    state.block_context = block_context;
    state.blocks.push(Block { lines, name });
    state
}

fn start_delimited_block(mut state: ReadingState, delimiter: BlockDelimiter) -> ReadingState {
    match delimiter {
        BlockDelimiter::Listing => {
            start_block(state, BlockContext::InsideListing, "listing", vec![])
        }
        BlockDelimiter::Comment => {
            state.block_context = BlockContext::InsideComment(DirectivesInComment::Ignored);
            state
        }
    }
}

fn leave_block(mut state: ReadingState) -> ReadingState {
    state.block_context = BlockContext::OutsideBlock;
    state
}

fn append_line_to_last_block(mut state: ReadingState, line: String) -> ReadingState {
    let last = state.blocks.len() - 1;
    state.blocks[last].lines.push(line);
    state
}

fn parse_line_outside_block(mut state: ReadingState, line: String) -> ReadingState {
    if line.is_empty() {
        state
    } else if let Some(attribute_name) = extract_text_between(":!", ":", &line) {
        state.defined_attributes.remove(attribute_name);
        state
    } else if let Some(attribute_name) = extract_text_between(":", ":", &line) {
        state.defined_attributes.insert(attribute_name.into());
        state
    } else {
        start_block(
            state,
            BlockContext::InsideParagraph,
            "paragraph",
            vec![line],
        )
    }
}

/// ブロックパーサー。1行を読んだ後の状態を返す。
pub fn parse_block_line(state: ReadingState, line: String) -> ReadingState {
    use BlockContext::*;
    match (state.block_context, recognize_block_delimiter(&line)) {
        (InsideListing, Some(BlockDelimiter::Listing)) => leave_block(state),
        (InsideListing, _) => append_line_to_last_block(state, line),
        (InsideComment(_), Some(BlockDelimiter::Comment)) => leave_block(state),
        (InsideComment(_), _) => state,
        (InsideParagraph, Some(delimiter)) => start_delimited_block(state, delimiter),
        (InsideParagraph, None) if line.is_empty() => leave_block(state),
        (InsideParagraph, None) => append_line_to_last_block(state, line),
        (OutsideBlock, Some(delimiter)) => start_delimited_block(state, delimiter),
        (OutsideBlock, None) => parse_line_outside_block(state, line),
    }
}
