use serde::Serialize;
use std::collections::HashSet;

/// リーダーが知る必要のある、ブロックの文脈。
#[derive(PartialEq)]
enum Ctx {
    Boundary,
    Para,
    Listing,
    Comment,
}

#[derive(Serialize)]
struct Block {
    lines: Vec<String>,
    name: &'static str,
}

#[derive(Serialize)]
pub struct Doc {
    blocks: Vec<Block>,
    over: bool, // 予算に収まらない include があった
}

struct State {
    attrs: HashSet<String>,
    conds: Vec<bool>, // 開いている ifdef の真偽。内側が末尾
    ctx: Ctx,
    blocks: Vec<Block>,
    over: bool,
}

fn between<'a>(pre: &str, post: &str, l: &'a str) -> Option<&'a str> {
    l.strip_prefix(pre)?
        .strip_suffix(post)
        .filter(|s| !s.is_empty())
}

impl State {
    fn start(&mut self, ctx: Ctx, name: &'static str, lines: Vec<String>) {
        self.ctx = ctx;
        self.blocks.push(Block { lines, name });
    }

    fn push(&mut self, l: String) {
        let last = self.blocks.len() - 1;
        self.blocks[last].lines.push(l);
    }

    /// 段落の途中でもブロックを始める行なら、始めて true を返す。
    fn fence(&mut self, l: &str) -> bool {
        match l {
            "----" => self.start(Ctx::Listing, "listing", vec![]),
            "////" => self.ctx = Ctx::Comment,
            _ => return false,
        }
        true
    }

    /// ブロックパーサー。1行で状態を1歩進める。
    fn feed(&mut self, l: String) {
        match self.ctx {
            Ctx::Listing if l == "----" => self.ctx = Ctx::Boundary,
            Ctx::Listing => self.push(l),
            Ctx::Comment if l == "////" => self.ctx = Ctx::Boundary,
            Ctx::Comment => {}
            Ctx::Para if l.is_empty() => self.ctx = Ctx::Boundary,
            Ctx::Para => {
                if !self.fence(&l) {
                    self.push(l)
                }
            }
            Ctx::Boundary => {
                if l.is_empty() || self.fence(&l) {
                    // 空行は捨てる。fence は、もう始めている
                } else if let Some(a) = between(":!", ":", &l) {
                    self.attrs.remove(a);
                } else if let Some(a) = between(":", ":", &l) {
                    self.attrs.insert(a.into());
                } else {
                    self.start(Ctx::Para, "paragraph", vec![l]);
                }
            }
        }
    }
}

/// 文書全体を読む。`files` は `include` 先を読む関数で、実行時はファイル、比較ではメモリ上の表を渡す。
/// `budget` は `include` で足してよい行数の合計。
pub fn parse(files: impl Fn(&str) -> Option<Vec<String>>, doc: Vec<String>, budget: usize) -> Doc {
    let mut st = State {
        attrs: HashSet::new(),
        conds: vec![],
        ctx: Ctx::Boundary,
        blocks: vec![],
        over: false,
    };
    let mut left = budget;
    let mut todo = doc;
    // 末尾の空行は捨てる
    while todo.last().is_some_and(|l| l.is_empty()) {
        todo.pop();
    }
    todo.reverse();
    while let Some(l) = todo.pop() {
        if st.ctx == Ctx::Comment {
            st.feed(l);
        } else if let Some(a) = between("ifdef::", "[]", &l) {
            st.conds.push(st.attrs.contains(a));
        } else if l == "endif::[]" {
            st.conds.pop();
        } else if st.conds.contains(&false) {
            // 読み飛ばす
        } else if let Some(body) = between("include::", "[]", &l).and_then(&files) {
            if body.len() <= left {
                left -= body.len();
                todo.extend(body.into_iter().rev());
            } else {
                st.over = true;
                st.feed(l);
            }
        } else {
            st.feed(l);
        }
    }
    Doc {
        blocks: st.blocks,
        over: st.over,
    }
}
