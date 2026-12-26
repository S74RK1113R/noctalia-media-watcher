#!/usr/bin/env bash
set -euo pipefail

repo_root="$(cd -- "$(dirname -- "${BASH_SOURCE[0]}")" && pwd)"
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
config_directory="$config_home/noctalia-media-watcher"
config_file="$config_directory/media-watcher.conf"
state_file="$config_directory/media-watcher-state.json"

refuse_unmanaged_target() {
    local directory="$1"
    local marker="$2"
    local label="$3"
    shift 3

    if [[ -L "$directory" ]]; then
        printf 'Refusing to install through a symlinked %s directory: %s\n' "$label" "$directory" >&2
        exit 1
    fi
    if [[ -L "$marker" ]]; then
        printf 'Refusing to replace a symlinked %s ownership marker: %s\n' "$label" "$marker" >&2
        exit 1
    fi

    if [[ -e "$directory" ]]; then
        if [[ ! -f "$marker" ]] || [[ "$(cat "$marker")" != "media-watcher 0.1.0" ]]; then
            printf 'Refusing to overwrite an unmanaged %s directory: %s\n' "$label" "$directory" >&2
            exit 1
        fi
    fi

    for file in "$@"; do
        if [[ -e "$file" && ! -f "$marker" ]]; then
            printf 'Refusing to overwrite an unmanaged file: %s\n' "$file" >&2
            exit 1
        fi
    done
}

refuse_unmanaged_target \
    "$plugin_directory" "$plugin_marker" "Noctalia plugin" \
    "$plugin_directory/plugin.toml" "$plugin_directory/service.luau" \
    "$plugin_directory/media_watcher_logic.luau" "$plugin_directory/translations/en.json"
if [[ -L "$plugin_translation_directory" ]]; then
    printf 'Refusing to install through a symlinked plugin translations directory: %s\n' "$plugin_translation_directory" >&2
    exit 1
fi

if [[ -L "$vlc_interface_directory" ]]; then
    printf 'Refusing to install through a symlinked VLC interface directory: %s\n' "$vlc_interface_directory" >&2
    exit 1
fi
if [[ -L "$vlc_module_directory" ]]; then
    printf 'Refusing to install through a symlinked VLC modules directory: %s\n' "$vlc_module_directory" >&2
    exit 1
fi
if [[ -L "$vlc_marker" ]]; then
    printf 'Refusing to replace a symlinked VLC ownership marker: %s\n' "$vlc_marker" >&2
    exit 1
fi
if [[ -e "$vlc_marker" ]] && { [[ ! -f "$vlc_marker" ]] || [[ "$(cat "$vlc_marker")" != "media-watcher 0.1.0" ]]; }; then
    printf 'Refusing to overwrite an invalid VLC ownership marker: %s\n' "$vlc_marker" >&2
    exit 1
fi
if [[ ! -f "$vlc_marker" ]] &&
    { [[ -e "$vlc_interface_directory/media_watcher.lua" ]] || [[ -e "$vlc_module_directory/media_watcher_state.lua" ]]; }; then
    printf 'Refusing to overwrite unmanaged VLC interface files in %s\n' "$vlc_interface_directory" >&2
    exit 1
fi

if [[ -d "$config_file" || -d "$state_file" ]]; then
    printf 'A configuration path is a directory; installation stopped without replacing it.\n' >&2
    exit 1
fi
if { [[ -L "$config_file" && ! -e "$config_file" ]] || [[ -L "$state_file" && ! -e "$state_file" ]]; }; then
    printf 'A configuration path is a broken symlink; installation stopped without replacing it.\n' >&2
    exit 1
fi

install -d "$plugin_directory/translations" "$vlc_module_directory" "$config_directory"
printf 'media-watcher 0.1.0\n' > "$plugin_marker"
printf 'media-watcher 0.1.0\n' > "$vlc_marker"
install -m 0644 "$repo_root/noctalia/plugin.toml" "$plugin_directory/plugin.toml"
install -m 0644 "$repo_root/noctalia/service.luau" "$plugin_directory/service.luau"
install -m 0644 "$repo_root/noctalia/media_watcher_logic.luau" "$plugin_directory/media_watcher_logic.luau"
install -m 0644 "$repo_root/noctalia/translations/en.json" "$plugin_directory/translations/en.json"
install -m 0644 "$repo_root/vlc/media_watcher.lua" "$vlc_interface_directory/media_watcher.lua"
install -m 0644 "$repo_root/vlc/media_watcher_state.lua" "$vlc_module_directory/media_watcher_state.lua"

if [[ ! -e "$config_file" ]]; then
    (umask 077; set -o noclobber; printf '{"folders":[]}\n' > "$config_file") || true
fi
if [[ ! -e "$state_file" ]]; then
    (umask 077; set -o noclobber; printf '{}\n' > "$state_file") || true
fi
if [[ ! -f "$config_file" || ! -f "$state_file" ]]; then
    printf 'Could not initialize the configuration and state files.\n' >&2
    exit 1
fi

printf 'Installed Noctalia plugin and VLC Lua interface.\n'
printf 'Enable the plugin with: noctalia msg plugins enable local/media-watcher\n'
printf 'Launch VLC with the Lua interface enabled: vlc --extraintf luaintf --lua-intf media_watcher\n'
