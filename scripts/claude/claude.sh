# Claude coding-agent launcher for Bash and Zsh.
claude() (
    local claude_home="${HOME}/.docker_volumes/.claude"
    local package_cache="${HOME}/.docker_volumes/.package-cache"
    local image="${MY_CLAUDE_IMAGE:-my-claude-cli:latest}"
    local container_name

    mkdir -p "$claude_home" "$package_cache" || return 1
    container_name=$(agent_container_name claude) || return 1

    if [ -n "${MY_CLAUDE_PROVIDER_API_KEY-}" ]; then
        docker run --rm -it --init \
            --name "$container_name" \
            --user "$(id -u):$(id -g)" \
            -v "$PWD":/home/agent/workspace \
            -v "${claude_home}:/home/agent/.claude" \
            -v "${package_cache}:/home/agent/.cache" \
            -w /home/agent/workspace \
            --add-host=host.docker.internal:host-gateway \
            -e "ANTHROPIC_API_KEY=$MY_CLAUDE_PROVIDER_API_KEY" \
            -e "ANTHROPIC_BASE_URL=${MY_PROVIDER_BASE_URL-}" \
            "$image" \
            "$@"
    else
        docker run --rm -it --init \
            --name "$container_name" \
            --user "$(id -u):$(id -g)" \
            -v "$PWD":/home/agent/workspace \
            -v "${claude_home}:/home/agent/.claude" \
            -v "${package_cache}:/home/agent/.cache" \
            -w /home/agent/workspace \
            --add-host=host.docker.internal:host-gateway \
            "$image" \
            "$@"
    fi

    exit $?
)
