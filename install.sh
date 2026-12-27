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

vlc_interface_directory="$data_home/vlc/lua/intf"
vlc_module_directory="$vlc_interface_directory/modules"
vlc_marker="$vlc_interface_directory/.media-watcher-managed"
config_directory="$config_home/noctalia-media-watcher"
config_file="$config_directory/media-watcher.conf"
state_file="$config_directory/media-watcher-state.json"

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
if [[ -L "$config_directory/.vlc-launch-settings" ]]; then
    printf 'Refusing to replace a symlinked VLC launch-settings marker.\n' >&2
    exit 1
fi
if { [[ -L "$config_file" && ! -e "$config_file" ]] || [[ -L "$state_file" && ! -e "$state_file" ]]; }; then
    printf 'A configuration path is a broken symlink; installation stopped without replacing it.\n' >&2
    exit 1
fi

install -d "$vlc_module_directory" "$config_directory"
if ! "$repo_root/vlc-launch-config.sh" enable "$config_home" "$config_directory"; then
    printf 'Could not enable the Media Watcher VLC interface for normal launches.\n' >&2
    exit 1
fi
printf 'media-watcher 0.1.0\n' > "$vlc_marker"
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

printf 'Installed the VLC Lua interface and enabled it for normal VLC launches.\n'
printf 'Add this checkout as a Path source (or its repository as a Git source) in Noctalia Settings → Plugins, then enable s74rk1113r/media-watcher.\n'
printf 'Restart VLC before opening episodes so the tracking interface is loaded.\n'
