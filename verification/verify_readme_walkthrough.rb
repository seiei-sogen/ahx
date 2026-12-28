# README の walkthrough のコマンドを、手順1から順に動かす。どれも成功し、出力が記載のとおりかを見る。リポジトリの直下で動かす
Encoding.default_external = Encoding::UTF_8   # LANG がなくても読めるように
require 'fileutils'
require 'tmpdir'

last_output = mismatch_found = nil
Dir.mktmpdir do |repository_copy|
  FileUtils.cp_r Dir['*'], repository_copy   # 手順5がソースを書き換えるので、写しの中で動かす
  File.read('README.md')[/^### 1\..*/m].scan(/^```(\w*)\n(.*?)^```$/m) do |language, block|
    if language == 'sh'
      puts block
      last_output = IO.popen(['sh', '-ec', block], chdir: repository_copy, err: %i[child out], &:readlines)
      $?.success? or abort "失敗した。出力は次のとおり\n#{last_output.join}"
    elsif !last_output.each_cons(block.lines.size).include?(block.lines)
      mismatch_found = true
      puts '記載', block, '実際', last_output
    end
  end
  # 手順5の最後は何も表示しないので、ソースが元に戻ったかを直接見る
  %w[core spec verification].each { |directory| system 'diff', '-r', '-x', '.*', '-x', 'target', directory, "#{repository_copy}/#{directory}" or mismatch_found = true }
end
exit !mismatch_found
