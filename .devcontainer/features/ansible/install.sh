#!/bin/sh
set -e

if command -v ansible-playbook >/dev/null 2>&1; then
  echo "ansible: ansible already installed, skipping"
  exit 0
fi

if ! command -v apk >/dev/null 2>&1; then
  echo "ansible: only Alpine images are supported" >&2
  exit 1
fi

# The full package, not ansible-core: it includes the community.general and
# ansible.posix collections the playbooks use.
apk add --no-cache ansible openssh-client
