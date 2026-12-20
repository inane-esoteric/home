#!/usr/bin/env fish

# Bootstrap a cachyOS machine to run ansible

set -l script_dir (path dirname (path resolve (status filename)))
set -l repo_dir (path normalize $script_dir/../)

# The SSH key must belong to your own user, so the script uses sudo
# only where it needs it.
if fish_is_root_user
    echo "Run this script as your normal user, not root or with sudo" >&2
    exit 1
end

echo "Installing packages..."
sudo pacman -S --needed ansible ansible-lint git openssh python python-bcrypt
or exit $status

echo "Installing Ansible collections..."
ansible-galaxy collection install -r $repo_dir/requirements.yml -p $repo_dir/collections
or exit $status

# Ed25519 key for Ansible, encrypted on disk with a passphrase.
# ssh-keygen prompts for the passphrase so it never appears in the
# process list or shell history. -a 100 slows down passphrase guessing.
# play.fish unlocks it into a short-lived ssh-agent for each playbook run.
echo "Generating SSH key..."
set -l key_algo ed25519
set -l key_file ~/.ssh/ansible_$key_algo
if test -e $key_file
    echo "SSH key already exists at $key_file, skipping"
else
    mkdir -p ~/.ssh
    and chmod 700 ~/.ssh
    and ssh-keygen -t $key_algo -a 100 -f $key_file -C "$USER@$hostname ansible"
    or exit $status
end

# Print the public key so it can be copied to the managed hosts.
# Read from the .pub file: deriving it from the private key would ask
# for the passphrase again.
if not test -f $key_file.pub
    echo "Public key not found at $key_file.pub" >&2
    exit 1
end
echo
echo "Public key ($key_file.pub):"
cat $key_file.pub
