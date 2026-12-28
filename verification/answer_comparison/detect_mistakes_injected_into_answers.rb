# 答えに間違いを1つずつ入れ、モデルとの比較が見つけるかを見る。リポジトリの直下で動かす
require_relative 'mismatches_with_model'

# 答えの1か所だけを変えたものを、すべて返す
def change_each_part(answer)
  case answer
  when Hash then answer.flat_map { |key, value| change_each_part(value).map { |changed_value| answer.merge(key => changed_value) } }
  when Array then answer.each_index.flat_map { |index| change_each_part(answer[index]).map { |changed_item| answer.dup.tap { |copy| copy[index] = changed_item } } }
  when String then ["#{answer} "]
  else [!answer]
  end
end

system 'lake', 'build', '-q', chdir: 'spec', exception: true
document = { 'main.adoc' => ['t', '----'] }
model_answer = collect_answers(MODEL, [document]).first
wrong_answers = [nil, *change_each_part(model_answer['document'])]
[CORE, ASCIIDOCTOR].product(wrong_answers) do |program, wrong_answer|
  find_mismatches(program, [document], [model_answer], [wrong_answer]).any? or abort "#{program.last} が間違えて答えても、比較が見逃す: #{JSON.generate wrong_answer}"
end
puts "答えに入れた#{wrong_answers.size}種類の間違いを、すべて見つけた"
