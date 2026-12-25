import Main
import Lean
open Lean

-- 標準の3つのほかの公理を使うものを見つける。`lake build` の後に `lake env lean Check.lean` で動かす
run_cmd
  let header := (← getEnv).header
  for name in header.moduleNames, data in header.moduleData do
    unless name.getRoot ∈ [`Init, `Std, `Lean] do
      for const in data.constNames do
        let extra := (← collectAxioms const).filter (· ∉ [``propext, ``Classical.choice, ``Quot.sound])
        unless extra.isEmpty do throwError "{const} が標準でない公理を使う: {extra}"
