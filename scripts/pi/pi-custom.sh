# Pi custom-provider launcher for Bash and Zsh.
pi-custom() (
    umask 077

    if [ -z "${MY_PROVIDER_BASE_URL-}" ] || [ -z "${MY_PI_PROVIDER_API_KEY-}" ]; then
        printf '%s\n' 'MY_PROVIDER_BASE_URL and MY_PI_PROVIDER_API_KEY must be set.' >&2
        return 1
    fi

    case "$MY_PROVIDER_BASE_URL" in
        http://*|https://*) ;;
        *) printf '%s\n' 'MY_PROVIDER_BASE_URL must start with http:// or https://.' >&2; return 1 ;;
    esac

    local pi_home="${HOME}/.docker_volumes/.pi"
    local pi_agent_home="$pi_home/agent"
    local package_cache="${HOME}/.docker_volumes/.package-cache"
    local models_template="${PI_MODELS_TEMPLATE-}"
    local settings_template="${PI_SETTINGS_TEMPLATE-}"
    local default_model="${MY_PI_DEFAULT_MODEL:-auto}"
    local image="${MY_PI_IMAGE:-my-pi-cli:latest}"
    local container_name

    [ -f "$models_template" ] || {
        printf '%s\n' 'PI_MODELS_TEMPLATE must point to the installed models.json template.' >&2
        return 1
    }
    [ -f "$settings_template" ] || {
        printf '%s\n' 'PI_SETTINGS_TEMPLATE must point to the installed settings.json template.' >&2
        return 1
    }
    case "$default_model" in
        ''|*[!A-Za-z0-9._:/+-]*)
            printf '%s\n' 'MY_PI_DEFAULT_MODEL contains unsupported characters.' >&2
            return 1
            ;;
    esac

    mkdir -p "$pi_agent_home" "$package_cache" || return 1

    local escaped_base_url escaped_default_model
    escaped_base_url=$(
        printf '%s' "$MY_PROVIDER_BASE_URL" |
            sed 's/\\/\\\\/g; s/"/\\"/g' |
            sed 's/[\\&|]/\\&/g'
    )
    escaped_default_model=$(
        printf '%s' "$default_model" |
            sed 's/\\/\\\\/g; s/"/\\"/g' |
            sed 's/[\\&|]/\\&/g'
    )

    sed "s|__PROVIDER_BASE_URL__|$escaped_base_url|g" \
        "$models_template" > "$pi_agent_home/models.json" || return 1
    sed "s|__PI_DEFAULT_MODEL__|$escaped_default_model|g" \
        "$settings_template" > "$pi_agent_home/settings.json" || return 1
    chmod 600 "$pi_agent_home/models.json" "$pi_agent_home/settings.json" || return 1
    container_name=$(agent_container_name pi) || return 1

    MY_PI_PROVIDER_API_KEY="$MY_PI_PROVIDER_API_KEY" \
    docker run --rm -it --init \
        --name "$container_name" \
        --user "$(id -u):$(id -g)" \
        -v "$PWD":/home/agent/workspace \
        -v "${pi_home}:/home/agent/.pi" \
        -v "${package_cache}:/home/agent/.cache" \
        -w /home/agent/workspace \
        --add-host=host.docker.internal:host-gateway \
        -e PI_CODING_AGENT_DIR="/home/agent/.pi/agent" \
        -e MY_PI_PROVIDER_API_KEY \
        "$image" \
        --offline \
        "$@"

    exit $?
)
