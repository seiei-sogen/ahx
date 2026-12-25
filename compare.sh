set -e
(cd spec && lake build)
(cd core && blood build -o ../ahx)
spec/.lake/build/bin/ahx-spec cases 5 > cases.jsonl
spec/.lake/build/bin/ahx-spec < cases.jsonl > lean.jsonl
./ahx < cases.jsonl > blood.jsonl
ruby reference.rb < cases.jsonl > ruby.jsonl
paste cases.jsonl lean.jsonl blood.jsonl | awk -F'\t' '$2 != $3' > diff-blood.tsv
# 予算を超えた文書は、Asciidoctor と違ってよい
paste cases.jsonl lean.jsonl ruby.jsonl | awk -F'\t' '$2 != $3 && $2 !~ /"over":true/' > diff-ruby.tsv
for other in blood ruby; do
  echo "lean と $other の食い違い: $(grep -c '' diff-$other.tsv) 件"
  head -1 diff-$other.tsv
done
echo "予算を超え、ruby と比べなかった文書: $(grep -c '"over":true' lean.jsonl) 件"

# && で1行につなぐと、後ろに何か足しただけで、食い違いがあっても成功してしまう
[ ! -s diff-blood.tsv ]
[ ! -s diff-ruby.tsv ]
