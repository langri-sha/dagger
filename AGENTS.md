# AGENTS.md

Context for AI coding agents working in this repo.

## What this is

A repository of reusable Dagger modules: Dang modules for Dagger 1.0, one per
top-level directory (`actionlint/`, `beachball/`, `cargo/`, `changesets/`,
`ci/`, `next/`, `nginx/`, `projen/`, `scope/`, `terraform/`, `typescript/`,
`vitest/`, `zig/`).

## Who owns which file

Projen manages the repository root: `package.json`, `pnpm-workspace.yaml`,
`renovate.json5`, `prettier.config.js`, `license`, `CODEOWNERS`,
`.editorconfig`, `.gitignore`, `.gitattributes`, `.prettierignore` and
`.projen/`, and each module's `dagger-module.toml`, written from the `dagger`
option with the one engine version they all declare. Edit `.projenrc.ts` and run
`pnpm projen` rather than editing them by hand.

## Releases

Every pull request carries a change file, from `pnpm changeset` or written by
hand:

<!-- prettier-ignore -->
```md
---
"dagger": minor
---

Summary
```

The package is the repo as a whole, so the bump covers every module:

- **major:** a breaking change to a module's interface.
- **minor:** a new module or feature.
- **patch:** fixes.

Changes that release nothing, such as dependency and tooling updates, get an
empty change file (`pnpm exec changeset --empty`), which Renovate pull requests
receive automatically.

A release is cut by dispatching the Release workflow: it consumes the change
files, commits the version bump and changelog to `main`, tags `vX.Y.Z` and
creates the GitHub Release. Consumers pin
`github.com/langri-sha/dagger/<module>@vX.Y.Z`. Never tag by hand.

## Root commands

```sh
pnpm projen   # synthesize root config; idempotent
pnpm format   # prettier --write .
actionlint/testdata/test.sh  # lint fixture workflows with the actionlint module; needs `dagger`
beachball/testdata/test.sh   # run the beachball module on throwaway git fixtures; needs `dagger`
cargo/testdata/test.sh       # check fixture Cargo workspaces with the cargo module; needs `dagger`
changesets/testdata/test.sh  # run the changesets module on throwaway git fixtures; needs `dagger`
ci/testdata/test.sh          # run the ci module on throwaway fixtures; needs `dagger`
next/testdata/test.sh        # build a fixture Next.js app with the next module; needs `dagger`
nginx/testdata/test.sh       # check a fixture nginx image with the nginx module; needs `dagger`
projen/testdata/test.sh      # synthesize a fixture projen project with the projen module; needs `dagger`
scope/testdata/test.sh       # resolve scope from fixture rules; needs `dagger` and `jq`
terraform/testdata/test.sh   # check fixture Terraform roots, and plan and apply saved plans, with the terraform module; needs `dagger` and `jq`
typescript/testdata/test.sh  # install a fixture workspace in layers and run its prepublishOnly scripts with the typescript module; needs `dagger`
vitest/testdata/test.sh      # run fixture Vitest suites with the vitest module; needs `dagger`
zig/testdata/test.sh         # build and test fixture Zig projects with the zig module; needs `dagger`
dagger check                 # what CI runs: Prettier, projen through ./projen, and the package checks through ./ci; the change-file checks through ./changesets fail locally without the `.merge-base` that langri-sha/github's merge-base action writes
```

## Conventions

- **Atomic commits.** One change per commit. The maintainer is strict about this
  — bundling unrelated edits will get rolled back.
- **No idempotent fluff.** `cmd || true`, swallowed errors, "tolerate
  pre-existing state" patterns are explicitly disliked. Prefer strict failure
  with a clear error over silent recovery.
- **Don't speculate, verify.** Before claiming "this won't work because X",
  actually try X.
- **Comments explain _why_, not _what_.** The reader can see what the code does.
- **No emojis** unless explicitly requested.
