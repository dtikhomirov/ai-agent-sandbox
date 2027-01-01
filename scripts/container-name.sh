# Print an agent container name in the form <agent>_<project>_<timestamp_ms>.
agent_container_name() {
    local agent="$1"
    local project="${PWD##*/}"
    local timestamp

    project=$(
        printf '%s' "$project" |
            tr '[:upper:]' '[:lower:]' |
            sed 's/[^a-z0-9_.-]/_/g; s/^[^a-z0-9]*//; s/[^a-z0-9]*$//'
    )
    [ -n "$project" ] || project='workspace'

    timestamp=$(python3 -c \
        'from datetime import datetime; print(datetime.now().strftime("%Y%m%d_%H%M%S_%f")[:-3])') ||
        timestamp=$(date +%Y%m%d_%H%M%S)_000

    printf '%s_%s_%s\n' "$agent" "$project" "$timestamp"
}
