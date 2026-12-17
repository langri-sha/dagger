---
"dagger": minor
---

Speed up `cargo` module checks with per-workspace, per-check target cache volumes (`cacheKey`), `CARGO_INCREMENTAL=0`, line-table dev debuginfo, the `mold` linker, and cross-workspace crate caching through `sccache`.
