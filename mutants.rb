# 本体に間違いを1つずつ入れ、モデルとの比較が見つけるかを見る。compare.sh の後に動かす
Encoding.default_external = Encoding::UTF_8   # LANG がなくても読めるように
require 'fileutils'
require 'open3'
require 'tmpdir'

MUTANTS = [
  ['コメントの中でも ifdef を処理する', 'if st.ctx == Ctx::Comment {', 'if false {'],
  ['include で増えた行を、予算から引かない', 'left -= body.len();', ''],
  ['予算ちょうどの include を断る', 'body.len() <= left', 'body.len() < left'],
  ['予算を超えても over を立てない', 'st.over = true;', ''],
  ['取り込んだ行を逆の順に読む', 'body.into_iter().rev()', 'body'],
  ['endif::[] が、何も閉じない', 'st.conds.pop();', ''],
  ['最も内側の ifdef だけを見る', 'st.conds.contains(&false)', 'st.conds.last() == Some(&false)'],
  ['読み飛ばしている間の ifdef を数えない', 'if let Some(a) = between("ifdef::"', 'if !st.conds.contains(&false) && let Some(a) = between("ifdef::"'],
  ['文書の末尾の空行を捨てない', 'while todo.last().is_some_and(|l| l.is_empty())', 'while false'],
  ['段落の途中の ---- で、ブロックを始めない', 'if !self.fence(&l)', 'if true'],
  ['---- で閉じた後も、ブロックの中にいる扱いにする', 'Ctx::Listing if l == "----" => self.ctx = Ctx::Boundary', 'Ctx::Listing if l == "----" => {}'],
  [':!a: を無視する', 'self.attrs.remove(a);', ''],
  ['段落の途中の :a: を、文書属性の定義と読む', 'Ctx::Para => {', 'Ctx::Para => { if let Some(a) = between(":", ":", &l) { self.attrs.insert(a.into()); return }'],
]

def same_as_model?(dir, name, reader)
  File.write "#{dir}/src/reader.rs", reader
  log, built = Open3.capture2e('cargo', 'build', '-q', '--locked', chdir: dir)
  built.success? or abort "#{name}: ビルドできない\n#{log}"
  answer = "#{dir}/rust.jsonl"
  system('cargo', 'run', '-q', '--locked', chdir: dir, in: File.expand_path('cases.jsonl'), out: answer, err: File::NULL) &&
    FileUtils.identical?(answer, 'lean.jsonl')
end

reader = File.read('core/src/reader.rs')
missed = Dir.mktmpdir do |dir|
  FileUtils.cp_r %w[Cargo.toml Cargo.lock rust-toolchain.toml src].map { |file| "core/#{file}" }, dir
  same_as_model?(dir, '間違いを入れない本体', reader) or abort '間違いを入れなくても、モデルと答えが違う。先に sh compare.sh を通す'
  MUTANTS.select do |name, from, to|
    reader.scan(from).size == 1 or abort "#{name}: 元のコードが、core/src/reader.rs に1か所ではない"
    same_as_model? dir, name, reader.sub(from) { to }
  end
end
abort "比較が見逃した間違い: #{missed.map(&:first).join('、')}" if missed.any?
puts "わざと入れた#{MUTANTS.size}種類の間違いを、すべて見つけた"
