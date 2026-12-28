mod reader;

use std::io::{Read, Write};

fn table(path: &str) -> Option<Vec<String>> {
    (path == "x.adoc").then(|| {
        [":a:", "ifdef::a[]", "t", "endif::[]"]
            .map(String::from)
            .to_vec()
    })
}

/// 1行に1文書(行の JSON 配列)を読み、結果の JSON を1行ずつ書く。
fn main() -> Result<(), Box<dyn std::error::Error>> {
    let mut input = String::new();
    std::io::stdin().read_to_string(&mut input)?;
    let mut out = Vec::new();
    for line in input.lines() {
        serde_json::to_writer(
            &mut out,
            &reader::parse(table, serde_json::from_str(line)?, 4),
        )?;
        out.push(b'\n');
    }
    std::io::stdout().write_all(&out)?;
    Ok(())
}
