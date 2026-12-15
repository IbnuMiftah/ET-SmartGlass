---
name: handoff-verbatim
description: Use for handoff verbatim.
---
Pin the base revision, scope, prerequisites and acceptance criteria. Include every required text file under its exact repo-relative path in a collision-safe fence. Exclude secrets. State encoding, final newline and create/replace intent.
Give ordered commands with expected exits, failure text, runtime artifacts and stop conditions. Mark all unrun steps. Require the receiving harness to return a diff and actual logs.

Gate — `node .crispy/gate.cjs`
