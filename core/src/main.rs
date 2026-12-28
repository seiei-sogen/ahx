mod document;
mod read_document;

use read_document::read_document;
use std::cell::Cell;
use std::collections::HashMap;

const INCLUDE_LINE_BUDGET: usize = 8;
/// わざと予算を効かなくした本体は、自分を取り込むファイルを読み終わらない。この回数で打ち切り、null と答える
const INCLUDE_COUNT_LIMIT: usize = 100;

/// 1行に1文書(ファイル名から、行の並びへの対応)を読み、`main.adoc` を読んだ結果を、JSON で1行ずつ書く。
fn main() -> Result<(), Box<dyn std::error::Error>> {
    for files_json in std::io::stdin().lines() {
        let files: HashMap<String, Vec<String>> = serde_json::from_str(&files_json?)?;
        let include_count = Cell::new(0);
        let read_include_file = |path: &str| {
            include_count.update(|count| count + 1);
            let included_lines = files.get(path).cloned();
            included_lines.filter(|_| include_count.get() < INCLUDE_COUNT_LIMIT)
        };
        let document_lines = files["main.adoc"].clone();
        let document = read_document(read_include_file, document_lines, INCLUDE_LINE_BUDGET);
        let answer = (include_count.get() < INCLUDE_COUNT_LIMIT).then_some(document);
        println!("{}", serde_json::to_string(&answer)?);
    }
    Ok(())
}
