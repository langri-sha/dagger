# terraform

Checks and runs a [Terraform] root module on the version `required_version`
pins.

- **Checks (`fmt`, `validate`, `test`) and `lock`** stay credential-free,
  initializing with `-backend=false` against mocked providers.
- **Live runs (`plan`, `planOut`, `apply`, `applyPlan`, `output`, `shell`)**
  initialize against the root's backend inside an optional caller-supplied `env`
  container that carries only the credentials, mounted files, and variables the
  root needs. The module itself holds no credentials.

Each instance mounts only its root module's directory (`<rootModule>/**`) and
the paths `include` adds, excluding `.terraform/`, `*.tfstate`, `*.tfstate.*`,
`terraform.tfstate.d/`, `*.tfplan`, `*.tfplan.*`, and `.*.tfstate.lock.info`, so
a change elsewhere leaves its checks cached and local state or plan files never
enter containers or caches. The default root, `terraform`, mounts all of
`terraform/`. A root that calls shared modules, or reads files outside its
directory, lists their globs in `include`, relative to the workspace root;
absolute paths and `..` segments are rejected, here and in `rootModule`. A root
that reads the whole tree sets `include = ["terraform/**"]`; `fmt` checks only
the files an instance mounts, so that one root covers every file.

```toml
[modules.terraform]
source = "github.com/langri-sha/dagger/terraform@v1.0.0"

[modules.terraform.settings]
rootModule = "terraform/app" # default: terraform
include = ["terraform/modules/network/**"] # default: []
cacheKey = "app" # default: the root module
```

Each root module downloads providers into a cache volume of its own, locked to
one run at a time, since Terraform's plugin cache isn't safe for concurrent
writers. Root modules that share a `cacheKey` share that volume and wait on each
other. Live runs keep `TF_DATA_DIR` inside the ephemeral container and bust the
layer cache per invocation.

`--env` is optional. Pass a bare scratch `Container` carrying secrets, mounted
files (never rootfs writes), and `TF_VAR_*` variables to inherit the pinned
`hashicorp/terraform` rootfs (including `git` and CA certificates), or pass a
container with its own rootfs to keep extra tools while receiving the pinned
`/usr/local/bin/terraform` binary ahead of its `PATH`. `plan` and `apply` accept
`--targets`, `--vars`, `--refresh-only`, and `--destroy`:

```sh
dagger -c 'terraform | plan --env $(env-module | build)'
dagger -c 'terraform | apply --env $(env-module | build) --targets null_resource.example'
dagger -c 'terraform | output --env $(env-module | build) --name endpoint --raw'
dagger -c 'terraform | shell --env $(env-module | build)'
```

## Background plan and apply

`apply` needs a terminal. For an agent with none, `planOut` and `applyPlan`
split it into a plan to review and an apply of exactly that plan:

```sh
plans=${XDG_STATE_HOME:-$HOME/.local/state}/tf-plans/app
(umask 077 && mkdir -p "$plans") && chmod 700 "$plans"
dagger -c 'terraform | plan-out --env $(env-module | build) | export "'"$plans"'"'
cat "$plans/summary.txt" "$plans/sha256"
dagger -c 'terraform | summarize --env $(env-module | build) --plan "file://'"$plans"'/plan.tfplan" --sha256 <the sha256 you approved>'
dagger -c 'terraform | apply-plan --env $(env-module | build) --plan "file://'"$plans"'/plan.tfplan" --sha256 <the sha256 you approved>'
rm -r "$plans"
dagger -c 'terraform | plan-out --env $(env-module | build) | file summary.txt | contents'
```

1. `planOut` takes the same `--targets`, `--vars`, `--refresh-only` and
   `--destroy` as `plan`, and runs `terraform plan -out` with the state lock. It
   returns a directory: `plan.tfplan`, its `sha256`, and `summary.txt`, with
   counts per action, then a line per change. It never has a value, though an
   address can carry a `for_each` key. A plan the summary can't read, from a
   format it doesn't know or one with action invocations, fails the call.
   Dagger's logs and errors show `--vars`, so pass secrets as `TF_VAR_*`
   variables in `env`. The summary runs `jq` in `env`, which needs `sh`.
2. Review `summary.txt` and approve its `sha256`. `summarize` recomputes the
   summary from the plan file's own bytes, after a `sha256:` line naming them,
   to compare with the ones approved. With `--sha256` it refuses another file,
   checked on the bytes it summarizes. It needs `sh` and `sha256sum` in `env`.
3. `applyPlan` takes the file as a `Secret`, which keeps it out of the call's
   arguments and logs, and refuses with an error unless the file's sha256 is the
   one given. It checks before it touches the backend, and again on the bytes
   Terraform applies, which needs `sh` and `sha256sum` in `env`. Then it runs
   `terraform apply -input=false`, with no terminal and no prompt, and returns
   Terraform's output, which masks sensitive values. The file can be just under
   16 MiB, the engine's message limit; a larger plan fails with
   `ResourceExhausted`.
4. Plan again once it applies and expect zero counts everywhere.

Pass `--sha256` the value that was approved, never `$(cat "$plans/sha256")`: the
next `plan-out | export` rewrites that file with its own plan, and a hash read
back from it approves whatever is there.

`planOut`, `summarize` and `applyPlan` skip the function cache, since a cached
apply would report success without applying. The plan file holds every value the
plan knows, sensitive ones included. Export it to a directory outside the
workspace, private to you as above, and delete it after the apply. A module that
reads the workspace uploads every file in it, ignored or not, so a plan left in
the tree is copied into the engine cache by the next `dagger check`. The engine
still keeps the plan file in its cache until it prunes it; the plan's JSON and
Terraform's own plan output never reach a snapshot.

[terraform]: https://developer.hashicorp.com/terraform/docs
