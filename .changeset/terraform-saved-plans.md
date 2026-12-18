---
"dagger": minor
---

Add `planOut`, `summarize` and `applyPlan` to the `terraform` module, which plan to a saved file with a value-free summary and sha256, recompute that summary from the file, then apply exactly that file without a terminal or a prompt.
