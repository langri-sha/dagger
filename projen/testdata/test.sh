#!/usr/bin/env bash
set -euo pipefail

here=$(cd "$(dirname "$0")" && pwd)
module=$(dirname "$here")
modules=$(dirname "$module")
scratch=$(mktemp -d)
trap 'rm -rf "$scratch"' EXIT

commit() {
  git -c user.name=fixture -c user.email=fixture@example.com commit --quiet "$@"
}

fixture() {
  local dir=$scratch/$1 settings=${2:-}
  mkdir -p "$dir/modules/projen" "$dir/modules/typescript"
  cp -r "$here/workspace/." "$dir/"
  cp "$module/main.dang" "$module/dagger-module.toml" "$dir/modules/projen/"
  cp "$modules/typescript/main.dang" "$modules/typescript/dagger-module.toml" "$dir/modules/typescript/"
  printf '[modules.projen]\nsource = "modules/projen"\n\n[modules.projen.settings]\n%s\n' "$settings" >"$dir/dagger.toml"
  git -C "$dir" init --quiet -b main
  git -C "$dir" add -A
  (cd "$dir" && commit -m base)
}

run_id=$(date +%s)-$$

upgrade_stamp() {
  local dir=$scratch/$1
  sed 's/stamp@file:stamp-1/stamp@file:stamp-2/' "$dir/projenrc.js" >"$dir/projenrc.js.next"
  printf '\n// %s\n' "$run_id" >>"$dir/projenrc.js.next"
  mv "$dir/projenrc.js.next" "$dir/projenrc.js"
  (cd "$dir" && commit -am "Upgrade stamp")
}

edit_stamp() {
  printf '0-%s\n' "$run_id" >"$scratch/$1/stamp.txt"
  (cd "$scratch/$1" && commit -am "Edit the stamp")
}

stamp_is() {
  local name=$1 stamp=$2
  echo "== $name: stamp $stamp"
  test "$(cat "$scratch/$name/stamp.txt")" = "$stamp"
}

passes() {
  local name=$1
  echo "== $name: dagger check passes"
  (cd "$scratch/$name" && dagger check)
}

fails_with() {
  local name=$1 message=$2 output
  echo "== $name: dagger check fails with: $message"
  if output=$(cd "$scratch/$name" && dagger --progress=plain -vvv check 2>&1); then
    echo "expected failure" >&2
    return 1
  fi
  printf '%s\n' "$output" >"$scratch/$name.log"
  grep -qF "$message" <<<"$output" || {
    echo "$output" >&2
    echo "missing: $message" >&2
    return 1
  }
}

synth_install() {
  local name=$1 expected=$2 id
  echo "== $name: synth install $expected"
  id=$(grep -m1 -E "withExec sh -eu -c 'set -eu" "$scratch/$name.log" | awk '{print $1}')
  [ -n "$id" ] || {
    echo "missing synth exec in $name.log" >&2
    return 1
  }
  if grep -qE "^$id +: .*Done in .* using pnpm" "$scratch/$name.log"; then
    [ "$expected" = ran ] || {
      echo "pnpm install ran when manifests did not change" >&2
      return 1
    }
  else
    [ "$expected" = skipped ] || {
      echo "pnpm install was skipped when manifests changed" >&2
      return 1
    }
  fi
}

generate() {
  local name=$1
  echo "== $name: dagger generate"
  (cd "$scratch/$name" && dagger generate -y)
}

fixture synthesized
passes synthesized

fixture upgraded-component
upgrade_stamp upgraded-component
fails_with upgraded-component "generated files are not up to date"
synth_install upgraded-component ran
generate upgraded-component
stamp_is upgraded-component 2
grep -qF '"stamp": "file:stamp-2"' "$scratch/upgraded-component/package.json"
grep -qF 'stamp@file:stamp-2' "$scratch/upgraded-component/pnpm-lock.yaml"
passes upgraded-component

fixture edited-output
edit_stamp edited-output
fails_with edited-output "generated files are not up to date"
synth_install edited-output skipped
generate edited-output
stamp_is edited-output 1
passes edited-output

add_before_synth() {
  local dir=$scratch/$1 snippet=$2
  SNIPPET="$snippet" RUN_ID="$run_id" node -e '
    const fs = require("node:fs")
    const path = process.argv[1]
    const content = fs.readFileSync(path, "utf8")
    const next = content.replace("project.synth()", process.env.SNIPPET + "\n// " + process.env.RUN_ID + "\nproject.synth()")
    if (next === content) process.exit(1)
    fs.writeFileSync(path, next)
  ' "$dir/projenrc.js"
  (cd "$dir" && commit -am "Update projenrc")
}

fixture changed-npmrc
add_before_synth changed-npmrc 'new TextFile(project, ".npmrc", { lines: ["auto-install-peers=true"] })'
fails_with changed-npmrc "generated files are not up to date"
synth_install changed-npmrc ran
generate changed-npmrc
grep -qF 'auto-install-peers=true' "$scratch/changed-npmrc/.npmrc"
passes changed-npmrc

fixture post-synthesize
add_before_synth post-synthesize 'const { Component } = require("projen"); const { writeFileSync } = require("node:fs"); class PostMarker extends Component { postSynthesize() { writeFileSync("post-synth.txt", "ran\n") } } new PostMarker(project)'
fails_with post-synthesize "generated files are not up to date"
synth_install post-synthesize skipped
generate post-synthesize
test "$(cat "$scratch/post-synthesize/post-synth.txt")" = ran
passes post-synthesize

fixture image-with-git 'baseImageAddress = "node:24"'
passes image-with-git
