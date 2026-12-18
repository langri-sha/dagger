#!/usr/bin/env bash
set -euo pipefail

here=$(cd "$(dirname "$0")" && pwd)
module=$(dirname "$here")
scratch=$(mktemp -d)
trap 'rm -rf "$scratch"' EXIT

fixture() {
  local name=$1 workspace=$2 settings=${3:-} root=${4:-terraform/web}
  local dir=$scratch/$name
  mkdir -p "$dir/modules/terraform"
  cp -r "$here/$workspace/." "$dir/"
  git -C "$dir" init --quiet
  cp "$module/main.dang" "$module/dagger-module.toml" "$module/Dockerfile" "$dir/modules/terraform/"
  cat >"$dir/dagger.toml" <<TOML
[modules.terraform]
source = "modules/terraform"

[modules.terraform.settings]
rootModule = "$root"
$settings
TOML
}

passes() {
  local name=$1
  echo "== $name: dagger check passes"
  (cd "$scratch/$name" && dagger check)
}

fails_with() {
  local name=$1 message=$2 output
  echo "== $name: dagger check fails with: $message"
  if output=$(cd "$scratch/$name" && dagger check 2>&1); then
    echo "expected failure" >&2
    return 1
  fi
  grep -qF "$message" <<<"$output" || {
    echo "$output" >&2
    echo "missing: $message" >&2
    return 1
  }
}

run_contains() {
  local name=$1 label=$2 cmd=$3 expected=$4 out
  echo "== $name: $label"
  out=$(cd "$scratch/$name" && dagger -c "$cmd")
  grep -qF "$expected" <<<"$out" || {
    echo "$out" >&2
    echo "missing: $expected" >&2
    return 1
  }
}

run_fails_with() {
  local name=$1 label=$2 cmd=$3 expected=$4 out
  echo "== $name: $label"
  if out=$(cd "$scratch/$name" && dagger -c "$cmd" 2>&1); then
    echo "expected failure" >&2
    return 1
  fi
  grep -qF "$expected" <<<"$out" || {
    echo "$out" >&2
    echo "missing: $expected" >&2
    return 1
  }
}

fixture plain plain
passes plain

fixture plain-cache-key plain 'cacheKey = "plain-web"'
passes plain-cache-key

fixture invite-included invite 'include = ["templates/**"]'
passes invite-included

fixture invite-excluded invite
fails_with invite-excluded "no file exists at"

fixture absolute-include invite 'include = ["/templates/**"]'
fails_with absolute-include "include /templates/** must be relative to the workspace root"

fixture parent-include invite 'include = ["templates/../../secrets/**"]'
fails_with parent-include "include templates/../../secrets/** must be relative to the workspace root"

fixture absolute-root plain "" /terraform/web
fails_with absolute-root "rootModule /terraform/web must be relative to the workspace root"

fixture parent-root plain "" terraform/../../web
fails_with parent-root "rootModule terraform/../../web must be relative to the workspace root"

fixture shared-included shared 'include = ["terraform/modules/network/**"]' terraform/app
passes shared-included

fixture shared-excluded shared "" terraform/app
fails_with shared-excluded "Unreadable module directory"

fixture shared-whole-tree shared 'include = ["terraform/**"]' terraform/app
passes shared-whole-tree

fixture shared-trailing-slash shared 'include = ["terraform/modules/network/**"]' terraform/app/
passes shared-trailing-slash

fixture flat-default-root flat "" terraform
passes flat-default-root

fixture state-excluded plain
mkdir -p "$scratch/state-excluded/terraform/web/terraform.tfstate.d/dev"
printf '{"version": 4}\n' >"$scratch/state-excluded/terraform/web/terraform.tfstate"
printf '{"version": 4}\n' >"$scratch/state-excluded/terraform/web/terraform.tfstate.backup"
printf '{"version": 4}\n' >"$scratch/state-excluded/terraform/web/terraform.tfstate.d/dev/terraform.tfstate"
printf 'fake-plan\n' >"$scratch/state-excluded/terraform/web/out.tfplan"
printf 'fake-plan\n' >"$scratch/state-excluded/terraform/web/out.tfplan.json"
printf '{"ID":"lock"}\n' >"$scratch/state-excluded/terraform/web/.terraform.tfstate.lock.info"
printf '{"ID":"lock"}\n' >"$scratch/state-excluded/terraform/web/.custom.tfstate.lock.info"
passes state-excluded
echo "== state-excluded: local state, plan, and lock files stay out of source"
entries=$(cd "$scratch/state-excluded" && dagger -c 'terraform | source | directory terraform/web | entries')
if grep -qE 'tfstate|tfplan|lock\.info' <<<"$entries"; then
  echo "$entries" >&2
  echo "state, plan, or lock file leaked into mounted source" >&2
  exit 1
fi

run_contains plain "plan without env uses default variable" 'terraform | plan' 'greeting = "Hello, guest"'
run_contains plain "plan with --vars overrides variable" 'terraform | plan --vars name=world' 'greeting = "Hello, world"'
run_contains plain "plan accepts --targets" 'terraform | plan --targets terraform_data.missing' 'Resource targeting is in effect'
run_contains plain "plan accepts --refresh-only" 'terraform | plan --refresh-only' 'greeting = "Hello, guest"'
run_contains plain "plan accepts --destroy" 'terraform | plan --destroy' 'No changes'
run_fails_with plain "plan rejects malformed --vars without =" 'terraform | plan --vars badvar' 'var "badvar" must be in NAME=value form'
run_fails_with plain "plan rejects malformed --vars with empty name" 'terraform | plan --vars =value' 'var "=value" must be in NAME=value form'
run_fails_with plain "plan rejects empty --targets" 'terraform | plan --targets " "' 'target must not be empty'
run_fails_with plain "plan rejects --refresh-only with --destroy" 'terraform | plan --refresh-only --destroy' 'refreshOnly and destroy cannot be combined'
run_fails_with plain "output rejects --raw without --name" 'terraform | output --raw' 'raw requires an output name'
run_fails_with plain "output rejects flag-like --name" 'terraform | output --name -json' 'output name "-json" must not start with "-"'

fixture env-run plain
cat >"$scratch/env-run/terraform/web/main.tf" <<'HCL'
terraform {
  required_version = "1.17.3"

  backend "local" {
    path = "/run/state/terraform.tfstate"
  }
}

variable "name" {
  type    = string
  default = "guest"
}

variable "secret_file" {
  type    = string
  default = ""
}

output "greeting" {
  value = "Hello, ${var.name}"
}

output "secret_length" {
  value = var.secret_file != "" ? length(trimspace(file(var.secret_file))) : 0
}
HCL
mkdir -p "$scratch/env-run/modules/env"
sed 's/^name = .*/name = "env"/' "$module/dagger-module.toml" >"$scratch/env-run/modules/env/dagger-module.toml"
cat >"$scratch/env-run/modules/env/main.dang" <<'DANG'
type Env {
  pub scratch(val: Secret!): Container! {
    container
      .withSecretVariable("TF_VAR_name", val)
      .withMountedSecret("/run/secrets/check.txt", val, mode: 256)
      .withEnvVariable("TF_VAR_secret_file", "/run/secrets/check.txt")
  }

  pub scratchPlain: Container! {
    container.withEnvVariable("TF_VAR_name", "from-scratch")
  }

  pub alpine: Container! {
    container
      .from("alpine:3.22")
      .withEnvVariable("TF_VAR_name", "from-alpine")
  }

  pub seeded(state: Secret!): Container! {
    container.withMountedSecret("/run/state/terraform.tfstate", state, mode: 256)
  }
}
DANG
cat >>"$scratch/env-run/dagger.toml" <<'TOML'

[modules.env]
source = "modules/env"
TOML

# shellcheck disable=SC2016
run_contains env-run "scratch env inherits terraform rootfs and preserves plain env" 'terraform | plan --env $(env | scratch-plain)' '"Hello, from-scratch"'

echo "== env-run: scratch env passes secret env and mounted secret file while scrubbing stdout"
# shellcheck disable=SC2016
out=$(cd "$scratch/env-run" && TEST_TF_SECRET=super-secret-token dagger -c 'terraform | plan --env $(env | scratch --val env://TEST_TF_SECRET)')
grep -qF '"Hello, ***"' <<<"$out" || {
  echo "$out" >&2
  echo "missing scrubbed secret greeting" >&2
  exit 1
}
grep -qF 'secret_length = 18' <<<"$out" || {
  echo "$out" >&2
  echo "mounted secret file was not read inside scratch env" >&2
  exit 1
}
if grep -qF 'super-secret-token' <<<"$out"; then
  echo "$out" >&2
  echo "secret leaked into stdout" >&2
  exit 1
fi

# shellcheck disable=SC2016
run_contains env-run "custom-rootfs env keeps rootfs and receives pinned terraform binary" 'terraform | plan --env $(env | alpine)' '"Hello, from-alpine"'

cat >"$scratch/env-run/seeded.json" <<'JSON'
{
  "version": 4,
  "terraform_version": "1.17.3",
  "serial": 1,
  "lineage": "00000000-0000-0000-0000-000000000001",
  "outputs": {
    "greeting": {
      "value": "Hello, seeded",
      "type": "string"
    }
  },
  "resources": []
}
JSON
# shellcheck disable=SC2016
run_contains env-run "output prints all outputs from backend state" 'terraform | output --env $(env | seeded --state file://seeded.json)' 'greeting = "Hello, seeded"'
# shellcheck disable=SC2016
run_contains env-run "output prints a named output" 'terraform | output --env $(env | seeded --state file://seeded.json) --name greeting' '"Hello, seeded"'
# shellcheck disable=SC2016
out=$(cd "$scratch/env-run" && dagger -c 'terraform | output --env $(env | seeded --state file://seeded.json) --name greeting --raw')
[ "$out" = "Hello, seeded" ] || {
  echo "expected raw output 'Hello, seeded', got: $out" >&2
  exit 1
}
