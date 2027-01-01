# Copilot custom-provider launcher for Bash and Zsh.
copilot-custom() (
    umask 077

    if [ -z "${MY_PROVIDER_BASE_URL-}" ] || [ -z "${MY_COPILOT_PROVIDER_API_KEY-}" ]; then
        printf '%s\n' 'MY_PROVIDER_BASE_URL and MY_COPILOT_PROVIDER_API_KEY must be set.' >&2
        return 1
    fi

    case "$MY_PROVIDER_BASE_URL" in
        http://*|https://*) ;;
        *) printf '%s\n' 'MY_PROVIDER_BASE_URL must start with http:// or https://.' >&2; return 1 ;;
    esac

    local copilot_home="${HOME}/.docker_volumes/.copilot"
    local package_cache="${HOME}/.docker_volumes/.package-cache"
    local providers_template="${COPILOT_PROVIDERS_TEMPLATE-}"
    local default_model="${MY_COPILOT_DEFAULT_MODEL:-litellm/auto}"
    local providers_file="$copilot_home/ai-agent-box-providers.json"
    local image="${MY_GHC_IMAGE:-my-ghc-cli:latest}"
    local container_name
    [ -f "$providers_template" ] || {
        printf '%s\n' 'COPILOT_PROVIDERS_TEMPLATE must point to the installed providers.json catalog.' >&2
        return 1
    }

    mkdir -p "$copilot_home" "$package_cache" || return 1

    local escaped_base_url
    escaped_base_url=$(
        printf '%s' "$MY_PROVIDER_BASE_URL" |
            sed 's/\\/\\\\/g; s/"/\\"/g' |
            sed 's/[\\&|]/\\&/g'
    )
    sed "s|__PROVIDER_BASE_URL__|$escaped_base_url|g" \
        "$providers_template" > "$providers_file" || return 1
    chmod 600 "$providers_file" || return 1

    local arg use_session_model=0 has_model_override=0
    for arg in "$@"; do
        case "$arg" in
            --model|--model=*) has_model_override=1 ;;
            --resume|--resume=*|-r|-r=*|--continue) use_session_model=1 ;;
        esac
    done
    if [ "$has_model_override" -eq 0 ] && [ "$use_session_model" -eq 0 ]; then
        set -- --model "$default_model" "$@"
    fi

    container_name=$(agent_container_name copilot) || return 1

    # The provider file calls printenv so credentials stay out of providers.json and process arguments.
    MY_COPILOT_PROVIDER_API_KEY="$MY_COPILOT_PROVIDER_API_KEY" \
    docker run --rm -it --init \
        --name "$container_name" \
        --user "$(id -u):$(id -g)" \
        -v "$PWD":/home/agent/workspace \
        -v "${copilot_home}:/home/agent/.copilot" \
        -v "${package_cache}:/home/agent/.cache" \
        -w /home/agent/workspace \
        --add-host=host.docker.internal:host-gateway \
        -e COPILOT_PROVIDERS_CONFIG="/home/agent/.copilot/ai-agent-box-providers.json" \
        -e MY_COPILOT_PROVIDER_API_KEY \
        -e COPILOT_OFFLINE=true \
        "$image" \
        "$@"

    exit $?
)