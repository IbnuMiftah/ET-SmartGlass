---
name: code-review-evidence
description: Use for code review evidence.
---
Bind the base, head, tool versions and artifacts to one change. Run the integrity guard. Inspect config, selected tests, assertion strength, skips and coverage deltas.
Replay the highest-risk case. Compare observed behavior to the contract and inspect screenshots or traces. Report path, line, impact and reproducer for each finding. Withhold approval for missing evidence.

Gate — `node .crispy/gate.cjs`
