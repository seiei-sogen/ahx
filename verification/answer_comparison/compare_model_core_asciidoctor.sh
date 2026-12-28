# リポジトリの直下で動かす
set -e
comparison=verification/answer_comparison
results=$comparison/results
mkdir -p $results
(cd spec && lake build)
# 控えを mv で戻すと更新時刻も古くなり、cargo は直前の本体を使い続ける。touch して、必ず作り直す
touch core/src/main.rs
spec/.lake/build/bin/ahx-spec cases 5 > $results/documents.jsonl
spec/.lake/build/bin/ahx-spec < $results/documents.jsonl > $results/lean_answers.jsonl
(cd core && cargo run -q --locked) < $results/documents.jsonl > $results/rust_answers.jsonl
ruby $comparison/answer_documents_with_asciidoctor.rb < $results/documents.jsonl > $results/ruby_answers.jsonl
paste $results/documents.jsonl $results/lean_answers.jsonl $results/rust_answers.jsonl |
  awk -F'\t' '$2 != $3' > $results/lean_rust_mismatches.tsv
# 予算を超えた文書は、Asciidoctor と違ってよい
paste $results/documents.jsonl $results/lean_answers.jsonl $results/ruby_answers.jsonl |
  awk -F'\t' '$2 != $3 && $2 !~ /"includeExceededBudget":true/' > $results/lean_ruby_mismatches.tsv
for other in rust ruby; do
  echo "lean と $other の食い違い: $(grep -c '' $results/lean_${other}_mismatches.tsv) 件"
  head -1 $results/lean_${other}_mismatches.tsv
done
echo "予算を超え、ruby と比べなかった文書: $(grep -c '"includeExceededBudget":true' $results/lean_answers.jsonl) 件"

# && で1行につなぐと、後ろに何か足しただけで、食い違いがあっても成功してしまう
[ ! -s $results/lean_rust_mismatches.tsv ]
[ ! -s $results/lean_ruby_mismatches.tsv ]
