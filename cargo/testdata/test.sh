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

fixture passing
passes passing

fixture unformatted
printf 'pub fn add(a:i32,b:i32)->i32{a+b}\n' >"$scratch/unformatted/crates/sample/src/lib.rs"
fails_with unformatted "Diff in"

fixture clippy-warning
cat >"$scratch/clippy-warning/crates/sample/src/lib.rs" <<'RS'
pub fn add(a: i32, b: i32) -> i32 {
    return a + b;
}
RS
fails_with clippy-warning "needless_return"

fixture failing-test
sed -i 's/assert_eq!(add(2, 2), 4);/assert_eq!(add(2, 2), 5);/' \
  "$scratch/failing-test/crates/sample/src/lib.rs"
fails_with failing-test "left: 4"

fixture cache-key 'cacheKey = "sample"'
passes cache-key

fixture build-env
cat >"$scratch/build-env/crates/sample/src/lib.rs" <<'RS'
pub fn add(a: i32, b: i32) -> i32 {
    a + b
}

#[cfg(test)]
mod tests {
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
        let exe = std::fs::read(std::env::current_exe().unwrap()).unwrap();
        assert!(exe.windows(5).any(|w| w == b"mold "));
    }

    #[test]
    fn compiles_through_sccache() {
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
        assert!(stats.contains("Compile requests"), "{stats}");
        assert!(!stats.contains("Compile requests                      0"));
    }
}
RS
passes build-env
