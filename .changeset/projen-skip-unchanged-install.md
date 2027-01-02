---
"dagger": patch
---

Skip `pnpm install --no-frozen-lockfile` in the `projen` module when `pnpm projen --no-post` leaves pnpm install inputs (`package.json`, `pnpm-workspace.yaml`, `.npmrc`, `*.patch`, `.pnpmfile.*`) unchanged, while still running `pnpm projen` for `postSynthesize` hooks.
