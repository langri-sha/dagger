---
"dagger": minor
---

Add `plan`, `apply`, `output`, and `shell` to the `terraform` module, running against the root's backend inside an optional caller-supplied `env` container while keeping checks credential-free and excluding local state and plan files from mounted sources.
