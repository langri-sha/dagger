# vitest

Runs a [pnpm] workspace's [Vitest] suite with `pnpm exec vitest run`, using the
Vitest version the lock file installs, and fails on any failing test. It builds
on the [typescript] module's install of the workspace, so `prepare` scripts have
generated their files and the workspace's tools are on the `PATH`. `projects`
picks Vitest projects by name, `filters` the test files by substrings of their
paths, and `exclude` forwards relative globs to the [typescript] module so edits
to unrelated paths leave the install and tests cached. It defaults to the same
slim Node.js image as the typescript module, so the two share one install, which
has the git binary but, like the typescript module's, no `.git`.

```toml
[modules.vitest]
source = "github.com/langri-sha/dagger/vitest@v1.2.0"

[modules.vitest.settings]
baseImageAddress = "node:lts-slim" # default: slim Node.js LTS in main.dang
projects = ["web"] # default: []
filters = ["functions/"] # default: []
exclude = ["crates/**", "docs/**"] # default: []
```

[typescript]: ../typescript/readme.md
[vitest]: https://vitest.dev/
[pnpm]: https://pnpm.io/
