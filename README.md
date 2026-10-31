# AI Agent Box

## Why Sandbox Isolation Matters

Running AI agents in isolation is critical for security and stability. Agents have broad capabilities — they can execute code, modify files, and make API calls — which makes them a significant security risk if run directly on your host system:

- **Containment**: Containers limit direct host filesystem access, but an agent can read and modify mounted files, use credentials passed to it, and reach accessible network services
- **Access Control**: Mount only the files the agent needs and restrict network access where appropriate
- **Reliability**: Containers provide process isolation, but resource exhaustion is still possible without explicit Docker CPU, memory, and process limits
- **Auditability**: Each agent session runs in a separate container; retaining activity logs requires additional configuration

## Project Goals

AI Agent Box provides a **lightweight, secure setup** for running AI agent CLIs safely from your terminal. Rather than installing agents globally or running them with full system access, this project uses Docker containers with minimal overhead:

- **Least privilege by default**: Agents run as unprivileged users in containers, with access limited to what you mount and pass in
- **Lightweight**: Multi-stage builds keep images lean; minimal dependencies ensure fast startup
- **Convenient**: Mount only what you need; persist settings and history across sessions; run parallel sessions side by side
- **Terminal-native**: Simple shell functions wrap Docker invocations, making agent CLIs feel like native commands

We provide a transparent pipeline for building Docker images. Each image uses `/home/agent/workspace` as its working directory and sets the CLI as its entrypoint, so the container runs the agent directly.

Bash and Zsh shell functions abstract away Docker lifecycle management, giving you a classical terminal experience without the container orchestration overhead.

## Build

Run from this directory:

```sh
docker build --target ghc-cli -t ghc:latest -f docker/Dockerfile .
docker build --target claude-cli -t claude:latest -f docker/Dockerfile .
docker build --target agy-cli -t agy:latest -f docker/Dockerfile .
```

### Build policy

The Dockerfile intentionally installs the latest vendor release when the installer step runs. Docker may reuse a cached layer on subsequent builds, leaving the previously installed version in place. To fetch current releases, rebuild the desired target with `--no-cache` (and `--pull` to refresh the base image), for example:

```sh
docker build --no-cache --pull --target ghc-cli -t ghc:latest -f docker/Dockerfile .
```

The CLI vendors do not all provide packages through Ubuntu's native package repositories, so the Dockerfile uses their official installation scripts rather than pinning a version or using a single package manager.

Those scripts execute during `docker build` in the Docker build environment, not in your interactive host shell. Building still requires trusting the vendor installer and the Docker daemon, so run builds deliberately and rebuild only from this repository.

## Verify

```sh
docker run --rm -it ghc:latest
docker run --rm -it claude:latest
docker run --rm -it agy:latest
```

## How to use

Mount only the directory the agent needs.

### Copilot CLI shell functions

The installer adds two functions:

- `copilot-custom` runs Copilot CLI against an OpenAI-compatible endpoint and lets you pick a model.
- `copilot` runs Copilot CLI with GitHub authentication.

Add the following variables to your shell profile (`~/.zshrc` or `~/.bashrc`) before installing the functions:

```sh
export MY_COPILOT_PROVIDER_BASE_URL="<OpenAI-compatible endpoint URL>"
export MY_COPILOT_PROVIDER_API_KEY="<provider API key>"
export MY_COPILOT_GITHUB_TOKEN="<GitHub Copilot token>"
```

The selectable models live in [scripts/copilot-models.sh](scripts/copilot-models.sh). Edit `COPILOT_CUSTOM_MODELS` before installing to add or remove models. Each entry uses `model_name:max_prompt_tokens:max_output_tokens`.

Run the installer from the repository root:

```sh
./install.sh
```

It detects your configured shell from `$SHELL`, supports Bash and Zsh only, and installs `copilot-custom` and `copilot` into the corresponding shell configuration file between `# AI Agent Box Copilot functions` markers. Rerunning it replaces that block with the current scripts and model list, so run it again after pulling updates or editing models. Before writing, it saves the previous profile as `<profile>.ai-agent-box.bak`. It refuses to install if either function is defined elsewhere in the profile, and reminds you about any required variable that isn't set yet.

Restart your shell, or source the printed configuration file, after a successful install.

### Host services

Both Copilot functions add `host.docker.internal` to the container so an agent can reach services running on the host, such as local MCP servers or an OpenAI-compatible provider. This host access is intentional, but provides reduced isolation: an agent can make network requests to host services reachable through that address.

To remove the explicit host-gateway mapping, remove this line from the installed `copilot-custom` and `copilot` functions in your shell profile:

```sh
--add-host=host.docker.internal:host-gateway \
```

Removing the mapping does not block host access: Docker Desktop may provide the hostname automatically, and the host may be reachable through other addresses. Use suitable Docker network restrictions and host firewall rules when host access must be blocked.

### Copy/paste in macOS Terminal.app

Copilot's TUI captures the mouse for its own text selection, which stops Terminal.app's normal click-drag copy from working. Hold **Fn** while dragging to select text (bypasses the app's mouse capture), then `Cmd+C`/`Cmd+V` as usual. (iTerm2 and other terminals with OSC 52 support aren't affected.)

## Persistence

The container is ephemeral (`--rm`); the bind mount `${HOME}/.docker_volumes/.copilot` persists `~/.copilot` (settings, auth, session history) on the host. On macOS it is visible in Finder and included in Time Machine.

The `mkdir -p` creates the directory on first use. Both functions run the container as your host UID/GID, so the mounted directory is writable by your user. Because every container mounts the same directory, all sessions are visible and resumable (`/resume`) from any of them, and you authenticate only once.

If you use a named volume instead, check that it is writable by the UID/GID passed with `--user`; named volumes may also need permission setup. Prefer isolated histories per project? Use `-v "copilot-${project}:/home/agent/.copilot"` instead.

## License

This project is licensed under the [MIT License](LICENSE).

## Running parallel sessions

Each `docker run` starts a separate container, so parallel sessions can run independently within the isolation limits described above. Container names include the project, start time, and a random suffix, for example `copilot-myrepo-20261031-153012-0123456789abcdef0123456789abcdef`. List active sessions with `docker ps --filter name=copilot-`. Keep in mind:

- **Don't share one working directory across sessions** — two agents editing the same files will conflict. Use `git worktree add ../feature-x` to give each session its own checkout.
- **Shared session store** — all sessions live in one SQLite database inside the shared `~/.docker_volumes/.copilot`. SQLite handles concurrent writers via locking, but if you want strict isolation (or to avoid lock contention), switch to a per-project volume as described under Persistence.
- **Resources** — all containers share Docker Desktop's CPU/RAM allocation; raise the limits in settings if you run many sessions.
