#!/usr/bin/env sh
# Installs the Copilot model catalogue and functions into the active Bash or Zsh profile.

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
models_file="$script_dir/scripts/copilot-models.sh"
custom_function="$script_dir/scripts/copilot-custom.sh"
github_function="$script_dir/scripts/copilot.sh"
rc_file="$HOME/.${shell_name}rc"

[ -f "$models_file" ] || error "missing $models_file"
[ -f "$custom_function" ] || error "missing $custom_function"
[ -f "$github_function" ] || error "missing $github_function"
[ ! -e "$rc_file" ] || [ -f "$rc_file" ] || error "$rc_file is not a regular file."

start_marker='# AI Agent Box Copilot functions'
end_marker='# End AI Agent Box Copilot functions'

action='Installed'
other_content=''
if [ -f "$rc_file" ]; then
    if grep -qxF "$start_marker" "$rc_file"; then
        action='Reinstalled'
    fi
    # Older installs could leave the end marker on the same line as the closing ")".
    other_content=$(awk -v s="$start_marker" -v e="$end_marker" '
        $0 == s { if (skip) bad = 1; skip = 1; next }
        skip { if (substr($0, length($0) - length(e) + 1) == e) skip = 0; next }
        $0 == e { bad = 1 }
        { print }
        END { if (skip || bad) exit 2 }
    ' "$rc_file") || error "unmatched AI Agent Box markers in $rc_file; fix them manually and rerun."
fi

defined_outside_block() {
    printf '%s\n' "$other_content" | grep -Eq "^[[:space:]]*(function[[:space:]]+)?$1[[:space:]]*(\(\))?[[:space:]]*[{(]"
}

conflicts=''
if defined_outside_block 'copilot-custom'; then
    conflicts='copilot-custom'
fi
if defined_outside_block 'copilot'; then
    conflicts="${conflicts}${conflicts:+, }copilot"
fi
[ -z "$conflicts" ] || error "$rc_file defines $conflicts outside the AI Agent Box block; remove them and rerun."

backup_file=''
if [ -f "$rc_file" ]; then
    backup_file="$rc_file.ai-agent-box.bak"
    cp -p "$rc_file" "$backup_file"
fi

# Rewrite in place so symlinked profiles and their permissions are preserved.
{
    if [ -n "$other_content" ]; then
        printf '%s\n\n' "$other_content"
    fi
    printf '%s\n' "$start_marker"
    cat "$models_file"
    printf '\n\n'
    cat "$custom_function"
    printf '\n\n'
    cat "$github_function"
    printf '\n%s\n' "$end_marker"
} > "$rc_file"

printf '%s copilot-custom and copilot in %s.\n' "$action" "$rc_file"
if [ -n "$backup_file" ]; then
    printf 'Previous profile saved to %s.\n' "$backup_file"
fi

missing_vars=''
for var in MY_COPILOT_PROVIDER_BASE_URL MY_COPILOT_PROVIDER_API_KEY MY_COPILOT_GITHUB_TOKEN; do
    eval "value=\${$var-}"
    if [ -z "$value" ] && ! grep -Eq "^[[:space:]]*(export[[:space:]]+)?$var=" "$rc_file"; then
        missing_vars="$missing_vars $var"
    fi
done

if [ -n "$missing_vars" ]; then
    printf 'Before using them, add these variables to %s:\n' "$rc_file"
    for var in $missing_vars; do
        case "$var" in
            MY_COPILOT_PROVIDER_BASE_URL) hint='OpenAI-compatible endpoint URL' ;;
            MY_COPILOT_PROVIDER_API_KEY) hint='provider API key' ;;
            *) hint='GitHub Copilot token' ;;
        esac
        printf '  export %s="<%s>"\n' "$var" "$hint"
    done
fi
printf 'Then restart your shell or run: source %s\n' "$rc_file"