# Copilot GitHub-auth function for Bash and Zsh.
copilot() (
    if [ -z "${MY_COPILOT_GITHUB_TOKEN-}" ]; then
        printf '%s\n' 'MY_COPILOT_GITHUB_TOKEN must be set.' >&2
        return 1
    fi

    local project="${PWD##*/}"
    local copilot_home="${HOME}/.docker_volumes/.copilot"
    local random_suffix
    random_suffix=$(LC_ALL=C od -An -N16 -tx1 /dev/urandom | tr -d '[:space:]')
    if [ "${#random_suffix}" -ne 32 ]; then
        printf '%s\n' 'Unable to generate a unique container name.' >&2
        return 1
    fi
    _copilot_container="copilot-${project}-$(date +%Y%m%d-%H%M%S)-${random_suffix}"

    mkdir -p "$copilot_home" || return 1

    cleanup() {
        docker rm -f "$_copilot_container" >/dev/null 2>&1 || true
    }
    trap cleanup EXIT
    trap 'exit 129' HUP
    trap 'exit 130' INT
    trap 'exit 143' TERM

    # Value comes from docker's environment so the token stays out of process arguments.
    COPILOT_GITHUB_TOKEN="$MY_COPILOT_GITHUB_TOKEN" \
    docker run --rm -it --init \
        --name "$_copilot_container" \
        --user "$(id -u):$(id -g)" \
        -v "$PWD":/home/agent/workspace \
        -v "${copilot_home}:/home/agent/.copilot" \
        -w /home/agent/workspace \
        --add-host=host.docker.internal:host-gateway \
        -e COPILOT_GITHUB_TOKEN \
        ghc:latest \
        "$@"
    exit $?
)