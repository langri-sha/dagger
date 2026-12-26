# cargo

Checks a [Cargo] workspace — formatting, [Clippy] with warnings as errors, and
tests — and keeps `Cargo.lock` in step with the manifests.

`clippy` and `test` use separate target cache volumes keyed by `cacheKey` (so
they run in parallel without waiting on Cargo's lock), link with [mold], and
share compiled crates across workspaces through [sccache]. Downstream modules
that run custom Cargo checks can reuse the configured `builder` container
directly; it mounts no workspace source or target cache and performs no mtime
refresh.

In mixed-language workspaces, set `include` to the workspace's Rust inputs so
edits elsewhere leave checks cached. Include toolchain and tool configuration
files (`rustfmt.toml`, `clippy.toml`, `.clippy.toml`, `.cargo/**`) as well as
any files outside the crates that tests read — omitting `rustfmt.toml` or
`clippy.toml` lets `fmt` and `clippy` fall back to defaults without failing.

```toml
[modules.cargo]
source = "github.com/langri-sha/dagger/cargo@v1.0.0"

[modules.cargo.settings]
baseImageAddress = "rust:1-slim" # default
include = [
  "Cargo.toml",
  "Cargo.lock",
  "rust-toolchain.toml",
  "rustfmt.toml",
  "clippy.toml",
  ".clippy.toml",
  ".cargo/**",
  "crates/**",
] # default: [] (whole workspace)
cacheKey = "" # default: workspace address
```

[cargo]: https://doc.rust-lang.org/cargo/
[clippy]: https://doc.rust-lang.org/clippy/
[mold]: https://github.com/rui314/mold
[sccache]: https://github.com/mozilla/sccache
