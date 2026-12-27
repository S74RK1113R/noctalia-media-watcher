#!/usr/bin/env bash
set -euo pipefail

action="${1:-}"
config_home="${2:-}"
managed_directory="${3:-}"
if [[ "$action" != "enable" && "$action" != "disable" ]] ||
    [[ "$config_home" != /* || "$managed_directory" != /* ]]; then
    printf 'Usage: %s enable|disable ABSOLUTE_CONFIG_HOME ABSOLUTE_MANAGED_DIRECTORY\n' "$0" >&2
    exit 2
fi

vlc_config_directory="$config_home/vlc"
vlc_config_file="$vlc_config_directory/vlcrc"
managed_file="$managed_directory/.vlc-launch-settings"

if [[ -L "$vlc_config_file" || -L "$managed_file" ]]; then
    printf 'Refusing to follow a symlinked VLC configuration or ownership file.\n' >&2
    exit 1
fi
if [[ -d "$vlc_config_file" || -d "$managed_file" ]]; then
    printf 'A VLC configuration or ownership path is a directory.\n' >&2
    exit 1
fi

read_option() {
    local key="$1"
    local file="$2"
    if [[ ! -f "$file" ]]; then
        printf '0\t\n'
        return
    fi
    awk -v key="$key" '
        $0 ~ "^[[:space:]]*" key "[[:space:]]*=" {
            value = $0
            sub("^[[:space:]]*" key "[[:space:]]*=", "", value)
            count++
        }
        END {
            if (count > 1) {
                exit 2
            }
            if (count == 1) {
                printf "1\t%s\n", value
            } else {
                printf "0\t\n"
            }
        }
    ' "$file"
}

write_option() {
    local key="$1"
    local present="$2"
    local value="$3"
    local temporary
    local mode="600"
    local input_file="/dev/null"

    if [[ -f "$vlc_config_file" ]]; then
        mode="$(stat -c '%a' "$vlc_config_file")"
        input_file="$vlc_config_file"
    fi
    temporary="$(mktemp "$vlc_config_directory/.vlcrc.tmp.XXXXXX")"
    if ! awk -v key="$key" -v present="$present" -v value="$value" '
        $0 ~ "^[[:space:]]*" key "[[:space:]]*=" {
            next
        }
        { print }
        END {
            if (present == "1") {
                print key "=" value
            }
        }
    ' "$input_file" > "$temporary"; then
        rm -f "$temporary"
        return 1
    fi
    chmod "$mode" "$temporary"
    mv -f -- "$temporary" "$vlc_config_file"
}

read_marker() {
    local line
    marker_format=""
    original_extraintf_present=""
    original_extraintf_value=""
    original_lua_intf_present=""
    original_lua_intf_value=""
    installed_extraintf_present=""
    installed_extraintf_value=""
    installed_lua_intf_present=""
    installed_lua_intf_value=""

    while IFS= read -r line || [[ -n "$line" ]]; do
        case "$line" in
            format=*) marker_format="${line#*=}" ;;
            original_extraintf_present=*) original_extraintf_present="${line#*=}" ;;
            original_extraintf_value=*) original_extraintf_value="${line#*=}" ;;
            original_lua_intf_present=*) original_lua_intf_present="${line#*=}" ;;
            original_lua_intf_value=*) original_lua_intf_value="${line#*=}" ;;
            installed_extraintf_present=*) installed_extraintf_present="${line#*=}" ;;
            installed_extraintf_value=*) installed_extraintf_value="${line#*=}" ;;
            installed_lua_intf_present=*) installed_lua_intf_present="${line#*=}" ;;
            installed_lua_intf_value=*) installed_lua_intf_value="${line#*=}" ;;
            *) return 1 ;;
        esac
    done < "$managed_file"

    [[ "$marker_format" == "1" &&
        ( "$original_extraintf_present" == "0" || "$original_extraintf_present" == "1" ) &&
        ( "$original_lua_intf_present" == "0" || "$original_lua_intf_present" == "1" ) &&
        ( "$installed_extraintf_present" == "0" || "$installed_extraintf_present" == "1" ) &&
        ( "$installed_lua_intf_present" == "0" || "$installed_lua_intf_present" == "1" ) ]]
}

write_marker() {
    local temporary
    temporary="$(mktemp "$managed_directory/.vlc-launch-settings.tmp.XXXXXX")"
    {
        printf 'format=1\n'
        printf 'original_extraintf_present=%s\n' "$original_extraintf_present"
        printf 'original_extraintf_value=%s\n' "$original_extraintf_value"
        printf 'original_lua_intf_present=%s\n' "$original_lua_intf_present"
        printf 'original_lua_intf_value=%s\n' "$original_lua_intf_value"
        printf 'installed_extraintf_present=%s\n' "$installed_extraintf_present"
        printf 'installed_extraintf_value=%s\n' "$installed_extraintf_value"
        printf 'installed_lua_intf_present=%s\n' "$installed_lua_intf_present"
        printf 'installed_lua_intf_value=%s\n' "$installed_lua_intf_value"
    } > "$temporary"
    chmod 600 "$temporary"
    mv -f -- "$temporary" "$managed_file"
}

has_lua_interface() {
    local compact_value
    compact_value="$(printf '%s' "$1" | tr -d '[:space:]')"
    case ",$compact_value," in
        *,luaintf,*) return 0 ;;
        *) return 1 ;;
    esac
}

if [[ "$action" == "enable" ]]; then
    if [[ ! -e "$managed_file" ]]; then
        extraintf_state="$(read_option extraintf "$vlc_config_file")" || {
            printf 'Refusing a VLC config with multiple active extraintf entries.\n' >&2
            exit 1
        }
        lua_intf_state="$(read_option lua-intf "$vlc_config_file")" || {
            printf 'Refusing a VLC config with multiple active lua-intf entries.\n' >&2
            exit 1
        }
        original_extraintf_present="${extraintf_state%%$'\t'*}"
        original_extraintf_value="${extraintf_state#*$'\t'}"
        original_lua_intf_present="${lua_intf_state%%$'\t'*}"
        original_lua_intf_value="${lua_intf_state#*$'\t'}"
        if [[ "$original_lua_intf_present" == "1" &&
            -n "$original_lua_intf_value" &&
            "$original_lua_intf_value" != "media_watcher" ]]; then
            printf 'VLC already selects another Lua interface (%s); leaving its preferences unchanged.\n' "$original_lua_intf_value" >&2
            exit 1
        fi
    else
        if ! read_marker; then
            printf 'Refusing an invalid Media Watcher VLC settings marker: %s\n' "$managed_file" >&2
            exit 1
        fi
    fi

    extraintf_state="$(read_option extraintf "$vlc_config_file")" || {
        printf 'Refusing a VLC config with multiple active extraintf entries.\n' >&2
        exit 1
    }
    lua_intf_state="$(read_option lua-intf "$vlc_config_file")" || {
        printf 'Refusing a VLC config with multiple active lua-intf entries.\n' >&2
        exit 1
    }
    current_extraintf_present="${extraintf_state%%$'\t'*}"
    current_extraintf_value="${extraintf_state#*$'\t'}"
    current_lua_intf_present="${lua_intf_state%%$'\t'*}"
    current_lua_intf_value="${lua_intf_state#*$'\t'}"
    if [[ "$current_lua_intf_present" == "1" &&
        -n "$current_lua_intf_value" &&
        "$current_lua_intf_value" != "media_watcher" ]]; then
        printf 'VLC now selects another Lua interface (%s); leaving its preferences unchanged.\n' "$current_lua_intf_value" >&2
        exit 1
    fi

    if has_lua_interface "$current_extraintf_value"; then
        installed_extraintf_value="$current_extraintf_value"
    elif [[ -z "$current_extraintf_value" ]]; then
        installed_extraintf_value="luaintf"
    else
        installed_extraintf_value="$current_extraintf_value,luaintf"
    fi
    installed_extraintf_present="1"
    installed_lua_intf_present="1"
    installed_lua_intf_value="media_watcher"

    install -d "$vlc_config_directory"
    write_option extraintf 1 "$installed_extraintf_value"
    write_option lua-intf 1 "$installed_lua_intf_value"
    write_marker
    exit 0
fi

if [[ ! -e "$managed_file" ]]; then
    exit 0
fi
if ! read_marker; then
    printf 'Refusing an invalid Media Watcher VLC settings marker: %s\n' "$managed_file" >&2
    exit 1
fi
if [[ ! -f "$vlc_config_file" ]]; then
    rm -f -- "$managed_file"
    exit 0
fi

extraintf_state="$(read_option extraintf "$vlc_config_file")" || {
    printf 'VLC has multiple active extraintf entries; keeping its config and marker unchanged.\n' >&2
    exit 1
}
lua_intf_state="$(read_option lua-intf "$vlc_config_file")" || {
    printf 'VLC has multiple active lua-intf entries; keeping its config and marker unchanged.\n' >&2
    exit 1
}
current_extraintf_present="${extraintf_state%%$'\t'*}"
current_extraintf_value="${extraintf_state#*$'\t'}"
current_lua_intf_present="${lua_intf_state%%$'\t'*}"
current_lua_intf_value="${lua_intf_state#*$'\t'}"

if [[ "$current_extraintf_present" == "$installed_extraintf_present" &&
    "$current_extraintf_value" == "$installed_extraintf_value" ]]; then
    write_option extraintf "$original_extraintf_present" "$original_extraintf_value"
else
    printf 'Keeping the user-modified VLC extraintf preference.\n' >&2
fi

if [[ "$current_lua_intf_present" == "$installed_lua_intf_present" &&
    "$current_lua_intf_value" == "$installed_lua_intf_value" ]]; then
    write_option lua-intf "$original_lua_intf_present" "$original_lua_intf_value"
else
    printf 'Keeping the user-modified VLC lua-intf preference.\n' >&2
fi
rm -f -- "$managed_file"
