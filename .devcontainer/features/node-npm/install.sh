#!/bin/sh
set -e

if ! command -v apk >/dev/null 2>&1; then
  echo "git-cli: only Alpine images are supported" >&2
  exit 1
fi

apk add nodejs npm