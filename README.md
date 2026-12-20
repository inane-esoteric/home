# home
Automation for home network configuration


# Notes:

Before the first run to a bootstrapped host run:
`ssh-keygen -lf /etc/ssh/ssh_host_ed25519_key.pub`

Note the finger print

Run:
`ssh -i ~/.ssh/ansible_ed25519 ansible@<that-address>`

And accept the fingerprint (if it matches)