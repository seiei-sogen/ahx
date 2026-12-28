# リポジトリの直下で動かす。Linux(x86_64)に、Rust、Lean、Asciidoctor を入れる。CI と、クラウドの作業環境で使う
set -e
lean=$(sed 's/.*:v//' spec/lean-toolchain)
asciidoctor=$(sed -n "s/^gem 'asciidoctor', '\(.*\)'.*/\1/p" verification/answer_comparison/answer_documents_with_asciidoctor.rb)

tmp=$(mktemp -d)
trap 'rm -r "$tmp"' EXIT
(cd core && rustup toolchain install)   # 版は core/rust-toolchain.toml にある

if ! command -v zstd > /dev/null; then
  apt-get update
  apt-get install -y zstd
fi
curl -fsSL --retry 3 -o "$tmp/lean.tar.zst" "https://github.com/leanprover/lean4/releases/download/v$lean/lean-$lean-linux.tar.zst"
mkdir -p ~/lean
tar --zstd -xf "$tmp/lean.tar.zst" -C ~/lean --strip-components=1

# GitHub Actions の Ruby は、--user-install がないと書き込めずに失敗する
gem install --user-install --no-document asciidoctor -v "$asciidoctor"
