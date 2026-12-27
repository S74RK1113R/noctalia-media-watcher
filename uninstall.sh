#!/usr/bin/env bash
set -euo pipefail

repo_root="$(cd -- "$(dirname -- "${BASH_SOURCE[0]}")" && pwd)"
config_home="${XDG_CONFIG_HOME:-$HOME/.config}"
data_home="${XDG_DATA_HOME:-$HOME/.local/share}"
remove_data=false

case "${1:-}" in
    "")
        if [[ "$#" -ne 0 ]]; then
            printf 'Usage: %s [--remove-data]\n' "${0##*/}" >&2
            exit 2
        fi
        ;;
    --remove-data)
        if [[ "$#" -ne 1 ]]; then
            printf 'Usage: %s [--remove-data]\n' "${0##*/}" >&2
            exit 2
        fi
        remove_data=true
        ;;
    -h|--help)
        if [[ "$#" -ne 1 ]]; then
            printf 'Usage: %s [--remove-data]\n' "${0##*/}" >&2
            exit 2
        fi
        printf 'Usage: %s [--remove-data]\n' "${0##*/}"
        printf 'By default, preserve Media Watcher configuration and episode history.\n'
        printf "With --remove-data, also clear this plugin's Noctalia folder settings and shared data files.\n"
        exit 0
        ;;
    *)
        printf 'Unknown option: %s\nUsage: %s [--remove-data]\n' "$1" "${0##*/}" >&2
        exit 2
        ;;
esac

for directory in "$config_home" "$data_home"; do
    if [[ "$directory" != /* ]]; then
        printf 'Expected an absolute XDG directory, got: %s\n' "$directory" >&2
        exit 1
    fi
done

config_directory="$config_home/noctalia-media-watcher"
config_file="$config_directory/media-watcher.conf"
state_file="$config_directory/media-watcher-state.json"

remove_mpv_integration() {
    local script_directory="$config_home/mpv/scripts"
    local marker="$script_directory/.media-watcher-managed"
    if [[ -L "$config_home/mpv" || -L "$script_directory" || -L "$marker" ]]; then
        printf 'Refusing to remove MPV files through a symlinked configuration path.\n' >&2
        return 1
    fi
    if [[ ! -e "$marker" ]]; then
        return 0
    fi
    if [[ ! -f "$marker" || "$(cat "$marker")" != "media-watcher 0.1.2" ]]; then
        printf 'Refusing to remove MPV files with an invalid ownership marker: %s\n' "$marker" >&2
        return 1
    fi
    rm -f "$script_directory/media_watcher.lua" "$script_directory/media_watcher_state.lua" "$marker"
    rmdir "$script_directory" 2>/dev/null || true
    rmdir "$config_home/mpv" 2>/dev/null || true
}

remove_haruna_integration() {
    local haruna_directory="$config_home/haruna"
    local command_file="$haruna_directory/custom-commands.conf"
    local temporary
    if [[ -L "$haruna_directory" || -L "$command_file" ]]; then
        printf 'Refusing to remove Haruna commands through a symlinked configuration path.\n' >&2
        return 1
    fi
    if [[ ! -f "$command_file" ]] ||
        ! awk '
            /^\[MediaWatcher\]$/ { in_group = 1; next }
            in_group && /^\[/ { exit }
            in_group && /^MediaWatcherManaged=true$/ { found = 1 }
            END { exit !found }
        ' "$command_file"; then
        return 0
    fi
    temporary="$(mktemp "$haruna_directory/.custom-commands.tmp.XXXXXX")"
    awk '
        /^\[MediaWatcher\]$/ { skip = 1; next }
        /^\[[^]]+\]$/ { skip = 0 }
        !skip { print }
    ' "$command_file" > "$temporary"
    chmod 600 "$temporary"
    mv -f -- "$temporary" "$command_file"
}

reset_noctalia_settings() {
    if ! command -v noctalia >/dev/null 2>&1; then
        printf 'Cannot clear Noctalia plugin settings: the noctalia command is unavailable.\n' >&2
        return 1
    fi

    local setting value
    for setting in folders folder_{1..10} remove_data_on_uninstall; do
        case "$setting" in
            folders) value='[]' ;;
            remove_data_on_uninstall) value='false' ;;
            *) value='""' ;;
        esac
        if ! noctalia msg config-set "plugin_settings.\"s74rk1113r/media-watcher\".$setting" "$value" >/dev/null; then
            printf 'Could not clear Noctalia setting %s; shared configuration and history were retained.\n' "$setting" >&2
            return 1
        fi
    done
}

if [[ "$remove_data" == true ]]; then
    if [[ -L "$config_directory" ]]; then
        printf 'Refusing to remove data through a symlinked configuration directory: %s\n' "$config_directory" >&2
        exit 1
    fi
    for file in "$config_file" "$state_file"; do
        if [[ -L "$file" ]]; then
            printf 'Refusing to remove a symlinked data file: %s\n' "$file" >&2
            exit 1
        fi
        if [[ -e "$file" && ! -f "$file" ]]; then
            printf 'Refusing to remove a non-file data path: %s\n' "$file" >&2
            exit 1
        fi
    done
fi

verify_shared_marker() {
    local directory="$1"
    local marker="$2"
    local label="$3"
    shift 3

    if [[ -L "$directory" ]]; then
        printf 'Refusing to remove files through a symlinked %s directory: %s\n' "$label" "$directory" >&2
        exit 1
    fi
    if [[ -L "$marker" ]]; then
        printf 'Refusing to follow a symlinked %s ownership marker: %s\n' "$label" "$marker" >&2
        exit 1
    fi
    if [[ -e "$marker" ]] &&
        { [[ ! -f "$marker" ]] || [[ "$(cat "$marker")" != "media-watcher 0.1.0" && "$(cat "$marker")" != "media-watcher 0.1.2" ]]; }; then
        printf 'Refusing to remove files with an invalid %s ownership marker: %s\n' "$label" "$marker" >&2
        exit 1
    fi
    if [[ ! -f "$marker" ]]; then
        for file in "$@"; do
            if [[ -e "$file" ]]; then
                printf 'Refusing to remove unmanaged %s file: %s\n' "$label" "$file" >&2
                exit 1
            fi
        done
    fi
}

vlc_interface_directory="$data_home/vlc/lua/intf"
vlc_module_directory="$vlc_interface_directory/modules"
vlc_marker="$vlc_interface_directory/.media-watcher-managed"
if [[ -e "$vlc_marker" || -e "$vlc_interface_directory/media_watcher.lua" || -e "$vlc_module_directory/media_watcher_state.lua" ]]; then
    if [[ -L "$vlc_module_directory" ]]; then
        printf 'Refusing to remove files through a symlinked VLC modules directory: %s\n' "$vlc_module_directory" >&2
        exit 1
    fi
    if [[ -L "$config_directory/.vlc-launch-settings" ]]; then
        printf 'Refusing to follow a symlinked VLC launch-settings marker.\n' >&2
        exit 1
    fi
    verify_shared_marker \
        "$vlc_interface_directory" "$vlc_marker" "VLC interface" \
        "$vlc_interface_directory/media_watcher.lua" "$vlc_module_directory/media_watcher_state.lua"

    if ! "$repo_root/vlc-launch-config.sh" disable "$config_home" "$config_directory"; then
        printf 'VLC launch preferences could not be safely restored; the settings marker was retained.\n' >&2
        exit 1
    fi

    if [[ -f "$vlc_marker" ]]; then
        rm -f \
            "$vlc_interface_directory/media_watcher.lua" \
            "$vlc_module_directory/media_watcher_state.lua" \
            "$vlc_marker"
        rmdir "$vlc_module_directory" 2>/dev/null || true
        rmdir "$vlc_interface_directory" 2>/dev/null || true
    fi
fi

remove_mpv_integration
remove_haruna_integration

if [[ "$remove_data" == true ]]; then
    if ! reset_noctalia_settings; then
        printf 'VLC integration was removed, but shared data remains. Resolve the Noctalia settings issue and retry with --remove-data.\n' >&2
        exit 1
    fi
    rm -f "$config_file" "$state_file"
    rmdir "$config_directory" 2>/dev/null || true
    printf 'Removed the VLC interface, cleared Media Watcher Noctalia folder settings, and deleted shared configuration and episode history.\n'
else
    printf 'Removed the VLC Lua interface and restored installer-owned launch settings where unchanged. Shared configuration and episode history were preserved.\n'
fi
printf 'Manage the Noctalia plugin from Settings → Plugins; uninstalling VLC integration does not remove it.\n'
