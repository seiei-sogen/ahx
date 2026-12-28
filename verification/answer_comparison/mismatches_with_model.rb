# プログラムに文書を読ませ、モデルの答えと比べる。リポジトリの直下で動かす
require 'etc'
require 'json'
require 'open3'
require_relative 'documents_to_compare'

MODEL = ['spec/.lake/build/bin/ahx-spec'].freeze
CORE = ['core/target/debug/ahx'].freeze
ASCIIDOCTOR = ['ruby', "#{__dir__}/answer_documents_with_asciidoctor.rb"].freeze

# 文書を CPU の数に分け、並行に読ませる。プログラムが途中で止まったら、残りの文書の答えは nil になる
def collect_answers(program, documents)
  documents.each_slice(documents.size / Etc.nprocessors + 1).map do |slice|
    Thread.new do
      output = Open3.capture2(*program, stdin_data: slice.map { |document| "#{JSON.generate document}\n" }.join).first
      slice.zip(output.lines).map { |_, answer_json| answer_json && JSON.parse(answer_json) }
    end
  end.flat_map(&:value)
end

# モデルと答えが違う文書を、[文書, モデルの答え, プログラムの答え] にして返す
def find_mismatches(program, documents, model_answers = collect_answers(MODEL, documents), answers = collect_answers(program, documents))
  documents.zip(model_answers, answers).select do |_, model_answer, answer|
    # 合わせないと決めた違いが起きた文書は、Asciidoctor とは比べない
    model_answer['document'] != answer && !(program == ASCIIDOCTOR && model_answer['intendedDifferencesFromAsciidoctor'].value?(true))
  end
end

# 食い違いが残るかぎり、文書から行を消す
def shorten_mismatch(program, mismatch)
  shorter_mismatch = find_mismatches(program, remove_one_or_two_lines(mismatch.first)).first
  shorter_mismatch ? shorten_mismatch(program, shorter_mismatch) : mismatch
end
