# 1行に1文書(行の JSON 配列)を読み、Asciidoctor の結果を JSON で1行ずつ書く
gem 'asciidoctor', '2.0.26'
require 'asciidoctor'
require 'json'

Asciidoctor::LoggerManager.logger.level = 5   # 警告を表示しない
INCLUDED_LINES = [':a:', 'ifdef::a[]', 't', 'endif::[]']
read_include_file_for_comparison = proc do
  include_processor do
    handles? { |target| target == 'x.adoc' }
    process { |_doc, reader, target, attrs| reader.push_include INCLUDED_LINES, target, target, 1, attrs }
  end
end
$stdin.each_line do |line|
  doc = Asciidoctor.load JSON.parse(line), safe: :safe, extensions: read_include_file_for_comparison
  blocks = doc.blocks.map { |b| { lines: b.lines, name: b.context } }
  puts JSON.generate(blocks: blocks, includeExceededBudget: false)   # Asciidoctor に予算はない
end
