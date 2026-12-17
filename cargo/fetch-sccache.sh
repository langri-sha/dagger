#!/bin/sh
set -eu

arch=$(uname -m)
name="sccache-$SCCACHE_VERSION-$arch-unknown-linux-musl.tar.gz"
base="https://github.com/mozilla/sccache/releases/download/$SCCACHE_VERSION"

cd /tmp
curl --proto '=https' -fsSLO "$base/$name"
curl --proto '=https' -fsSLO "$base/$name.sha256"
expected=$(tr -d ' \t\r\n' <"$name.sha256")
printf '%s  %s\n' "$expected" "$name" | sha256sum -c -
mkdir -p /opt/sccache
tar -xzf "$name" -C /opt/sccache --strip-components=1 "sccache-$SCCACHE_VERSION-$arch-unknown-linux-musl/sccache"
chmod 0755 /opt/sccache/sccache
