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

config_directory="$config_home/noctalia-media-watcher"
config_file="$config_directory/media-watcher.conf"
state_file="$config_directory/media-watcher-state.json"

players=()
for player in vlc mpv haruna; do
    if command -v "$player" >/dev/null 2>&1; then
        players+=("$player")
    fi
done
if [[ "${#players[@]}" -eq 0 ]]; then
    printf 'No supported media players detected; no integrations were installed.\n'
    exit 0
fi

player_detected() {
    local selected
    for selected in "${players[@]}"; do
        [[ "$selected" == "$1" ]] && return 0
    done
    return 1
}

install_mpv_integration() {
    local script_directory="$config_home/mpv/scripts"
    local marker="$script_directory/.media-watcher-managed"
    if [[ -L "$config_home/mpv" || -L "$script_directory" || -L "$marker" ]]; then
        printf 'Refusing to install MPV files through a symlinked configuration path.\n' >&2
        return 1
    fi
    if [[ -e "$marker" ]] &&
        { [[ ! -f "$marker" ]] || [[ "$(cat "$marker")" != "media-watcher 0.1.2" ]]; }; then
        printf 'Refusing to overwrite an invalid MPV ownership marker: %s\n' "$marker" >&2
        return 1
    fi
    if [[ ! -f "$marker" ]] &&
        { [[ -e "$script_directory/media_watcher.lua" ]] || [[ -e "$script_directory/media_watcher_state.lua" ]]; }; then
        printf 'Refusing to overwrite unmanaged MPV scripts in %s\n' "$script_directory" >&2
        return 1
    fi
    install -d "$script_directory"
    install -m 0644 "$repo_root/mpv/media_watcher.lua" "$script_directory/media_watcher.lua"
    install -m 0644 "$repo_root/vlc/media_watcher_state.lua" "$script_directory/media_watcher_state.lua"
    printf 'media-watcher 0.1.2\n' > "$marker"
}

install_haruna_integration() {
    local haruna_directory="$config_home/haruna"
    local command_file="$haruna_directory/custom-commands.conf"
    local script_path="$config_home/mpv/scripts/media_watcher.lua"
    local temporary
    local escaped_path="$script_path"
    if [[ -L "$haruna_directory" || -L "$command_file" ]]; then
        printf 'Refusing to modify Haruna commands through a symlinked configuration path.\n' >&2
        return 1
    fi
    if [[ -d "$command_file" ]]; then
        printf 'Haruna custom-command configuration is a directory; installation stopped.\n' >&2
        return 1
    fi
    if [[ -f "$command_file" ]] &&
        awk '
            /^\[MediaWatcher\]$/ { in_group = 1; found = 1; next }
            in_group && /^\[/ { exit }
            in_group && /^MediaWatcherManaged=true$/ { owned = 1 }
            END { exit !(found && !owned) }
        ' "$command_file"; then
        printf 'Refusing to overwrite an existing unowned Haruna MediaWatcher command.\n' >&2
        return 1
    fi
    escaped_path="${escaped_path//\\/\\\\}"
    escaped_path="${escaped_path//\"/\\\"}"
    install -d "$haruna_directory"
    temporary="$(mktemp "$haruna_directory/.custom-commands.tmp.XXXXXX")"
    if [[ -f "$command_file" ]]; then
        awk '
            /^\[MediaWatcher\]$/ { skip = 1; next }
            /^\[[^]]+\]$/ { skip = 0 }
            !skip { print }
        ' "$command_file" > "$temporary"
    fi
    if [[ -s "$temporary" ]]; then
        printf '\n' >> "$temporary"
    fi
    {
        printf '[MediaWatcher]\n'
        printf 'Command=load-script "%s"\n' "$escaped_path"
        printf 'Type=startup\n'
        printf 'SetOnStartup=true\n'
        printf 'MediaWatcherManaged=true\n'
    } >> "$temporary"
    chmod 600 "$temporary"
    mv -f -- "$temporary" "$command_file"
}

if player_detected vlc; then
    vlc_interface_directory="$data_home/vlc/lua/intf"
    vlc_module_directory="$vlc_interface_directory/modules"
    vlc_marker="$vlc_interface_directory/.media-watcher-managed"
    if [[ -L "$vlc_interface_directory" || -L "$vlc_module_directory" || -L "$vlc_marker" ]]; then
        printf 'Refusing to install VLC integration through a symlinked path.\n' >&2
        exit 1
    fi
    if [[ -e "$vlc_marker" ]] &&
        { [[ ! -f "$vlc_marker" ]] || [[ "$(cat "$vlc_marker")" != "media-watcher 0.1.0" && "$(cat "$vlc_marker")" != "media-watcher 0.1.2" ]]; }; then
        printf 'Refusing to overwrite an invalid VLC ownership marker: %s\n' "$vlc_marker" >&2
        exit 1
    fi
    if [[ ! -f "$vlc_marker" ]] &&
        { [[ -e "$vlc_interface_directory/media_watcher.lua" ]] || [[ -e "$vlc_module_directory/media_watcher_state.lua" ]]; }; then
        printf 'Refusing to overwrite unmanaged VLC interface files in %s\n' "$vlc_interface_directory" >&2
        exit 1
    fi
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

install -d "$config_directory"
if player_detected vlc; then
    install -d "$vlc_module_directory"
    if ! "$repo_root/vlc-launch-config.sh" enable "$config_home" "$config_directory"; then
        printf 'Could not enable the Media Watcher VLC interface for normal launches.\n' >&2
        exit 1
    fi
    printf 'media-watcher 0.1.2\n' > "$vlc_marker"
    install -m 0644 "$repo_root/vlc/media_watcher.lua" "$vlc_interface_directory/media_watcher.lua"
    install -m 0644 "$repo_root/vlc/media_watcher_state.lua" "$vlc_module_directory/media_watcher_state.lua"
fi
if player_detected mpv || player_detected haruna; then
    install_mpv_integration
fi
if player_detected haruna; then
    install_haruna_integration
fi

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

printf 'Installed integrations for detected players: %s\n' "${players[*]}"
printf 'Add this checkout as a Path source (or its repository as a Git source) in Noctalia Settings → Plugins, then enable s74rk1113r/media-watcher.\n'
printf 'Restart detected players before opening episodes so tracking is loaded.\n'
