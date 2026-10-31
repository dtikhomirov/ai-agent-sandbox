# Copilot custom-provider function for Bash and Zsh.
# Source after copilot-models.sh so COPILOT_CUSTOM_MODELS is available.
copilot-custom() (
    if [ -z "${MY_COPILOT_PROVIDER_BASE_URL-}" ] || [ -z "${MY_COPILOT_PROVIDER_API_KEY-}" ]; then
        printf '%s\n' 'MY_COPILOT_PROVIDER_BASE_URL and MY_COPILOT_PROVIDER_API_KEY must be set.' >&2
        return 1
    fi

    if [ -z "${COPILOT_CUSTOM_MODELS+x}" ] || [ "${#COPILOT_CUSTOM_MODELS[@]}" -eq 0 ]; then
        printf '%s\n' 'COPILOT_CUSTOM_MODELS must contain at least one model.' >&2
        return 1
    fi
    local model_count="${#COPILOT_CUSTOM_MODELS[@]}"

    local entry model_name prompt_tokens output_tokens
    for entry in "${COPILOT_CUSTOM_MODELS[@]}"; do
        IFS=":" read -r model_name prompt_tokens output_tokens <<< "$entry"
        case "$entry" in *:*:*:*) model_name='' ;; esac
        case "$prompt_tokens" in ''|*[!0-9]*) model_name='' ;; esac
        case "$output_tokens" in ''|*[!0-9]*) model_name='' ;; esac
        if [ -z "$model_name" ]; then
            printf "Invalid model entry '%s': expected name:prompt_tokens:output_tokens.\n" "$entry" >&2
            return 1
        fi
    done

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

    printf '\n\033[1;34m=== Select Copilot Model ===\033[0m\n'
    local i=1
    for item in "${COPILOT_CUSTOM_MODELS[@]}"; do
        printf '%s) %s\n' "$i" "${item%%:*}"
        ((i++))
    done

    local choice
    while true; do
        printf '\n\033[1;36mSelect model number: \033[0m'
        IFS= read -r choice || return 1

        case "$choice" in
            ''|*[!0-9]*|0*) ;;
            *)
                if [ "${#choice}" -le "${#model_count}" ] && [ "$choice" -le "$model_count" ]; then
                    break
                fi
                ;;
        esac
        printf '\033[1;31mInvalid choice. Enter a number from 1 to %s.\033[0m\n' "$model_count"
    done

    # Zsh arrays are 1-indexed; Bash arrays are 0-indexed.
    local model_index
    if [ -n "${ZSH_VERSION-}" ]; then
        model_index="$choice"
    else
        model_index=$((choice - 1))
    fi
    local chosen_entry="${COPILOT_CUSTOM_MODELS[$model_index]}"

    IFS=":" read -r chosen_model max_prompt_tokens max_output_tokens <<< "$chosen_entry"

    printf 'Running %s (Prompt context: %s, Output limit: %s)\n' \
        "$chosen_model" "$max_prompt_tokens" "$max_output_tokens"

    # Value comes from docker's environment so the key stays out of process arguments.
    COPILOT_PROVIDER_API_KEY="$MY_COPILOT_PROVIDER_API_KEY" \
    docker run --rm -it --init \
        --name "$_copilot_container" \
        --user "$(id -u):$(id -g)" \
        -v "$PWD":/home/agent/workspace \
        -v "${copilot_home}:/home/agent/.copilot" \
        -w /home/agent/workspace \
        --add-host=host.docker.internal:host-gateway \
        -e COPILOT_PROVIDER_TYPE="openai" \
        -e COPILOT_MODEL="$chosen_model" \
        -e COPILOT_PROVIDER_BASE_URL="${MY_COPILOT_PROVIDER_BASE_URL}" \
        -e COPILOT_PROVIDER_API_KEY \
        -e COPILOT_OFFLINE=true \
        -e COPILOT_PROVIDER_MAX_OUTPUT_TOKENS="$max_output_tokens" \
        -e COPILOT_PROVIDER_MAX_PROMPT_TOKENS="$max_prompt_tokens" \
        ghc:latest \
        "$@"

    exit $?
)