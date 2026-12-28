/// `line` が `prefix` で始まり `suffix` で終わるなら、間の文字列を返す。間が空なら返さない。
pub fn extract_text_between<'a>(prefix: &str, suffix: &str, line: &'a str) -> Option<&'a str> {
    let text = line.strip_prefix(prefix)?.strip_suffix(suffix)?;
    (!text.is_empty()).then_some(text)
}
