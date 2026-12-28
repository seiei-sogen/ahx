# 答えに間違いを1つずつ入れ、モデルとの比較が見つけるかを見る。リポジトリの直下で動かす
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
wrong_answers = [nil, *list_answers_with_one_part_changed(model_answer['answer'])].uniq - [model_answer['answer']]
[CORE_PROGRAM, ASCIIDOCTOR_PROGRAM].product(wrong_answers) do |program, wrong_answer|
  find_mismatches(program, [document], [model_answer], [wrong_answer]).any? or abort "#{program.last} が間違えて答えても、比較が見逃す: #{JSON.generate wrong_answer}"
end
puts "答えに入れた#{wrong_answers.size}種類の間違いを、すべて見つけた"
