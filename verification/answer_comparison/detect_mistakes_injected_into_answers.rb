# 答えに間違いを1つずつ入れ、モデルとの比較が見つけるかを見る。途中で止まるプログラムでは、止めた文書を選べるかを見る。
# リポジトリの直下で動かす
require_relative 'mismatches_with_model'

def list_answers_with_one_part_changed(answer)
  case answer
  when Hash
    answers_with_one_value_changed = answer.flat_map { |key, value| list_answers_with_one_part_changed(value).map { |changed_value| answer.merge(key => changed_value) } }
    answers_with_one_value_changed + answer.keys.map { |key| answer.except(key) }
  when Array
    answers_with_one_item_changed = answer.each_index.flat_map { |index| list_answers_with_one_part_changed(answer[index]).map { |changed_item| [*answer[...index], changed_item, *answer[index + 1..]] } }
    answers_with_one_item_changed + answer.combination(answer.size - 1).to_a + [answer + [answer.last], answer.reverse]
  when String then ["#{answer} ", " #{answer}", answer.swapcase, *answer.chars.combination(answer.size - 1).map(&:join)]
  else [!answer]
  end
end

system 'lake', 'build', '-q', chdir: 'spec', exception: true
document = { 'main.adoc' => ['t', '----', '', BLANKS] }
model_answer = collect_answers(MODEL_PROGRAM, [document]).first
wrong_answers = [nil, *list_answers_with_one_part_changed(model_answer)].uniq - [model_answer]
[CORE_PROGRAM, ASCIIDOCTOR_PROGRAM].product(wrong_answers) do |program, wrong_answer|
  find_mismatches(program, [document], [model_answer], [wrong_answer]).any? or abort "#{program.last} が間違えて答えても、比較が見逃す: #{JSON.generate wrong_answer}"
end
# t のある文書で止まる。後の空の文書のほうが短いが、読まれていないだけで、食い違いではない
program_stopping_at_t = ['sh', '-c', "sed -n '/\"t\"/q;p' | #{MODEL_PROGRAM.first}"]
shortened_document, = find_and_shorten_mismatch(program_stopping_at_t, [document, *[{ 'main.adoc' => [] }] * 1000])
shortened_document == { 'main.adoc' => ['t'] } or abort "途中で止まったプログラムで、止めた文書を選べない: #{JSON.generate shortened_document}"
puts "答えに入れた#{wrong_answers.size}種類の間違いを、すべて見つけた"
