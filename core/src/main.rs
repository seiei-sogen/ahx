mod document;
mod read_document;

use read_document::read_document;
use std::io::{Read, Write};

const INCLUDE_LINE_BUDGET: usize = 4;

fn read_include_file_for_comparison(path: &str) -> Option<Vec<String>> {
    let lines = [":a:", "ifdef::a[]", "t", "endif::[]"];
    (path == "x.adoc").then(|| lines.map(String::from).to_vec())
}

/// 1行に1文書(行の JSON 配列)を読み、結果の JSON を1行ずつ書く。
fn main() -> Result<(), Box<dyn std::error::Error>> {
    let mut documents_json = String::new();
    std::io::stdin().read_to_string(&mut documents_json)?;
    let mut answers_json = Vec::new();
    for document_json in documents_json.lines() {
        let document = read_document(
            read_include_file_for_comparison,
            serde_json::from_str(document_json)?,
            INCLUDE_LINE_BUDGET,
        );
        serde_json::to_writer(&mut answers_json, &document)?;
        answers_json.push(b'\n');
    }
    std::io::stdout().write_all(&answers_json)?;
    Ok(())
}
