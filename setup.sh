# Linux(x86_64)に、Blood、Lean、Asciidoctor を入れる。CI と、クラウドの作業環境で使う
set -e
blood=$(sed -n 's/.*toolchain: "\(.*\)".*/\1/p' core/package.blood)
lean=$(sed 's/.*:v//' spec/lean-toolchain)
asciidoctor=$(sed -n "s/^gem 'asciidoctor', '\(.*\)'.*/\1/p" reference.rb)

tmp=$(mktemp -d)
trap 'rm -r "$tmp"' EXIT
# curl … | sh と書くと、取得に失敗しても成功と扱われる
curl -fsSL --retry 3 -o "$tmp/blood.sh" https://raw.githubusercontent.com/anomalyco/blood/v$blood/tools/install/install.sh
sh "$tmp/blood.sh" --version "$blood"

if ! command -v zstd > /dev/null; then
  apt-get update
  apt-get install -y zstd
fi
curl -fsSL --retry 3 -o "$tmp/lean.tar.zst" "https://github.com/leanprover/lean4/releases/download/v$lean/lean-$lean-linux.tar.zst"
mkdir -p ~/lean
tar --zstd -xf "$tmp/lean.tar.zst" -C ~/lean --strip-components=1

# GitHub Actions の Ruby は、--user-install がないと書き込めずに失敗する
gem install --user-install --no-document asciidoctor -v "$asciidoctor"
