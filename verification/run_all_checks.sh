# リポジトリの直下で動かす
set -e

cd spec
# elan を使わずに入れた Lean は、lean-toolchain と版が違っても黙って動く
have=leanprover/lean4:v$(lean -V) want=$(cat lean-toolchain)
[ "$have" = "$want" ] || { echo "Lean の版が違う。動いているのは ${have}、spec/lean-toolchain は ${want}" >&2; exit 1; }
lake build --wfail            # sorry を見つける。example の中のものも
lake env lean Check.lean      # 定理の sorry、axiom、native_decide を見つける

cd ../core
cargo clippy -q --locked -- -D warnings

cd ..
ruby verification/answer_comparison/compare_model_core_asciidoctor.rb
ruby verification/answer_comparison/detect_mistakes_injected_into_answers.rb
ruby verification/answer_comparison/detect_mistakes_injected_into_core.rb
