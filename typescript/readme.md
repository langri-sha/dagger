# typescript

Type-checks a [pnpm] workspace's project references with `tsc --build`, using
the [TypeScript] version the lock file installs. `projects` lists what to build,
for tsconfig files the root one doesn't reference.

The image gets git and CA certificates first, from `apt-get` or `apk`, so
`baseImageAddress` needs one of them.

The install runs in layers: the lock file, pnpm's settings, patches and every
workspace manifest install the dependencies and build them, and only then comes
the rest of the source, where `pnpm rebuild --pending` runs the workspace's own
lifecycle scripts. An edit to any other file reuses the dependency layers. The
source leaves out `.git` and `.merge-base`, whose contents differ between
checkouts of the same tree and would re-key every layer after it, so git
commands in `/src` no longer see a repository.

The `publishable` check runs every package's `prepublishOnly` script, the
workspace root's too, as publishing would, so a build that only fails at release
fails the pull request, then validates each `.jsii` they write with `jsii-tree`.
It does nothing unless `prepublish` is set, since those scripts build and may
have side effects.

In mixed-language workspaces, set `exclude` to globs relative to the workspace
root for unrelated paths so edits there leave the install and checks cached.

```toml
[modules.typescript]
source = "github.com/langri-sha/dagger/typescript@v1.0.0"

[modules.typescript.settings]
baseImageAddress = "node:lts-slim" # default: slim Node.js LTS in main.dang
projects = ["."] # default
prepublish = false # default
exclude = ["crates/**", "docs/**"] # default: []
```

[typescript]: https://www.typescriptlang.org/docs/
[pnpm]: https://pnpm.io/
