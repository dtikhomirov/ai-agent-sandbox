#!/usr/bin/env sh
# Installs the AI Agent Box functions into the active Bash or Zsh profile.

set -eu

error() {
    printf 'Error: %s\n' "$*" >&2
    exit 1
}

case "${SHELL-}" in
    */zsh|zsh) shell_name=zsh ;;
    */bash|bash) shell_name=bash ;;
    '')
        if [ -n "${ZSH_VERSION-}" ]; then
            shell_name=zsh
        elif [ -n "${BASH_VERSION-}" ]; then
            shell_name=bash
        else
            error 'only Zsh and Bash are supported.'
        fi
        ;;
    *) error 'only Zsh and Bash are supported.' ;;
esac

[ -n "${HOME-}" ] || error 'HOME is not set.'

script_dir=$(CDPATH= cd -- "$(dirname -- "$0")" && pwd)
custom_function="$script_dir/scripts/copilot/copilot-custom.sh"
github_function="$script_dir/scripts/copilot/copilot.sh"
pi_function="$script_dir/scripts/pi/pi-custom.sh"
claude_function="$script_dir/scripts/claude/claude.sh"
container_name_function="$script_dir/scripts/container-name.sh"
copilot_providers_file="$script_dir/config/copilot/providers.json"
pi_models_file="$script_dir/config/pi/models.json"
pi_settings_file="$script_dir/config/pi/settings.json"
rc_file="$HOME/.${shell_name}rc"

[ -f "$custom_function" ] || error "missing $custom_function"
[ -f "$github_function" ] || error "missing $github_function"
[ -f "$pi_function" ] || error "missing $pi_function"
[ -f "$claude_function" ] || error "missing $claude_function"
[ -f "$container_name_function" ] || error "missing $container_name_function"
[ -f "$copilot_providers_file" ] ||
    error "missing $copilot_providers_file; copy config/copilot/providers.example.json and customize the local copy."
[ -f "$pi_models_file" ] ||
    error "missing $pi_models_file; copy config/pi/models.example.json and customize the local copy."
[ -f "$pi_settings_file" ] ||
    error "missing $pi_settings_file; copy config/pi/settings.example.json and customize the local copy."
[ ! -e "$rc_file" ] || [ -f "$rc_file" ] || error "$rc_file is not a regular file."

start_marker='# AI Agent Box Copilot functions'
end_marker='# End AI Agent Box Copilot functions'

action='Installed'
other_content_file=$(mktemp "${TMPDIR:-/tmp}/ai-agent-box-profile.XXXXXX") || error 'unable to create a temporary file.'
new_profile_file=$(mktemp "${TMPDIR:-/tmp}/ai-agent-box-profile.XXXXXX") || {
    rm -f "$other_content_file"
    error 'unable to create a temporary file.'
}
cleanup() {
    rm -f "$other_content_file" "$new_profile_file"
}
trap cleanup EXIT
trap 'exit 129' HUP
trap 'exit 130' INT
trap 'exit 143' TERM

if [ -f "$rc_file" ]; then
    if grep -qxF "$start_marker" "$rc_file"; then
        action='Reinstalled'
    fi
    # Older installs could leave the end marker on the same line as the closing ")".
    awk -v s="$start_marker" -v e="$end_marker" '
        $0 == s { if (skip) bad = 1; skip = 1; next }
        skip { if (substr($0, length($0) - length(e) + 1) == e) skip = 0; next }
        $0 == e { bad = 1 }
        { print }
        END { if (skip || bad) exit 2 }
    ' "$rc_file" > "$other_content_file" ||
        error "unmatched AI Agent Box markers in $rc_file; fix them manually and rerun."
fi

backup_file=''
if [ -f "$rc_file" ]; then
    backup_file="$rc_file.ai-agent-box.bak"
    cp -p "$rc_file" "$backup_file"
fi

# Build first, then rewrite the existing file so symlinked profiles and permissions are preserved.
{
    if [ -s "$other_content_file" ]; then
        cat "$other_content_file"
    fi
    printf '%s\n' "$start_marker"
    printf "export COPILOT_PROVIDERS_TEMPLATE='%s'\n" \
        "$(printf '%s' "$copilot_providers_file" | sed "s/'/'\\\\''/g")"
    printf "export PI_MODELS_TEMPLATE='%s'\n" \
        "$(printf '%s' "$pi_models_file" | sed "s/'/'\\\\''/g")"
    printf "export PI_SETTINGS_TEMPLATE='%s'\n" \
        "$(printf '%s' "$pi_settings_file" | sed "s/'/'\\\\''/g")"
    printf '\n'
    cat "$container_name_function"
    printf '\n\n'
    cat "$custom_function"
    printf '\n\n'
    cat "$github_function"
    printf '\n\n'
    cat "$pi_function"
    printf '\n\n'
    cat "$claude_function"
    printf '\n%s\n' "$end_marker"
} > "$new_profile_file"

cat "$new_profile_file" > "$rc_file"

printf '%s copilot-custom, copilot, pi-custom, and claude in %s.\n' "$action" "$rc_file"
if [ -n "$backup_file" ]; then
    printf 'Previous profile saved to %s.\n' "$backup_file"
fi

missing_vars=''
for var in MY_PROVIDER_BASE_URL MY_COPILOT_PROVIDER_API_KEY MY_PI_PROVIDER_API_KEY MY_COPILOT_GITHUB_TOKEN; do
    eval "value=\${$var-}"
    if [ -z "$value" ] && ! grep -Eq "^[[:space:]]*(export[[:space:]]+)?$var=" "$rc_file"; then
        missing_vars="$missing_vars $var"
    fi
done

if [ -n "$missing_vars" ]; then
    printf 'Before using them, add these variables to %s:\n' "$rc_file"
    for var in $missing_vars; do
        case "$var" in
            MY_PROVIDER_BASE_URL) hint='OpenAI-compatible endpoint URL shared by custom launchers' ;;
            MY_COPILOT_PROVIDER_API_KEY) hint='Copilot provider API key' ;;
            MY_PI_PROVIDER_API_KEY) hint='Pi provider API key' ;;
            *) hint='GitHub Copilot token' ;;
        esac
        printf '  export %s="<%s>"\n' "$var" "$hint"
    done
fi
if [ -z "${MY_PROVIDER_BASE_URL-}" ] &&
   grep -Eq '^[[:space:]]*(export[[:space:]]+)?MY_COPILOT_PROVIDER_BASE_URL=' "$rc_file"; then
    printf 'Rename MY_COPILOT_PROVIDER_BASE_URL to MY_PROVIDER_BASE_URL in %s.\n' "$rc_file"
fi
printf 'Then restart your shell or run: source %s\n' "$rc_file"