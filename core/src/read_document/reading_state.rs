use crate::document::Block;
use std::collections::HashSet;

/// いま読んでいる行が、どのブロックの中にあるか。
#[derive(Clone, Copy, Default, PartialEq)]
pub enum BlockContext {
    #[default]
    OutsideBlock,
    InsideParagraph,
    InsideListing,
    InsideComment,
}

/// リーダーとブロックパーサーが共有する状態。
#[derive(Default)]
pub struct ReadingState {
    pub defined_attributes: HashSet<String>,
    pub open_ifdef_results: Vec<bool>, // 内側が末尾
    pub block_context: BlockContext,
    pub blocks: Vec<Block>,
    pub include_exceeded_budget: bool,
}
