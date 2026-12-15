---
name: bugfix-proof
description: Use for bugfix proof.
---
Pin the failing input and environment. Add a regression test. Record command, nonzero exit and expected failure text on the unchanged implementation. Stop if setup failed or the bug did not reproduce.
Trace the cause. Change the smallest responsible boundary. Rerun the identical test and the full gate. Attach paired logs and a runtime observation. Keep the test.

Gate — `node .crispy/gate.cjs`
