# dagger

## 2.10.0

### Minor Changes

- 36a2ffc: Add an `exclude` setting to the `typescript`, `next`, and `vitest` modules so edits to unrelated paths leave installs, builds, and tests cached.

### Patch Changes

- 4dd82bf: Default the `ci` module to the slim Node.js image and reuse `typescript.base` for its installed workspace container while keeping `ci/packages` lightweight.
- 0eec13e: Skip `pnpm install --no-frozen-lockfile` in the `projen` module when `pnpm projen --no-post` leaves pnpm install inputs (`package.json`, `pnpm-workspace.yaml`, `.npmrc`, `*.patch`, `.pnpmfile.*`) unchanged, while still running `pnpm projen` for `postSynthesize` hooks.

## 2.9.3

### Patch Changes

- 14fb5cd: Disable HashiCorp Checkpoint network calls (`CHECKPOINT_DISABLE=1`) in the `terraform` module.

## 2.9.2

### Patch Changes

- cb29246: Exclude `.git` and `.merge-base` from the `cargo` module's workspace source so checkouts of the same tree keep checks cached.

## 2.9.1

### Patch Changes

- 0126d73: Make the `scope` module work on Dagger 1.0.0, which removed the API it listed checks with. It now needs a 1.0.0 engine or later, and its `args` are check names such as `TerraformWeb.test` instead of `--check` pairs.

## 2.9.0

### Minor Changes

- e6dcb9d: Add an optional `include` glob list to the `cargo` module so mixed-language workspaces can restrict mounted inputs to Rust files, and expose its configured `builder` container for downstream modules.

### Patch Changes

- 850845e: Check the Zig archive's name only against the comment that Zig signed, on every version of minisign
- c41d480: Download Zig from its community mirrors, which are faster than ziglang.org, and check the same signature

## 2.8.1

### Patch Changes

- d418c42: Report unknown values nested in blocks and maps in `terraform` plan summaries, say when `summarize` finds the plan swapped after its check, and export saved plans outside the workspace.

## 2.8.0

### Minor Changes

- d89686c: Add `planOut`, `summarize` and `applyPlan` to the `terraform` module, which plan to a saved file with a value-free summary and sha256, recompute that summary from the file, then apply exactly that file without a terminal or a prompt.

## 2.7.0

### Minor Changes

- be982fc: Speed up `cargo` module checks with per-workspace, per-check target cache volumes (`cacheKey`), `CARGO_INCREMENTAL=0`, line-table dev debuginfo, the `mold` linker, and cross-workspace crate caching through `sccache`.

## 2.6.0

### Minor Changes

- b0f83a5: Add `plan`, `apply`, `output`, and `shell` to the `terraform` module, running against the root's backend inside an optional caller-supplied `env` container while keeping checks credential-free and excluding local state and plan files from mounted sources.

## 2.5.0

### Minor Changes

- 4cd5b62: Install git and CA certificates in the typescript base ahead of the source, with `apt-get` or `apk`, so the typescript, vitest and next modules ship git.

### Patch Changes

- d9da93f: Leave `.git` and `.merge-base` out of the typescript and ci module sources, so a tree checked out again reuses the layers built on it. Git commands in `/src` no longer see a repository.
- 0f41689: Pin `sort-package-json` in `ci/packages`, which ran at `latest`, so a release no longer changes the check by itself.
- 2e5e9ea: The projen module no longer installs git and CA certificates on top of the source; the typescript base it builds on provides them.
- b057a16: Run `ci/packages` on the manifests and lock file alone, so a change to any other file leaves the check cached.

## 2.4.2

### Patch Changes

- e4ecde1: Read both Dagger check link forms in the scope module, so it works on Dagger beta.28 and beta.30.

## 2.4.1

### Patch Changes

- 092c486: Restore variable substitution in nginx test specs under Dang 2.5.

## 2.4.0

### Minor Changes

- 252b52c: Add a scope module that selects Dagger checks from changed paths and checked-in
  rules.

### Patch Changes

- e54ab90: Preserve Git index delimiters when loading Beachball and Changesets on Dagger beta.28.

## 2.3.0

### Minor Changes

- 352958e: Build the app's tsconfig project references before `next build` in the `next` module

### Patch Changes

- 941ede7: Fix the supabase module under Dagger v1.0.0-beta.26

## 2.2.0

### Minor Changes

- 1e73be0: Add a zig module that checks Zig projects
