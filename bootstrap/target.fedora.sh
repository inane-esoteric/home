#!/usr/bin/env bash
 
# Bootstrap a Fedora Server machine to receive configuration from ansible
#
# Usage: bootstrap-target-fedora.sh <public-key-file | public-key>
#   The runner's SSH public key, either as a file (e.g. id_ed25519.pub) or
#   as the key text itself. Quote the key text so it's a single argument:
#     bootstrap-target-fedora.sh 'ssh-ed25519 AAAA... runner@host'
#
# This does only what's needed for the runner to connect as the ansible user.
# sshd hardening is left to the playbook: run it straight after this, since
# password logins over SSH stay enabled until it does.
#
# Written in bash rather than fish because Fedora Server doesn't ship fish,
# and this has to run on a fresh install.
 
set -euo pipefail
 
ansible_user=ansible
 
### Check arguments
 
if [[ $# -ne 1 ]]; then
    echo "Usage: $(basename "$0") <public-key-file | public-key>" >&2
    exit 1
fi
 
# Temporary files to delete however the script exits, errors included
tmp_files=()
cleanup() { rm -f "${tmp_files[@]}"; }
trap cleanup EXIT
 
# The argument is either a path to a key file or the key text itself.
# If it isn't an existing file, treat it as key text and write it to a
# temporary file, so the checks and install below work the same either way.
# A mistyped path ends up here too; the key checks below then reject it.
pubkey_file=$1
key_source=$1
if [[ ! -f $pubkey_file ]]; then
    key_source="the key text given"
    pubkey_file=$(mktemp)
    tmp_files+=("$pubkey_file")
    printf '%s\n' "$1" >"$pubkey_file"
fi
 
### Check the public key
 
# Refuse a private key. It's easy to pass id_ed25519 instead of
# id_ed25519.pub, and that would copy the runner's private key onto this
# machine as authorized_keys. Private key files contain a
# "-----BEGIN ... PRIVATE KEY-----" header; public keys never do. This is
# checked before anything changes on the machine.
if grep -q 'PRIVATE KEY' "$pubkey_file"; then
    echo "$key_source is a private key. Pass the public key (.pub) instead." >&2
    exit 1
fi
 
# Unlike Arch, installing without a full upgrade is safe on Fedora.
# python3-libdnf5 is what ansible's dnf5 module needs (Fedora 41+ uses dnf5);
# python3-libselinux lets ansible's file modules handle SELinux contexts.
echo "Installing packages..."
sudo dnf install -y openssh-server python3 python3-libdnf5 python3-libselinux sudo
 
# Check the file really is an SSH public key in authorized_keys format.
# ssh-keygen -l prints each key's fingerprint, and fails on an empty file or
# anything it can't parse (a wrong file, a key mangled by copy and paste).
# The private key check above is still needed: ssh-keygen -l also accepts
# private keys.
echo "Checking public key..."
if ! ssh-keygen -l -f "$pubkey_file"; then
    echo "$key_source is not a valid SSH public key or key file." >&2
    exit 1
fi
 
echo "Enabling sshd..."
sudo systemctl enable --now sshd
 
# Fedora Server runs firewalld and normally allows SSH already; this makes
# sure, both now and after a reboot. Skipped if firewalld isn't running.
if command -v firewall-cmd >/dev/null && systemctl is-active --quiet firewalld; then
    echo "Allowing SSH through firewalld..."
    sudo firewall-cmd --add-service=ssh >/dev/null
    sudo firewall-cmd --permanent --add-service=ssh >/dev/null
fi
 
# Ansible sends sh-syntax commands, so this user needs a POSIX shell
if ! id -u "$ansible_user" >/dev/null 2>&1; then
    echo "Creating $ansible_user user..."
    sudo useradd --create-home --shell /bin/bash "$ansible_user"
fi
 
echo "Installing SSH key for $ansible_user..."
ssh_dir=/home/$ansible_user/.ssh
sudo install -d -m 700 -o "$ansible_user" -g "$ansible_user" "$ssh_dir"
sudo install -m 600 -o "$ansible_user" -g "$ansible_user" "$pubkey_file" "$ssh_dir/authorized_keys"
 
echo "Granting $ansible_user passwordless sudo..."
sudoers_tmp=$(mktemp)
tmp_files+=("$sudoers_tmp")
echo "$ansible_user ALL=(ALL) NOPASSWD: ALL" >"$sudoers_tmp"
sudo visudo -cf "$sudoers_tmp"
sudo install -m 440 -o root -g root "$sudoers_tmp" "/etc/sudoers.d/$ansible_user"
 
# SELinux is enforcing on Fedora. sshd refuses an authorized_keys file
# without the ssh_home_t label, and key logins then fail with no obvious
# error, so reset both new paths to their policy defaults.
if command -v restorecon >/dev/null; then
    echo "Restoring SELinux contexts..."
    sudo restorecon -R "$ssh_dir" "/etc/sudoers.d/$ansible_user"
fi
 
# The runner's private key, as set by private_key_file in ansible.cfg.
# Plain `ssh` doesn't read ansible.cfg, so the test command passes it with -i.
runner_key='~/.ssh/ansible_ed25519'
echo "Done. Test from the runner with: ssh -i $runner_key $ansible_user@$(uname -n)"
echo "!!! Run the playbook IMMEDIATELY to harden sshd !!!"
 