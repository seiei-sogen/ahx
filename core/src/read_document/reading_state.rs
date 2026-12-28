use crate::document::Block;
use std::collections::HashSet;

/// コメントの中の `ifdef`、`endif`、`include` の扱い。
#[derive(Clone, Copy, PartialEq)]
pub enum DirectivesInComment {
    Ignored,
    Processed,
}

/// いま読んでいる行が、どのブロックの中にあるか。
#[derive(Clone, Copy, Default, PartialEq)]
pub enum BlockContext {
    #[default]
    OutsideBlock,
    InsideParagraph,
    InsideListing,
    InsideComment(DirectivesInComment),
}

/// リーダーとブロックパーサーが共有する状態。
#[derive(Default)]
pub struct ReadingState {
    pub defined_attributes: HashSet<String>,
    pub open_ifdef_results: Vec<bool>, // 内側が末尾
    pub block_context: BlockContext,
    pub blocks: Vec<Block>,
    pub include_exceeded_budget: bool,
    pub previous_line_include_depth: usize,
}
