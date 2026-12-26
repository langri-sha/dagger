---
"dagger": patch
---

Make the `scope` module work on Dagger 1.0.0, which removed the API it listed checks with. It now needs a 1.0.0 engine or later, and its `args` are check names such as `TerraformWeb.test` instead of `--check` pairs.
