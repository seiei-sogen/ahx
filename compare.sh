set -e
(cd spec && lake build)
# 控えを mv で戻すと更新時刻も古くなり、cargo は直前の本体を使い続ける。touch して、必ず作り直す
touch core/src/main.rs
spec/.lake/build/bin/ahx-spec cases 5 > cases.jsonl
spec/.lake/build/bin/ahx-spec < cases.jsonl > lean.jsonl
(cd core && cargo run -q --locked) < cases.jsonl > rust.jsonl
ruby reference.rb < cases.jsonl > ruby.jsonl
paste cases.jsonl lean.jsonl rust.jsonl | awk -F'\t' '$2 != $3' > diff-rust.tsv
# 予算を超えた文書は、Asciidoctor と違ってよい
paste cases.jsonl lean.jsonl ruby.jsonl | awk -F'\t' '$2 != $3 && $2 !~ /"includeExceededBudget":true/' > diff-ruby.tsv
for other in rust ruby; do
  echo "lean と $other の食い違い: $(grep -c '' diff-$other.tsv) 件"
  head -1 diff-$other.tsv
done
echo "予算を超え、ruby と比べなかった文書: $(grep -c '"includeExceededBudget":true' lean.jsonl) 件"

# && で1行につなぐと、後ろに何か足しただけで、食い違いがあっても成功してしまう
[ ! -s diff-rust.tsv ]
[ ! -s diff-ruby.tsv ]
