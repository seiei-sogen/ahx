# README の walkthrough のコマンドを、手順1から順に動かす。どれも成功し、出力が記載のとおりかを見る
Encoding.default_external = Encoding::UTF_8   # LANG がなくても読めるように
require 'fileutils'
require 'tmpdir'

output = wrong = nil
Dir.mktmpdir do |dir|
  FileUtils.cp_r Dir['*'], dir   # 手順5がソースを書き換えるので、写しの中で動かす
  File.read('README.md')[/^### 1\..*/m].scan(/^```(\w*)\n(.*?)^```$/m) do |lang, text|
    if lang == 'sh'
      puts text
      output = IO.popen(['sh', '-ec', text], chdir: dir, err: %i[child out], &:readlines)
      $?.success? or abort "失敗した。出力は次のとおり\n#{output.join}"
    elsif !output.each_cons(text.lines.size).include?(text.lines)
      wrong = true
      puts '記載', text, '実際', output
    end
  end
  # 手順5の最後は何も表示しないので、ソースが元に戻ったかを直接見る
  %w[core spec].each { |src| system 'diff', '-r', '-x', '.*', '-x', 'target', src, "#{dir}/#{src}" or wrong = true }
end
exit !wrong
