use serde::Serialize;

#[derive(Serialize)]
pub struct Block {
    pub lines: Vec<String>,
    pub name: &'static str,
}

#[derive(Serialize)]
#[serde(rename_all = "camelCase")]
pub struct Document {
    pub blocks: Vec<Block>,
    pub include_exceeded_budget: bool,
}
