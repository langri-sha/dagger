#!/usr/bin/env bash
set -euo pipefail

here=$(cd "$(dirname "$0")" && pwd)
module=$(dirname "$here")
scratch=$(mktemp -d)
trap 'rm -rf "$scratch"' EXIT

fixture() {
  local name=$1 settings=${2:-}
  local dir=$scratch/$name
  mkdir -p "$dir/modules/cargo"
  cp -r "$here/workspace/." "$dir/"
  git -C "$dir" init --quiet
  cp "$module/main.dang" "$module/fetch-sccache.sh" "$module/dagger-module.toml" "$dir/modules/cargo/"
  cat >"$dir/dagger.toml" <<TOML
[modules.cargo]
source = "modules/cargo"

[modules.cargo.settings]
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

fixture warm
passes warm
lib=$scratch/warm/crates/sample/src/lib.rs
sed -i 's/assert_eq!(add(2, 2), 4);/assert_eq!(add(2, 2), 5);/' "$lib"
touch -t 200101010000 "$lib"
fails_with warm "left: 4"

cat >"$lib" <<'RS'
pub fn add(a: i32, b: i32) -> i32 {
    return a + b;
}
RS
touch -t 200101010000 "$lib"
fails_with warm "needless_return"

fixture unformatted
printf 'pub fn add(a:i32,b:i32)->i32{a+b}\n' >"$scratch/unformatted/crates/sample/src/lib.rs"
fails_with unformatted "Diff in"

fixture cache-key 'cacheKey = "sample"'
passes cache-key

fixture build-env
mkdir -p "$scratch/build-env/.merge-base" "$scratch/build-env/crates/sample/tests"
echo "deadbeef" >"$scratch/build-env/.merge-base/sha"
cat >"$scratch/build-env/crates/sample/tests/build.rs" <<'RS'
#[test]
fn excludes_git_metadata() {
    let root = std::path::Path::new(env!("CARGO_MANIFEST_DIR"))
        .parent()
        .unwrap()
        .parent()
        .unwrap();
    assert!(!root.join(".git").exists());
    assert!(!root.join(".merge-base").exists());
}

#[test]
fn configures_build_env() {
    assert_eq!(std::env::var("CARGO_INCREMENTAL").as_deref(), Ok("0"));
    assert_eq!(
        std::env::var("CARGO_PROFILE_DEV_DEBUG").as_deref(),
        Ok("line-tables-only")
    );
}

#[test]
fn links_with_mold() {
    let out = std::process::Command::new("readelf")
        .args(["-p", ".comment"])
        .arg(std::env::current_exe().unwrap())
        .output()
        .unwrap();
    assert!(out.status.success());
    let comment = String::from_utf8(out.stdout).unwrap();
    assert!(comment.contains("mold "), "{comment}");
}

#[test]
fn reuses_the_library_from_another_workspace() {
    assert_eq!(
        std::env::var("RUSTC_WRAPPER").as_deref(),
        Ok("/opt/sccache/sccache")
    );
    let out = std::process::Command::new("/opt/sccache/sccache")
        .arg("--show-stats")
        .output()
        .unwrap();
    assert!(out.status.success());
    let stats = String::from_utf8(out.stdout).unwrap();
    let hits = stats
        .lines()
        .find_map(|line| line.strip_prefix("Cache hits (Rust)"))
        .and_then(|count| count.trim().parse::<u64>().ok());
    assert!(matches!(hits, Some(1..)), "{stats}");
}
RS
passes build-env

fixture scoped 'include = ["Cargo.toml", "Cargo.lock", "rust-toolchain.toml", "rustfmt.toml", "crates/**"]'
mkdir -p "$scratch/scoped/apps/web" "$scratch/scoped/crates/sample/tests"
echo "frontend" >"$scratch/scoped/apps/web/index.ts"
printf 'max_width = 80\n' >"$scratch/scoped/rustfmt.toml"
cat >"$scratch/scoped/crates/sample/tests/scoped.rs" <<'RS'
#[test]
fn mounts_only_included_paths() {
    let root = std::path::Path::new(env!("CARGO_MANIFEST_DIR"))
        .parent()
        .unwrap()
        .parent()
        .unwrap();
    assert!(root.join("Cargo.toml").exists());
    assert!(!root.join("apps/web/index.ts").exists());
}
RS
passes scoped

printf 'max_width = 30\n' >"$scratch/scoped/rustfmt.toml"
fails_with scoped "Diff in"
printf 'max_width = 80\n' >"$scratch/scoped/rustfmt.toml"

fixture bad-include 'include = ["../outside"]'
fails_with bad-include "must be relative to the workspace root"

echo "== scoped: builder exposes sccache and mold"
wrapper=$(cd "$scratch/scoped" && dagger call cargo builder env-variable --name RUSTC_WRAPPER)
test "$wrapper" = "/opt/sccache/sccache"
