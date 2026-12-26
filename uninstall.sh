#!/usr/bin/env bash
set -euo pipefail

config_home="${XDG_CONFIG_HOME:-$HOME/.config}"
data_home="${XDG_DATA_HOME:-$HOME/.local/share}"

for directory in "$config_home" "$data_home"; do
    if [[ "$directory" != /* ]]; then
        printf 'Expected an absolute XDG directory, got: %s\n' "$directory" >&2
        exit 1
    fi
done

plugin_directory="$data_home/noctalia/plugins/media-watcher"
plugin_translation_directory="$plugin_directory/translations"
vlc_interface_directory="$data_home/vlc/lua/intf"
vlc_module_directory="$vlc_interface_directory/modules"
plugin_marker="$plugin_directory/.media-watcher-managed"
vlc_marker="$vlc_interface_directory/.media-watcher-managed"

verify_marker() {
    local directory="$1"
    local marker="$2"
    local label="$3"

    if [[ -L "$directory" ]]; then
        printf 'Refusing to remove files through a symlinked %s directory: %s\n' "$label" "$directory" >&2
        exit 1
    fi
    if [[ -L "$marker" ]]; then
        printf 'Refusing to follow a symlinked %s ownership marker: %s\n' "$label" "$marker" >&2
        exit 1
    fi
    if [[ -e "$directory" ]] && { [[ ! -f "$marker" ]] || [[ "$(cat "$marker")" != "media-watcher 0.1.0" ]]; }; then
        printf 'Refusing to remove an unmanaged %s directory: %s\n' "$label" "$directory" >&2
        exit 1
    fi
}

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
    if [[ -e "$marker" ]] && { [[ ! -f "$marker" ]] || [[ "$(cat "$marker")" != "media-watcher 0.1.0" ]]; }; then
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

verify_marker "$plugin_directory" "$plugin_marker" "Noctalia plugin"
if [[ -L "$plugin_translation_directory" ]]; then
    printf 'Refusing to remove files through a symlinked plugin translations directory: %s\n' "$plugin_translation_directory" >&2
    exit 1
fi
if [[ -L "$vlc_module_directory" ]]; then
    printf 'Refusing to remove files through a symlinked VLC modules directory: %s\n' "$vlc_module_directory" >&2
    exit 1
fi
verify_shared_marker \
    "$vlc_interface_directory" "$vlc_marker" "VLC interface" \
    "$vlc_interface_directory/media_watcher.lua" "$vlc_module_directory/media_watcher_state.lua"

if [[ -f "$plugin_marker" ]]; then
    rm -f \
        "$plugin_directory/plugin.toml" \
        "$plugin_directory/service.luau" \
        "$plugin_directory/media_watcher_logic.luau" \
        "$plugin_directory/translations/en.json" \
        "$plugin_marker"
    rmdir "$plugin_directory/translations" 2>/dev/null || true
    rmdir "$plugin_directory" 2>/dev/null || true
fi

if [[ -f "$vlc_marker" ]]; then
    rm -f \
        "$vlc_interface_directory/media_watcher.lua" \
        "$vlc_module_directory/media_watcher_state.lua" \
        "$vlc_marker"
    rmdir "$vlc_module_directory" 2>/dev/null || true
    rmdir "$vlc_interface_directory" 2>/dev/null || true
fi

printf 'Removed Media Watcher files. Configuration and episode history were preserved.\n'
printf 'Disable local/media-watcher in Noctalia before uninstalling if it is currently enabled.\n'
