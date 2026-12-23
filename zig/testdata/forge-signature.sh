#!/bin/sh
set -eu

# renovate: datasource=git-tags depName=https://codeberg.org/ziglang/zig
export ZIG_VERSION=0.17.1
sh /fetch-toolchain.sh

cd /tmp
arch=$(uname -m)
genuine=zig-$arch-linux-$ZIG_VERSION.tar.xz
requested=zig-$arch-linux-0.0.0.tar.xz

cp "$genuine" "$requested"
cp "$genuine.minisig" "$requested.minisig"
echo "trusted comment: timestamp:1	file:$requested	hashed" >>"$requested.minisig"
sh /verify-toolchain.sh "$requested"
