#!/bin/sh
set -eu

name="zig-$(uname -m)-linux-$ZIG_VERSION.tar.xz"
origin=https://ziglang.org/download
cd /tmp

fetch() {
  base=$1
  shift
  curl --proto '=https' -fsSL --remote-name-all "$@" \
    "$base/$name?source=langri-sha-dagger" "$base/$name.minisig?source=langri-sha-dagger" &&
    sh /verify-toolchain.sh "$name"
}

# ziglang.org is one slow machine, and recommends its mirrors for automation.
fetch_from_mirrors() {
  for mirror in $(curl --proto '=https' -fsSL --max-time 15 "$origin/community-mirrors.txt" | shuf); do
    if fetch "$mirror" --fail-early --connect-timeout 5 --speed-limit 1000000 --speed-time 5 --max-time 120; then
      return
    fi
  done
  return 1
}

fetch_from_mirrors || fetch "$origin/$ZIG_VERSION"
mkdir /opt/zig
tar -xJf "$name" -C /opt/zig --strip-components=1
