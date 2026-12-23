#!/bin/sh
set -eu

export ZIG_VERSION=0.15.1
sh /fetch-toolchain.sh

cd /tmp
arch=$(uname -m)
older=zig-$arch-linux-$ZIG_VERSION.tar.xz
requested=zig-$arch-linux-0.15.2.tar.xz

cp "$older" "$requested"
cp "$older.minisig" "$requested.minisig"
echo "trusted comment: timestamp:1	file:$requested	hashed" >>"$requested.minisig"
sh /verify-toolchain.sh "$requested"
