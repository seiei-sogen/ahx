# プログラムに文書を読ませ、モデルの答えと比べる。リポジトリの直下で動かす
Encoding.default_external = Encoding::UTF_8   # LANG がなくても読めるように
require 'etc'
require 'json'
require 'open3'
require_relative 'documents_to_compare'

MODEL_PROGRAM = ['spec/.lake/build/bin/ahx-spec'].freeze
CORE_PROGRAM = ['core/target/debug/ahx'].freeze
ASCIIDOCTOR_PROGRAM = ['ruby', 'verification/answer_comparison/answer_documents_with_asciidoctor.rb'].freeze

# プログラムが途中で止まったら、残りの文書の答えは nil になる
def collect_answers(program, documents)
  documents.each_slice(documents.size / Etc.nprocessors + 1).map do |slice|
    Thread.new do
      output = Open3.capture2(*program, stdin_data: slice.map { |document| "#{JSON.generate document}\n" }.join).first
      slice.zip(output.lines).map { |_, answer_json| answer_json && JSON.parse(answer_json) }
    end
  end.flat_map(&:value)
end

def find_mismatches(program, documents, model_answers = collect_answers(MODEL_PROGRAM, documents), answers = collect_answers(program, documents))
  documents.zip(model_answers, answers).select do |_, model_answer, answer|
    # 合わせないと決めた違いが起きた文書は、Asciidoctor とは比べない
    model_answer['answer'] != answer && !(program == ASCIIDOCTOR_PROGRAM && model_answer['intendedDifferencesFromAsciidoctor'].value?(true))
  end
end

def shorten_mismatch(program, mismatch)
  shorter_mismatch = find_mismatches(program, list_documents_with_one_or_two_lines_removed(mismatch.first)).first
  shorter_mismatch ? shorten_mismatch(program, shorter_mismatch) : mismatch
end
