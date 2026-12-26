# pi-dev

Installs the [pi](https://github.com/earendil-works/pi-coding-agent) coding agent in the dev container.

## Persistent data volume

| | |
|---|---|
| Volume name | `pi-agent-data` |
| Mount point | `/home/developer/.pi` |
| Defined in | `.devcontainer/devcontainer.json` (`mounts`) |

pi stores its state in `~/.pi/agent`:

- `auth.json`: provider logins (e.g. Anthropic)
- `sessions/`: conversation history
- `settings.json`: user settings

The container filesystem is discarded on rebuild, so this directory lives in a
named Docker volume. That way logins and history survive rebuilds.
`base.dockerfile` pre-creates `~/.pi` owned by `developer`, so a new
volume gets the right ownership.

## Managing the volume (run on the host)

```sh
docker volume ls --filter name=pi-agent-data      # check it exists
docker volume inspect pi-agent-data               # show details / host path

# Back up
docker run --rm -v pi-agent-data:/data -v "$PWD":/backup alpine \
  tar czf /backup/pi-agent-data.tgz -C /data .

# Restore
docker run --rm -v pi-agent-data:/data -v "$PWD":/backup alpine \
  tar xzf /backup/pi-agent-data.tgz -C /data

# Reset (logs out and deletes history; stop the container first)
docker volume rm pi-agent-data
```

> `auth.json` contains credentials. Keep backups private.
