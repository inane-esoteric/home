#!/usr/bin/env fish

# Bootstrap a cachyOS machine to receive configuration from ansible
#
# Usage: bootstrap-target.fish <public-key-file | public-key>
#   The runner's SSH public key, either as a file (e.g. id_ed25519.pub) or
#   as the key text itself. Quote the key text so it's a single argument:
#     bootstrap-target.fish 'ssh-ed25519 AAAA... runner@host'
#
# This does only what's needed for the runner to connect as the ansible user.
# sshd hardening is left to the playbook: run it straight after this, since
# password logins over SSH stay enabled until it does.

set -l ansible_user ansible

### Check arguments

if test (count $argv) -ne 1
    echo "Usage: "(status filename)" <public-key-file | public-key>" >&2
    exit 1
end

# The argument is either a path to a key file or the key text itself.
# If it isn't an existing file, treat it as key text and write it to a
# temporary file, so the checks and install below work the same either way.
# A mistyped path ends up here too; the key checks below then reject it.
set -l pubkey_file $argv[1]
set -l key_source $argv[1]
if not test -f $pubkey_file
    set key_source "the key text given"
    set pubkey_file (mktemp)
    # Delete the temporary file however the script exits, errors included
    function __bootstrap_cleanup --on-event fish_exit --inherit-variable pubkey_file
        rm -f $pubkey_file
    end
    printf '%s\n' $argv[1] >$pubkey_file
end

### Check the public key

# Refuse a private key. It's easy to pass id_ed25519 instead of
# id_ed25519.pub, and that would copy the runner's private key onto this
# machine as authorized_keys. Private key files contain a
# "-----BEGIN ... PRIVATE KEY-----" header; public keys never do. This is
# checked before anything changes on the machine.
if grep -q 'PRIVATE KEY' $pubkey_file
    echo "$key_source is a private key. Pass the public key (.pub) instead." >&2
    exit 1
end

# Full upgrade rather than -Sy alone, which risks a partial upgrade
echo "Installing packages..."
sudo pacman -Syu --needed openssh python sudo
or exit $status

# Check the file really is an SSH public key in authorized_keys format.
# ssh-keygen -l prints each key's fingerprint, and fails on an empty file or
# anything it can't parse (a wrong file, a key mangled by copy and paste).
# It comes from openssh, so this runs after the package install, but still
# before sshd is enabled or any user or key is set up.
# The private key check above is still needed: ssh-keygen -l also accepts
# private keys.
echo "Checking public key..."
if not ssh-keygen -l -f $pubkey_file
    echo "$key_source is not a valid SSH public key or key file." >&2
    exit 1
end

echo "Enabling sshd..."
sudo systemctl enable --now sshd
or exit $status

# CachyOS ships ufw enabled and dropping incoming traffic
if command -q ufw
    echo "Allowing SSH through ufw..."
    sudo ufw allow ssh
    or exit $status
end

# Ansible sends sh-syntax commands, so this user must not have fish as its shell
if not id -u $ansible_user >/dev/null 2>&1
    echo "Creating $ansible_user user..."
    sudo useradd --create-home --shell /bin/bash $ansible_user
    or exit $status
end

echo "Installing SSH key for $ansible_user..."
set -l ssh_dir /home/$ansible_user/.ssh
sudo install -d -m 700 -o $ansible_user -g $ansible_user $ssh_dir
or exit $status
sudo install -m 600 -o $ansible_user -g $ansible_user $pubkey_file $ssh_dir/authorized_keys
or exit $status

echo "Granting $ansible_user passwordless sudo..."
set -l sudoers_tmp (mktemp)
echo "$ansible_user ALL=(ALL) NOPASSWD: ALL" >$sudoers_tmp
sudo visudo -cf $sudoers_tmp
and sudo install -m 440 -o root -g root $sudoers_tmp /etc/sudoers.d/$ansible_user
set -l rc $status
rm -f $sudoers_tmp
test $rc -eq 0
or exit $rc

# The runner's private key, as set by private_key_file in ansible.cfg.
# Plain `ssh` doesn't read ansible.cfg, so the test command passes it with -i.
set -l runner_key '~/.ssh/ansible_ed25519'
echo "Done. Test from the runner with: ssh -i $runner_key $ansible_user@"(uname -n)
echo "!!! Run the playbook IMMEDIATELY to harden sshd !!!"