# モデル、本体、Asciidoctor に同じ文書を読ませ、答えを比べる。食い違いがあれば失敗する。リポジトリの直下で動かす
require 'fileutils'
require_relative 'mismatches_with_model'

system 'lake', 'build', chdir: 'spec', exception: true
FileUtils.touch 'core/src/main.rs'   # 控えを mv で戻すと更新時刻も古くなり、cargo は直前の本体を使い続ける
system 'cargo', 'build', '-q', '--locked', chdir: 'core', exception: true

documents = generate_documents_to_compare
puts "比べる文書: #{documents.size} 件"
model_answers, core_answers, asciidoctor_answers = [MODEL_PROGRAM, CORE_PROGRAM, ASCIIDOCTOR_PROGRAM].map { |program| collect_answers program, documents }

mismatch_found = [['本体の答え', CORE_PROGRAM, core_answers], ['Asciidoctor の答え', ASCIIDOCTOR_PROGRAM, asciidoctor_answers]].map do |answer_name, program, answers|
  mismatches = find_mismatches program, documents, model_answers, answers
  puts "#{answer_name}がモデルと違う文書: #{mismatches.size} 件"
  next if mismatches.empty?
  document, model_answer, answer = find_and_shorten_mismatch program, mismatches.map(&:first)
  if document
    puts "  文書: #{JSON.generate document}", "  モデルの答え: #{JSON.generate model_answer}", "  #{answer_name}: #{JSON.generate answer}"
  else
    puts '  これらの文書だけを読ませ直すと、食い違わない。includeExceededBudget の印の付いた文書で止まったか、前に読んだ文書のせいで答えが変わった'
  end
  true
end.any?

# 印が広すぎると、比べていない文書が増える。Asciidoctor の印はいつも false なので、ブロックだけを見て数える
marked = model_answers.zip(asciidoctor_answers).select { |model_answer, _| model_answer['includeExceededBudget'] }
differing_count = marked.count { |model_answer, asciidoctor_answer| model_answer['blocks'] != asciidoctor_answer&.fetch('blocks') }
puts "includeExceededBudget の印: #{marked.size} 件。うち、ブロックが違う文書: #{differing_count} 件"
exit !mismatch_found
