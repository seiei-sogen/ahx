# 1行に1文書(ファイル名から、行の並びへの対応)を読み、main.adoc を Asciidoctor に渡した結果を、JSON で1行ずつ書く
gem 'asciidoctor', '2.0.26'
require 'asciidoctor'
require 'json'

Asciidoctor::LoggerManager.logger.level = 5   # 警告を表示しない
$stdin.each_line do |line|
  files, include_count = JSON.parse(line), 0
  read_include_file_for_comparison = proc do
    include_processor do
      handles? do |target|
        # 自分を取り込むファイルは、読み終わらない。拡張機能で差し替えた include には、Asciidoctor の深さの上限も効かない
        (include_count += 1) < 100 or throw :too_many_includes
        files.key? target
      end
      process { |_doc, reader, target, attrs| reader.push_include files[target], target, target, 1, attrs }
    end
  end
  answer = catch :too_many_includes do
    doc = Asciidoctor.load files['main.adoc'], safe: :safe, extensions: read_include_file_for_comparison
    # 行を持たないブロックもある。モデルの知らないブロックは、種類だけを答える
    blocks = doc.blocks.map { |b| %i[paragraph listing].include?(b.context) ? { lines: b.lines, name: b.context } : { name: b.context } }
    { blocks: blocks, includeExceededBudget: false }   # Asciidoctor に予算はない
  end
  puts JSON.generate(answer)
end
