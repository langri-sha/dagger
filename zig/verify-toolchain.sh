#!/bin/sh
set -eu

name=$1

comment=$(minisign -QVm "$name" -P "RWSGOq2NVecA2UPNdBUZykf1CCb147pkmdtYxgb3Ti+JO/wCYvhbAb/U")

# Only the comment minisign prints is signed. The file can hold more text, which
# some versions ignore.
if ! echo "$comment" | tr ' \t' '\n\n' | grep -qxF "file:$name"; then
  echo "the signature of $name is for another file" >&2
  exit 1
fi
