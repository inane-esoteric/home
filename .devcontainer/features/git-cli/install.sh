#!/bin/sh
set -e

if command -v git >/dev/null 2>&1; then
  echo "git-cli: git already installed ($(git --version)), skipping"
  exit 0
fi

if ! command -v apk >/dev/null 2>&1; then
  echo "git-cli: only Alpine images are supported" >&2
  exit 1
fi

apk add --no-cache git