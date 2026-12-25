# 本体に間違いを1つずつ入れ、モデルとの比較が見つけるかを見る。compare.sh の後に動かす
Encoding.default_external = Encoding::UTF_8   # LANG がなくても読めるように
require 'fileutils'
require 'tmpdir'

# 間違いの説明、本体の元のコード、書き換えた後
MUTANTS = [
  ['コメントの中でも ifdef を処理する', 'if st.ctx == .Comment { st.feed(l); continue }', ''],
  ['include で増えた行を、予算から引かない', 'left -= body.len()', ''],
  ['予算ちょうどの include を断る', 'body.len() <= left', 'body.len() < left'],
  ['予算を超えても over を立てない', 'st.over = true', ''],
  ['取り込んだ行を逆の順に読む', 'body.reverse()', ''],
  ['endif::[] が、何も閉じない', 'let _ = st.conds.pop() ?? true; continue', 'continue'],
  ['最も内側の ifdef だけを見る', 'st.conds.contains(false)', '(st.conds.len() > 0 && !st.conds[st.conds.len() - 1])'],
  ['読み飛ばしている間の ifdef を数えない', 'if between("ifdef::"', 'if !st.conds.contains(false) && between("ifdef::"'],
  ['文書の末尾の空行を捨てない', 'while todo.len() > 0 && todo[todo.len() - 1] == ""', 'while false'],
  ['段落の途中の ---- で、ブロックを始めない', 'else if !st.fence(l) { st.push(l) }', 'else { st.push(l) }'],
  ['---- で閉じた後も、ブロックの中にいる扱いにする', 'if l == "----" { st.ctx = .Boundary }', 'if l == "----" { }'],
  [':!a: を無視する', 'let _ = st.attrs.remove(a); return', 'return'],
  ['段落の途中の :a: を、文書属性の定義と読む', '.Para => { if l == ""', '.Para => { if between(":", ":", l) is .Some(a) { let _ = st.attrs.insert(a) } else if l == ""'],
]

def same_as_model?(name, reader)
  Dir.mktmpdir do |dir|
    FileUtils.cp Dir['core/*.blood'], dir
    File.write "#{dir}/reader.blood", reader
    system 'blood', 'build', '-o', 'ahx', chdir: dir, out: File::NULL or abort "#{name}: ビルドできない"
    system("#{dir}/ahx", in: 'cases.jsonl', out: "#{dir}/blood.jsonl") && FileUtils.identical?("#{dir}/blood.jsonl", 'lean.jsonl')
  end
end

reader = File.read('core/reader.blood')
same_as_model?('間違いを入れない本体', reader) or abort '間違いを入れなくても、モデルと答えが違う。先に sh compare.sh を通す'
missed = MUTANTS.select do |name, from, to|
  reader.scan(from).size == 1 or abort "#{name}: 元のコードが、core/reader.blood に1か所ではない"
  same_as_model? name, reader.sub(from) { to }
end
abort "比較が見逃した間違い: #{missed.map(&:first).join('、')}" if missed.any?
puts "わざと入れた#{MUTANTS.size}種類の間違いを、すべて見つけた"
