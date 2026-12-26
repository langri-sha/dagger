# cargo

Checks a [Cargo] workspace — formatting, [Clippy] with warnings as errors, and
tests — and keeps `Cargo.lock` in step with the manifests.

`clippy` and `test` use separate target cache volumes keyed by `cacheKey` (so
they run in parallel without waiting on Cargo's lock), link with [mold], and
share compiled crates across workspaces through [sccache]. In mixed-language
workspaces, set `include` to the Rust inputs so edits elsewhere leave checks
cached.

```toml
[modules.cargo]
source = "github.com/langri-sha/dagger/cargo@v1.0.0"

[modules.cargo.settings]
baseImageAddress = "rust:1-slim" # default
include = [] # default: whole workspace
cacheKey = "" # default: workspace address
```

[cargo]: https://doc.rust-lang.org/cargo/
[clippy]: https://doc.rust-lang.org/clippy/
[mold]: https://github.com/rui314/mold
[sccache]: https://github.com/mozilla/sccache
