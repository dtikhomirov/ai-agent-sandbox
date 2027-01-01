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

We provide a transparent pipeline for building Docker images. Every agent target inherits from the same `ubuntu:26.04` `my-agent-runtime` stage. That shared base includes CA certificates, curl, Git, jq, Node.js 22, npm, OpenSSH, Python, pip, `uv`, `fd`, `ripgrep`, unzip, wget, and zip. Project-specific Python packages are not baked into the images. Each project creates its own `.venv` on demand with `uv`, while the launchers share downloaded package artifacts through a persistent cache. Node.js and npm come directly from the Ubuntu 26.04 packages, avoiding a duplicate Node.js installation. Each image uses `/home/agent/workspace` as its working directory and sets the CLI as its entrypoint, so the container runs the agent directly.

The launchers mount the host directory `${HOME}/.docker_volumes/.package-cache` at `/home/agent/.cache`. `UV_CACHE_DIR` points to `/home/agent/.cache/uv`, so uv automatically reuses compatible downloaded artifacts across Copilot, Claude, Pi, containers, and projects. `PIP_CACHE_DIR` similarly points to `/home/agent/.cache/pip`. The cache is not a Python environment and cannot make packages importable by itself: every project still needs an isolated `.venv` containing its installed dependencies.

Bash and Zsh shell functions abstract away Docker lifecycle management, giving you a classical terminal experience without the container orchestration overhead.

## Build

Run from this directory:

```sh
./scripts/build-images.sh
```

The build script first creates the stable shared-runtime tag `my-agent-runtime:26.04`. It then pulls the latest Ubuntu base digest, refreshes Copilot, Claude, and Pi, and tags each agent image as both `latest` and `YYYY-MM-DD`. The launchers use the `latest` tags by default, so they automatically use the most recently validated local build without script changes.

The `latest` and `YYYY-MM-DD` tags produced during one run normally reference the same image ID and do not consume disk space twice. A previous dated tag retains its old image after a later rebuild; remove old dated tags when rollback history is no longer needed.

To build an individual image, use the matching stage and repository name:

```sh
docker build --target my-agent-runtime -t my-agent-runtime:26.04 -f docker/Dockerfile .
docker build --target my-ghc-cli -t my-ghc-cli:latest -f docker/Dockerfile .
docker build --target my-claude-cli -t my-claude-cli:latest -f docker/Dockerfile .
docker build --target my-pi-cli -t my-pi-cli:latest -f docker/Dockerfile .
```

The Pi image includes `fd` and `ripgrep` so offline mode does not attempt to download them during startup.

### Build policy

The Dockerfile intentionally installs the latest vendor release through npm. Run `./scripts/build-images.sh` to rebuild all agent layers. It passes a fresh `AGENT_REFRESH_DATE` build argument to invalidate only the final CLI installation layers and uses `--pull` for the base image. Shared runtime layers can therefore remain cached. Each CLI install uses an isolated `/tmp/npm-cache`; the script removes that cache in the same `RUN` layer so npm downloads are not retained in the final image.

Set `AI_AGENT_BOX_DATE_TAG` to override the `YYYY-MM-DD` tag when a different date label is needed.

The CLI vendors do not all provide packages through Ubuntu's native package repositories, so the Dockerfile installs their official npm packages. Pi is installed with `--ignore-scripts`; the other packages are installed without an install-script override.

These package installations execute during `docker build`, not in the interactive host shell. Building still requires trusting the npm packages and the Docker daemon, so run builds deliberately and rebuild only from this repository. Unlike Pi's official managed installer, npm does not pin Pi's transitive dependency versions.

## Verify

```sh
docker run --rm -it my-ghc-cli:latest
docker run --rm -it my-claude-cli:latest
docker run --rm -it my-pi-cli:latest --version
```

## How to use

Mount only the directory the agent needs.

### Python project dependencies and shared cache

Agents should use `uv` for Python dependencies rather than expecting `pytest`, `ruff`, `fastapi`, `markitdown`, or Microsoft Agent Framework to be globally installed.

For a new Python project:

```sh
uv init
uv add pytest ruff
uv sync
uv run pytest
uv run ruff check .
```

For an existing uv project with `pyproject.toml` and `uv.lock`:

```sh
uv sync
```

For an existing requirements-based project, create the project environment and install from the requirements file:

```sh
uv venv
uv pip install -r requirements.txt
uv run --no-sync python <entrypoint.py>
```

`uv init` creates project metadata and does not create a shared environment. `uv sync` creates or updates the project-local `.venv`, resolves the project's declared dependencies, installs them, and removes packages no longer required by that project. `uv run pytest` and `uv run ruff check .` execute the project-installed tools.

Add optional or development dependencies through the project definition, for example:

```sh
uv add --dev pytest ruff
uv add "markitdown[all]" fastapi
uv add --prerelease allow agent-framework
```

Dependency declarations and `uv.lock` should be committed; `.venv` should be ignored. On every agent run, the expected workflow is:

1. Use the mounted project as the working directory.
2. Run `uv sync` when `pyproject.toml` and `uv.lock` exist.
3. Run tools through `uv run`, such as `uv run pytest`.
4. Use `uv init` only when the directory is genuinely a new Python project and has no project metadata yet.
5. Do not install project packages into system Python.

The persistent host cache reduces repeated downloads and installation time, but it is not an image-independent offline repository. Reuse requires compatible Python versions, platform/architecture, package versions, extras, index, and dependency metadata. Each project owns its `.venv`; separate agents and projects never share installed environments. Because the project directory is bind-mounted, `.venv` created inside the container is stored in the host project unless the project or uv configuration places it elsewhere. A container-created environment may not be portable to another operating system, so recreate it with `uv sync` if the project is later used directly on the host.

### Configure local provider catalogs

The tracked `*.example.json` files contain generic schemas and placeholder model IDs. They do not contain the project's real endpoint or model inventory. Create private local copies before running the installer:

```sh
cp config/copilot/providers.example.json config/copilot/providers.json
cp config/pi/models.example.json config/pi/models.json
cp config/pi/settings.example.json config/pi/settings.json
```

Edit the copied files as needed:

- [config/copilot/providers.example.json](config/copilot/providers.example.json) is the schema for Copilot providers, model IDs, token limits, vision, and supported reasoning efforts.
- [config/pi/models.example.json](config/pi/models.example.json) is the schema for Pi providers, model IDs, modalities, context sizes, and thinking-level translations.
- [config/pi/settings.example.json](config/pi/settings.example.json) selects Pi's default provider and model.

Keep the `__PROVIDER_BASE_URL__` and `__PI_DEFAULT_MODEL__` placeholders in the local files. The launchers replace them at runtime from `MY_PROVIDER_BASE_URL` and `MY_PI_DEFAULT_MODEL`. Keep credentials in environment variables; do not put real API keys in JSON.

The local `providers.json`, `models.json`, and `settings.json` files are excluded by [.gitignore](.gitignore) and the whole configuration directory is excluded from the Docker build context by [.dockerignore](.dockerignore). This lets the repository expose a usable public schema without publishing private model names, capabilities, limits, or endpoint-specific behavior.

When Copilot and Pi should expose the same endpoint models, keep their local model IDs and capabilities aligned. After changing a local catalog, rerun `./install.sh` to refresh the absolute template paths and installed shell functions.

### Agent CLI shell functions

The installer adds four functions:

- `copilot-custom` runs Copilot CLI against an OpenAI-compatible endpoint and loads its model catalog.
- `copilot` runs Copilot CLI with GitHub authentication.
- `pi-custom` runs Pi against an OpenAI-compatible endpoint and loads the Pi model catalog.
- `claude` runs Claude Code in the shared Ubuntu container. It uses persisted login by default, or `MY_CLAUDE_PROVIDER_API_KEY` with `MY_PROVIDER_BASE_URL` for a compatible endpoint.

Add the following variables to your shell profile (`~/.zshrc` or `~/.bashrc`) before installing the functions:

```sh
export MY_PROVIDER_BASE_URL="<OpenAI-compatible endpoint URL>"
export MY_COPILOT_PROVIDER_API_KEY="<Copilot provider API key>"
export MY_PI_PROVIDER_API_KEY="<Pi provider API key>"
export MY_CLAUDE_PROVIDER_API_KEY="<Claude provider API key>" # When using the custom endpoint
export MY_COPILOT_DEFAULT_MODEL="litellm/auto" # Optional; this is the default
export MY_PI_DEFAULT_MODEL="auto"               # Optional; this is the default
export MY_COPILOT_GITHUB_TOKEN="<GitHub Copilot token>"
export MY_GHC_IMAGE="my-ghc-cli:latest"          # Optional; this is the default
export MY_CLAUDE_IMAGE="my-claude-cli:latest"    # Optional; this is the default
export MY_PI_IMAGE="my-pi-cli:latest"            # Optional; this is the default
```

To run an older dated build, override the corresponding image variable temporarily, for example:

```sh
MY_GHC_IMAGE="my-ghc-cli:2027-01-01" copilot-custom
```

The shared endpoint moved from `MY_COPILOT_PROVIDER_BASE_URL` to `MY_PROVIDER_BASE_URL`. Update your shell profile and any scripts before installing this version. This one base URL is shared by custom launchers, while each agent gets a separate API-key variable.

For Zsh, add the exports to `~/.zshrc`. For Bash, add them to `~/.bashrc`, then reload the profile:

```sh
source ~/.zshrc   # Zsh
# source ~/.bashrc # Bash
```

Do not set `MY_PROVIDER_BASE_URL` from the repository. It belongs in your local shell profile because it may contain a private endpoint address.

Agent configuration is grouped by client under [config/copilot/](config/copilot), [config/pi/](config/pi), and [config/claude/](config/claude). The tracked Copilot schema is [config/copilot/providers.example.json](config/copilot/providers.example.json). The installer uses the private, ignored `config/copilot/providers.json` local copy. `copilot-custom` expands `__PROVIDER_BASE_URL__` and writes the resulting private runtime catalog to `~/.docker_volumes/.copilot/ai-agent-box-providers.json`.

Pi's tracked schemas are [config/pi/models.example.json](config/pi/models.example.json) and [config/pi/settings.example.json](config/pi/settings.example.json). The installer uses the private local `models.json` and `settings.json` copies. The launcher expands the endpoint URL and writes the resulting files under `~/.docker_volumes/.pi/agent`. `pi-custom` defaults to `auto`; override it with `MY_PI_DEFAULT_MODEL`. It starts Pi with `--offline`, which disables startup network operations but still permits requests to the configured custom endpoint. Each local model entry can declare input modality, token limits, reasoning support, and `thinkingLevelMap`.

Shell launchers are grouped separately under [scripts/copilot/](scripts/copilot) and [scripts/pi/](scripts/pi), keeping executable logic separate from declarative files under [config/](config).

The Copilot provider uses `apiKeyCommand` to retrieve `MY_COPILOT_PROVIDER_API_KEY` for each request. Pi resolves `$MY_PI_PROVIDER_API_KEY` from its process environment. Neither the examples nor the local catalogs should contain credentials.

Run the installer from the repository root:

```sh
./install.sh
```

It detects your configured shell from `$SHELL`, supports Bash and Zsh only, and builds the complete profile update in a temporary file before modifying the existing shell profile. It installs `copilot-custom`, `copilot`, `pi-custom`, and `claude` between `# AI Agent Box Copilot functions` markers and stores the Copilot and Pi template paths. Rerunning it replaces that managed block; existing functions with the same names outside the block remain in the file but are superseded by the later managed definitions. Unrelated profile content is preserved. Before writing, it saves the previous profile as `<profile>.ai-agent-box.bak` and reminds you about required variables that are not set.

Restart your shell, or source the printed configuration file, after a successful install.

Run the custom provider session with:

```sh
copilot-custom
```

New custom-provider sessions use `litellm/auto` by default. Set `MY_COPILOT_DEFAULT_MODEL` to another provider-qualified catalog ID to change it. Explicit `--model` arguments take precedence, and resumed sessions keep the model stored in the session.

Sessions created by the old environment-variable launcher saved bare model IDs. When resuming one for the first time after this migration, select its provider-qualified replacement explicitly:

```sh
copilot-custom --resume <session-id> --model litellm/your-model-id
```

Resume custom-provider sessions with `copilot-custom`, not `copilot`. The latter only configures GitHub authentication and does not load the private provider catalog or provider credential.

Choose a model through Copilot's native model picker:

```text
/model
```

Or select a provider-qualified model directly:

```sh
copilot-custom --model litellm/your-model-id
```

The model can be changed during the session with `/model`; the conversation history is preserved. Use the model picker's left/right arrow keys to select reasoning effort. Supported effort levels are encoded per model in the local `config/copilot/providers.json`, following the tracked [example](config/copilot/providers.example.json). Models without a `reasoning_effort` list use Copilot's model-specific defaults. Copilot sends the selected standard value in `reasoning_effort`; the capability list validates what the picker offers but does not translate provider-specific aliases. If a provider uses a different value for disabling reasoning, normalize it proxy-side or omit the incompatible option. Only models with `vision: true` receive images or screenshots.

To use multiple models in one session, assign a provider-qualified model to a custom agent and delegate focused work to that agent. This runs the subagent on its own model while the parent session keeps its selected model.

Run Pi with the same endpoint and model catalog:

```sh
pi-custom
```

Select models with Pi's `/model` command. Select thinking with `/thinking`; Pi uses each model's `thinkingLevelMap` to translate UI levels to endpoint values. Explicit startup selection also works:

```sh
pi-custom --provider litellm --model your-model-id
```

Pi uses `~/.docker_volumes/.pi` for state, separate from Copilot and GitHub authentication.

### Host services

All three custom container launchers add `host.docker.internal` so an agent can reach services running on the host, such as local MCP servers or an OpenAI-compatible provider. This host access is intentional, but provides reduced isolation: an agent can make network requests to host services reachable through that address.

To remove the explicit host-gateway mapping, remove this line from the installed functions in your shell profile:

```sh
--add-host=host.docker.internal:host-gateway \
```

Removing the mapping does not block host access: Docker Desktop may provide the hostname automatically, and the host may be reachable through other addresses. Use suitable Docker network restrictions and host firewall rules when host access must be blocked.

### Copy/paste in macOS Terminal.app

Copilot's TUI captures the mouse for its own text selection, which stops Terminal.app's normal click-drag copy from working. Hold **Fn** while dragging to select text (bypasses the app's mouse capture), then `Cmd+C`/`Cmd+V` as usual. (iTerm2 and other terminals with OSC 52 support aren't affected.)

## Persistence

The Copilot containers are ephemeral (`--rm`); the bind mount `${HOME}/.docker_volumes/.copilot` persists `~/.copilot` (settings, auth, session history) on the host. Pi mounts `${HOME}/.docker_volumes/.pi` as `~/.pi`, and Claude mounts `${HOME}/.docker_volumes/.claude` as `~/.claude`, so each client's settings and sessions remain separate. All launchers also mount the shared `${HOME}/.docker_volumes/.package-cache` directory for pip and uv package reuse. The cache contains downloaded artifacts, not installed environments; installed Python dependencies remain in each project's `.venv`. On macOS these folders are visible in Finder and included in Time Machine.

The launchers create their state directories on first use and run containers as your host UID/GID. Copilot containers share one Copilot session store, while Pi uses an independent store. Resume GitHub-authenticated sessions with `copilot`; resume custom-provider sessions with `copilot-custom` because it recreates and loads the private provider catalog. GitHub authentication is stored in the Copilot directory and only needs to be completed once.

If you use a named volume instead, check that it is writable by the UID/GID passed with `--user`; named volumes may also need permission setup. Prefer isolated histories per project? Use `-v "copilot-${project}:/home/agent/.copilot"` instead.

## License

This project is licensed under the [MIT License](LICENSE).

## Running parallel sessions

Each `docker run` starts a separate container, so parallel sessions can run independently within the isolation limits described above. Runtime containers use deterministic names:

```text
<agent>_<sanitized-working-folder>_<YYYYmmdd_HHMMSS_mmm>
```

For example:

```text
copilot_ai-agent-sandbox_20270101_170522_314
pi_my-project_20270101_170801_027
```

The agent prefix is `copilot`, `pi`, or `claude`. Names are not assigned to Docker build intermediates such as the random `exciting_murdock` entry shown by `docker ps -a`—those are managed by the Docker builder. Using BuildKit/modern Docker tooling avoids retaining many legacy build intermediates.

Keep in mind:

- **Don't share one working directory across sessions** — two agents editing the same files will conflict. Use `git worktree add ../feature-x` to give each session its own checkout.
- **Separate session stores** — `copilot` and `copilot-custom` share session directories and the `session-store.db` index inside `~/.docker_volumes/.copilot`. Pi uses its independent `~/.docker_volumes/.pi` store, while Claude uses `~/.docker_volumes/.claude`. If you want strict Copilot isolation or avoid contention between processes, switch to a per-project volume as described under Persistence.
- **Resources** — all containers share Docker Desktop's CPU/RAM allocation; raise the limits in settings if you run many sessions.
