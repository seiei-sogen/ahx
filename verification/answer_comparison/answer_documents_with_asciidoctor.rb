# 1行に1文書(ファイル名から、行の並びへの対応)を読み、main.adoc を Asciidoctor に渡した結果を、JSON で1行ずつ書く
gem 'asciidoctor', '2.0.26'
require 'asciidoctor'
require 'json'

Asciidoctor::LoggerManager.logger.level = 5   # 警告を表示しない
$stdin.each_line do |line|
  files, include_count = JSON.parse(line), 0
  register_include_processor = proc do
    include_processor do
      handles? do |target|
        # 拡張機能で差し替えた include には、Asciidoctor の深さの上限が効かず、自分を取り込むファイルを読み終わらない
        (include_count += 1) < 100 or throw :too_many_includes
        files.key? target
      end
      process { |_doc, reader, target, attrs| reader.push_include files[target], target, target, 1, attrs }
    end
  end
  answer = catch :too_many_includes do
    doc = Asciidoctor.load files['main.adoc'], safe: :safe, extensions: register_include_processor
    # 行を持たないブロックもある
    blocks = doc.blocks.map { |b| %i[paragraph listing].include?(b.context) ? { lines: b.lines, name: b.context } : { name: b.context } }
    { blocks: blocks, includeExceededBudget: false }   # Asciidoctor に予算はない
  end
  puts JSON.generate(answer)
end
