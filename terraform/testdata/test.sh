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
  cp "$module/main.dang" "$module/dagger-module.toml" "$module/Dockerfile" "$module/summary.jq" "$dir/modules/terraform/"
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

fixture checkpoint-disabled plain
cat >"$scratch/checkpoint-disabled/terraform/web/main.tf" <<'HCL'
terraform {
  required_version = "1.17.3"
}

resource "terraform_data" "check" {
  provisioner "local-exec" {
    command = "test \"$CHECKPOINT_DISABLE\" = 1"
  }
}
HCL
cat >"$scratch/checkpoint-disabled/terraform/web/checkpoint.tftest.hcl" <<'HCL'
run "checkpoint_disabled" {
  command = apply
}
HCL
passes checkpoint-disabled
mkdir -p "$scratch/checkpoint-disabled/modules/env"
sed 's/^name = .*/name = "env"/' "$module/dagger-module.toml" >"$scratch/checkpoint-disabled/modules/env/dagger-module.toml"
cat >"$scratch/checkpoint-disabled/modules/env/main.dang" <<'DANG'
type Env {
  pub alpine: Container! {
    container.from("alpine:3.22")
  }
}
DANG
cat >>"$scratch/checkpoint-disabled/dagger.toml" <<'TOML'

[modules.env]
source = "modules/env"
TOML
echo "== checkpoint-disabled: custom-rootfs backend sets CHECKPOINT_DISABLE=1"
# shellcheck disable=SC2016
(cd "$scratch/checkpoint-disabled" && dagger -c 'terraform | plan-out --env $(env | alpine) | export plan')
checkpoint_sha=$(cat "$scratch/checkpoint-disabled/plan/sha256")
# shellcheck disable=SC2016
(cd "$scratch/checkpoint-disabled" && dagger -c "terraform | apply-plan --env \$(env | alpine) --plan file://plan/plan.tfplan --sha256 $checkpoint_sha" >/dev/null)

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

summarizes() {
  local name=$1 expected=$2 out
  echo "== summary: $name"
  out=$(jq -s -r -f "$module/summary.jq" "$here/summary/$name")
  [ "$out" = "$expected" ] || {
    echo "$out" >&2
    echo "unexpected summary" >&2
    return 1
  }
}

refuses_to_summarize() {
  local name=$1
  echo "== summary: $name is refused"
  if jq -s -r -f "$module/summary.jq" "$here/summary/$name" >/dev/null 2>&1; then
    echo "expected failure" >&2
    return 1
  fi
}

summarizes no-changes.json 'counts: create=0 update=0 delete=0 replace=0 replace-create-first=0 read=0 drift=0 import=0 forget=0 move=0 output=0 unknown=0'
summarizes drift.json 'counts: create=0 update=0 delete=0 replace=0 replace-create-first=0 read=0 drift=3 import=0 forget=0 move=0 output=0 unknown=0
drift:
  drift terraform_data.drifted [input]
  drift terraform_data.gone (delete)
  drift terraform_data.sensitivity (no attribute change)'
summarizes reads.json 'counts: create=0 update=0 delete=1 replace=0 replace-create-first=1 read=1 drift=0 import=0 forget=0 move=0 output=0 unknown=1
delete:
  delete terraform_data.old (deposed 0123abcd) (delete_because_no_resource_config)
replace-create-first:
  replace-create-first terraform_data.cbd (replace_because_cannot_update)
read:
  read data.terraform_remote_state.deferred
unknown:
  unknown terraform_data.odd (forget+create)'
summarizes sensitivity-update.json 'counts: create=0 update=1 delete=0 replace=1 replace-create-first=0 read=0 drift=0 import=0 forget=0 move=0 output=0 unknown=0
update:
  update terraform_data.same (no attribute change)
replace:
  replace terraform_data.forced (replace_because_cannot_update by input,triggers_replace)'
summarizes nested-unknown.json 'counts: create=0 update=2 delete=0 replace=0 replace-create-first=0 read=0 drift=0 import=0 forget=0 move=0 output=0 unknown=0
update:
  update terraform_data.known (no attribute change)
  update terraform_data.nested [spec]'
summarizes map-unknown.json 'counts: create=0 update=1 delete=0 replace=0 replace-create-first=0 read=0 drift=0 import=0 forget=0 move=0 output=0 unknown=0
update:
  update terraform_data.labelled [labels]'
refuses_to_summarize empty.json
refuses_to_summarize numeric-format.json
refuses_to_summarize unknown-format.json
refuses_to_summarize actions.json
refuses_to_summarize no-document.json
refuses_to_summarize two-documents.jsonl
refuses_to_summarize applyable-without-changes.json
refuses_to_summarize no-planned-values.json

fixture saved-plan saved
mkdir -p "$scratch/saved-plan/modules/env"
sed 's/^name = .*/name = "env"/' "$module/dagger-module.toml" >"$scratch/saved-plan/modules/env/dagger-module.toml"
cat >"$scratch/saved-plan/modules/env/main.dang" <<'DANG'
type Env {
  pub writableState(state: File!): Container! {
    container.withMountedFile("/run/state/terraform.tfstate", state)
  }

  pub readOnlyState(state: Secret!): Container! {
    container.withMountedSecret("/run/state/terraform.tfstate", state, mode: 256)
  }
}
DANG
cat >>"$scratch/saved-plan/dagger.toml" <<'TOML'

[modules.env]
source = "modules/env"
TOML

values="created-value-5678 after-value-9012 before-value-3456 token-value-1234 kept-value-1111 kept-value-2222 moved-value-3333 removed-value-4444"

echo "== saved-plan: plan prints values, so the log check below can fail"
# shellcheck disable=SC2016
log=$(cd "$scratch/saved-plan" && dagger --progress=plain -c 'terraform | plan --env $(env | writable-state --state seeded.json)' 2>&1)
grep -qF 'created-value-5678' <<<"$log" || {
  echo "$log" >&2
  echo "plan log lacks a value the log check looks for" >&2
  exit 1
}

echo "== saved-plan: planOut writes the plan, its sha256 and a summary without values"
# shellcheck disable=SC2016
log=$(cd "$scratch/saved-plan" && dagger --progress=plain -c 'terraform | plan-out --env $(env | writable-state --state seeded.json) | export plan' 2>&1)
for value in $values; do
  if grep -qF "$value" <<<"$log" || grep -qF "$value" "$scratch/saved-plan/plan/summary.txt"; then
    echo "$log" >&2
    echo "value leaked: $value" >&2
    exit 1
  fi
done
expected_summary=$(
  cat <<'SUMMARY'
counts: create=2 update=1 delete=1 replace=1 replace-create-first=1 read=0 drift=0 import=0 forget=0 move=1 output=2 unknown=0
create:
  create terraform_data.created
  create terraform_data.sensitive
update:
  update terraform_data.updated [input,output]
delete:
  delete terraform_data.removed (delete_because_no_resource_config)
replace:
  replace terraform_data.replaced (replace_because_cannot_update by triggers_replace)
replace-create-first:
  replace-create-first terraform_data.replaced_first (replace_because_cannot_update by triggers_replace)
move:
  move terraform_data.new_name <- terraform_data.old_name
output:
  output create created_input
  output create token
SUMMARY
)
[ "$(cat "$scratch/saved-plan/plan/summary.txt")" = "$expected_summary" ] || {
  cat "$scratch/saved-plan/plan/summary.txt" >&2
  echo "unexpected summary" >&2
  exit 1
}
[ "$(cat "$scratch/saved-plan/plan/sha256")" = "$(sha256sum "$scratch/saved-plan/plan/plan.tfplan" | cut -d' ' -f1)" ] || {
  echo "sha256 does not match the plan file" >&2
  exit 1
}

# shellcheck disable=SC2016
run_fails_with saved-plan "planOut cannot plan a state it cannot lock" 'terraform | plan-out --env $(env | read-only-state --state file://seeded.json)' 'Error acquiring the state lock'

echo "== saved-plan: summarize recomputes the summary and sha256 from the plan file"
summarize_log=$scratch/summarize.log
# shellcheck disable=SC2016
out=$(cd "$scratch/saved-plan" && dagger --progress=plain -c 'terraform | summarize --env $(env | writable-state --state seeded.json) --plan file://plan/plan.tfplan' 2>"$summarize_log")
[ "$out" = "sha256: $(cat "$scratch/saved-plan/plan/sha256")
$(cat "$scratch/saved-plan/plan/summary.txt")" ] || {
  echo "$out" >&2
  echo "summarize differs from what planOut wrote" >&2
  exit 1
}
for value in $values; do
  if grep -qF "$value" "$summarize_log"; then
    cat "$summarize_log" >&2
    echo "value leaked: $value" >&2
    exit 1
  fi
done

echo "== saved-plan: summarize accepts the plan's own sha256"
# shellcheck disable=SC2016
out=$(cd "$scratch/saved-plan" && dagger -c "terraform | summarize --env \$(env | writable-state --state seeded.json) --plan file://plan/plan.tfplan --sha256 $(cat "$scratch/saved-plan/plan/sha256")" 2>/dev/null)
grep -qF "sha256: $(cat "$scratch/saved-plan/plan/sha256")" <<<"$out" || {
  echo "$out" >&2
  echo "summarize did not print the sha256" >&2
  exit 1
}

# shellcheck disable=SC2016
run_fails_with saved-plan "summarize refuses another sha256" 'terraform | summarize --env $(env | writable-state --state seeded.json) --plan file://plan/plan.tfplan --sha256 0000000000000000000000000000000000000000000000000000000000000000' 'does not match the expected 0000000000000000000000000000000000000000000000000000000000000000; nothing was summarized'

garbage_log=$scratch/garbage.log
echo "== saved-plan: summarize refuses a file that is not a plan, without echoing it"
# shellcheck disable=SC2016
if (cd "$scratch/saved-plan" && dagger --progress=plain -c 'terraform | summarize --env $(env | writable-state --state seeded.json) --plan file://seeded.json' >/dev/null 2>"$garbage_log"); then
  echo "expected failure" >&2
  exit 1
fi
grep -qF 'the plan summary failed, so nothing was returned' "$garbage_log" || {
  cat "$garbage_log" >&2
  echo "missing the summary failure" >&2
  exit 1
}
if grep -qF 'before-value-3456' "$garbage_log"; then
  cat "$garbage_log" >&2
  echo "the file's content leaked into the log" >&2
  exit 1
fi

echo "== saved-plan: summarize surfaces a backend failure as itself"
printf 'not a state\n' >"$scratch/saved-plan/broken-state.json"
# shellcheck disable=SC2016
if out=$(cd "$scratch/saved-plan" && dagger -c 'terraform | summarize --env $(env | writable-state --state broken-state.json) --plan file://plan/plan.tfplan' 2>&1); then
  echo "expected failure" >&2
  exit 1
fi
if grep -qF 'the plan summary failed' <<<"$out"; then
  echo "$out" >&2
  echo "a backend failure was reported as a summary failure" >&2
  exit 1
fi

zeros=0000000000000000000000000000000000000000000000000000000000000000
sha=$(cat "$scratch/saved-plan/plan/sha256")

# shellcheck disable=SC2016
run_fails_with saved-plan "applyPlan refuses a malformed sha256" 'terraform | apply-plan --env $(env | writable-state --state seeded.json) --plan file://plan/plan.tfplan --sha256 0000' 'sha256 must be 64 lowercase hex digits'

echo "== saved-plan: applyPlan refuses another sha256 without applying"
out=$(cd "$scratch/saved-plan" && dagger --progress=plain -c "terraform | apply-plan --env \$(env | writable-state --state seeded.json) --plan file://plan/plan.tfplan --sha256 $zeros" 2>&1) && {
  echo "expected failure" >&2
  exit 1
}
grep -qF "does not match the expected $zeros; nothing was applied" <<<"$out" || {
  echo "$out" >&2
  echo "missing the sha256 mismatch error" >&2
  exit 1
}

echo "== saved-plan: applyPlan refuses a plan changed by one byte without applying"
cp "$scratch/saved-plan/plan/plan.tfplan" "$scratch/saved-plan/tampered.tfplan"
byte=$(dd if="$scratch/saved-plan/tampered.tfplan" bs=1 skip=100 count=1 status=none | od -An -tu1 | tr -d ' ')
# shellcheck disable=SC2059
printf "$(printf '\\%03o' $((byte ^ 255)))" | dd of="$scratch/saved-plan/tampered.tfplan" bs=1 seek=100 conv=notrunc status=none
out=$(cd "$scratch/saved-plan" && dagger --progress=plain -c "terraform | apply-plan --env \$(env | writable-state --state seeded.json) --plan file://tampered.tfplan --sha256 $sha" 2>&1) && {
  echo "expected failure" >&2
  exit 1
}
grep -qF "does not match the expected $sha; nothing was applied" <<<"$out" || {
  echo "$out" >&2
  echo "missing the sha256 mismatch error" >&2
  exit 1
}
if grep -qE 'Creating|Modifying|Destroying' <<<"$out"; then
  echo "$out" >&2
  echo "a tampered plan was applied" >&2
  exit 1
fi

echo "== saved-plan: applyPlan refuses a plan swapped after the check without applying"
reads_before_swap=2
rm -f "$scratch/saved-plan/reads"
cat >"$scratch/saved-plan/swap-plan.sh" <<SH
#!/bin/sh
reads=\$(cat "$scratch/saved-plan/reads" 2>/dev/null || echo 0)
echo \$((reads + 1)) >"$scratch/saved-plan/reads"
if [ "\$reads" -lt $reads_before_swap ]; then
  cat "$scratch/saved-plan/plan/plan.tfplan"
else
  cat "$scratch/saved-plan/tampered.tfplan"
fi
SH
chmod +x "$scratch/saved-plan/swap-plan.sh"
out=$(cd "$scratch/saved-plan" && dagger --progress=plain -c "terraform | apply-plan --env \$(env | writable-state --state seeded.json) --plan 'cmd://$scratch/saved-plan/swap-plan.sh' --sha256 $sha" 2>&1) && {
  echo "expected failure" >&2
  exit 1
}
grep -qF 'plan sha256 changed after the check; nothing was applied' <<<"$out" || {
  echo "$out" >&2
  echo "missing the changed plan error" >&2
  exit 1
}
if grep -qE 'Creating|Modifying|Destroying' <<<"$out"; then
  echo "$out" >&2
  echo "a swapped plan was applied" >&2
  exit 1
fi

echo "== saved-plan: summarize refuses a plan swapped after the check without summarizing"
rm -f "$scratch/saved-plan/reads"
out=$(cd "$scratch/saved-plan" && dagger --progress=plain -c "terraform | summarize --env \$(env | writable-state --state seeded.json) --plan 'cmd://$scratch/saved-plan/swap-plan.sh' --sha256 $sha" 2>&1) && {
  echo "expected failure" >&2
  exit 1
}
grep -qE '^(Error: |! )plan sha256 changed after the check; nothing was summarized' <<<"$out" || {
  echo "$out" >&2
  echo "missing the changed plan error" >&2
  exit 1
}
if grep -qE '^sha256: |^counts: ' <<<"$out"; then
  echo "$out" >&2
  echo "a swapped plan was summarized" >&2
  exit 1
fi
if grep -qF 'the plan summary failed' <<<"$out"; then
  echo "$out" >&2
  echo "a swapped plan was reported as a summary failure" >&2
  exit 1
fi

echo "== saved-plan: applyPlan locks the state"
out=$(cd "$scratch/saved-plan" && dagger --progress=plain -c "terraform | apply-plan --env \$(env | read-only-state --state file://seeded.json) --plan file://plan/plan.tfplan --sha256 $sha" 2>&1) && {
  echo "expected failure" >&2
  exit 1
}
grep -qF 'Error acquiring the state lock' <<<"$out" || {
  echo "$out" >&2
  echo "missing the state lock error" >&2
  exit 1
}

echo "== saved-plan: applyPlan refuses a plan for an older state"
sed 's/"serial": 1/"serial": 2/' "$scratch/saved-plan/seeded.json" >"$scratch/saved-plan/newer.json"
out=$(cd "$scratch/saved-plan" && dagger --progress=plain -c "terraform | apply-plan --env \$(env | writable-state --state newer.json) --plan file://plan/plan.tfplan --sha256 $sha" 2>&1) && {
  echo "expected failure" >&2
  exit 1
}
grep -qF 'Saved plan is stale' <<<"$out" || {
  echo "$out" >&2
  echo "missing the stale plan error" >&2
  exit 1
}

echo "== saved-plan: applyPlan applies the saved plan without a terminal"
out=$(cd "$scratch/saved-plan" && dagger --progress=plain -c "terraform | apply-plan --env \$(env | writable-state --state seeded.json) --plan file://plan/plan.tfplan --sha256 $sha" 2>&1)
grep -qF 'Apply complete! Resources: 4 added, 1 changed, 3 destroyed.' <<<"$out" || {
  echo "$out" >&2
  echo "plan was not applied" >&2
  exit 1
}
grep -qF 'token = <sensitive>' <<<"$out" || {
  echo "$out" >&2
  echo "sensitive output was not masked" >&2
  exit 1
}
if grep -qF 'token-value-1234' <<<"$out"; then
  echo "$out" >&2
  echo "sensitive value leaked into apply output" >&2
  exit 1
fi
