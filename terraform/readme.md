# terraform

Checks and runs a [Terraform] root module on the version `required_version`
pins.

- **Checks (`fmt`, `validate`, `test`) and `lock`** stay credential-free,
  initializing with `-backend=false` against mocked providers.
- **Live runs (`plan`, `apply`, `output`, `shell`)** initialize against the
  root's backend inside an optional caller-supplied `env` container that carries
  only the credentials, mounted files, and variables the root needs. The module
  itself holds no credentials.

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

[terraform]: https://developer.hashicorp.com/terraform/docs
