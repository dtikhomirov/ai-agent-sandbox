# Copilot GitHub-auth function for Bash and Zsh.
copilot() (
    if [ -z "${MY_COPILOT_GITHUB_TOKEN-}" ]; then
        printf '%s\n' 'MY_COPILOT_GITHUB_TOKEN must be set.' >&2
        return 1
    fi

    local copilot_home="${HOME}/.docker_volumes/.copilot"
    local package_cache="${HOME}/.docker_volumes/.package-cache"
    local image="${MY_GHC_IMAGE:-my-ghc-cli:latest}"
    local container_name
    mkdir -p "$copilot_home" "$package_cache" || return 1
    container_name=$(agent_container_name copilot) || return 1

    # Value comes from docker's environment so the token stays out of process arguments.
    COPILOT_GITHUB_TOKEN="$MY_COPILOT_GITHUB_TOKEN" \
    docker run --rm -it --init \
        --name "$container_name" \
        --user "$(id -u):$(id -g)" \
        -v "$PWD":/home/agent/workspace \
        -v "${copilot_home}:/home/agent/.copilot" \
        -v "${package_cache}:/home/agent/.cache" \
        -w /home/agent/workspace \
        --add-host=host.docker.internal:host-gateway \
        -e COPILOT_GITHUB_TOKEN \
        "$image" \
        "$@"
    exit $?
)