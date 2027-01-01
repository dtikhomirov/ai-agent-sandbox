#!/usr/bin/env sh

set -eu

script_dir=$(CDPATH= cd -- "$(dirname -- "$0")" && pwd)
project_dir=$(CDPATH= cd -- "$script_dir/.." && pwd)
date_tag=${AI_AGENT_BOX_DATE_TAG:-$(date +%Y-%m-%d)}
refresh_date=$(date -u +%Y%m%dT%H%M%SZ)

case "$date_tag" in
    ''|*[!A-Za-z0-9._-]*)
        printf 'Error: AI_AGENT_BOX_DATE_TAG contains unsupported characters.\n' >&2
        exit 1
        ;;
esac

cd "$project_dir"

printf 'Building my-agent-runtime:26.04\n'
docker build \
    --pull \
    --target my-agent-runtime \
    --tag my-agent-runtime:26.04 \
    --file docker/Dockerfile \
    .

build_image() {
    target=$1
    image=$2

    printf 'Building %s:latest and %s:%s\n' "$image" "$image" "$date_tag"
    docker build \
        --pull \
        --build-arg "AGENT_REFRESH_DATE=$refresh_date" \
        --target "$target" \
        --tag "$image:latest" \
        --tag "$image:$date_tag" \
        --file docker/Dockerfile \
        .
}

build_image my-ghc-cli my-ghc-cli
build_image my-claude-cli my-claude-cli
build_image my-pi-cli my-pi-cli

printf '\nBuilt images:\n'
printf '  %s\n' my-agent-runtime:26.04
printf '  %s:latest (%s:%s)\n' my-ghc-cli my-ghc-cli "$date_tag"
printf '  %s:latest (%s:%s)\n' my-claude-cli my-claude-cli "$date_tag"
printf '  %s:latest (%s:%s)\n' my-pi-cli my-pi-cli "$date_tag"
