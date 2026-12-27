package.preload["./media_watcher_logic.luau"] = function()
    return dofile("media-watcher/media_watcher_logic.luau")
end

local legacyFolders = {
    "/home/test/Series/Drama/",
    "/home/test/Series/Comedy",
}
local config = {
    folders = legacyFolders,
    folder_1 = "/home/test/Series/Drama",
    folder_2 = "/home/test/Series/Comedy",
    remove_data_on_uninstall = false,
}
local persistedConfig = { schema_version = 2, folders = legacyFolders }
local history = {
    ["/home/test/Series/Drama"] = { last_chapter = "S01E01.mkv" },
}
local files = {
    ["/home/test/.config/noctalia-media-watcher/media-watcher.conf"] = "CONFIG",
    ["/home/test/.config/noctalia-media-watcher/media-watcher-state.json"] = "STATE",
}
local notifications = {}
local logs = {}
local locale = "en"
local subscriber = nil
local clients = {}
local writeFails = false
local renameFails = false
local lifecycleCalls = {}

noctalia = {
    getenv = function() return nil end,
    expandPath = function(path)
        if path == "~/.local/share" then
            return "/home/test/.local/share"
        end
        return "/home/test/.config"
    end,
    pluginDir = function() return "/home/test/noctalia/plugins/media-watcher" end,
    getConfig = function(key)
        return config[key]
    end,
    json = {
        encode = function(value)
            persistedConfig = value
            return "CONFIG"
        end,
        decode = function(contents)
            if contents == "CONFIG" then
                return persistedConfig
            end
            if contents == "STATE" then
                return history
            end
            if contents == "CLIENTS" then
                return clients
            end
            error("unexpected JSON fixture")
        end,
    },
    writeFile = function(path, contents)
        if writeFails then
            return false, "simulated write failure"
        end
        files[path] = contents
        return true
    end,
    renameFile = function(from, to)
        if renameFails then
            return false, "simulated rename failure"
        end
        files[to] = files[from]
        files[from] = nil
        return true
    end,
    removeFile = function(path)
        files[path] = nil
        return true
    end,
    mkdirAll = function()
        return true
    end,
    readFile = function(path)
        return files[path]
    end,
    notify = function(title, body)
        table.insert(notifications, { title = title, body = body })
    end,
    tr = function(key)
        local translations = {
            en = { ["notifications.lastWatchedEpisode"] = "Last watched episode" },
            es = { ["notifications.lastWatchedEpisode"] = "Último episodio visto" },
        }
        return translations[locale][key] or key
    end,
    log = function(message)
        table.insert(logs, message)
    end,
    runAsync = function(command, callback)
        if type(command) == "table" and command[2] and command[2]:match("plugin_lifecycle%.sh$") then
            table.insert(lifecycleCalls, command)
            if callback then
                callback({ exitCode = 0, stdout = "", stderr = "" })
            end
            return true
        end
        callback({ exitCode = 0, stdout = "CLIENTS", stderr = "" })
        return true
    end,
    compositor = {
        name = function() return "hyprland" end,
        subscribe = function(_, callback)
            subscriber = callback
            return 1
        end,
    },
}

dofile("media-watcher/service.luau")
assert(#lifecycleCalls == 1, "enabling the service installs its VLC integration")
assert(lifecycleCalls[1][1] == "bash", "plugin lifecycle helper is launched without shell interpolation")
assert(lifecycleCalls[1][2] == "/home/test/noctalia/plugins/media-watcher/plugin_lifecycle.sh", "activation uses the plugin source helper")
assert(lifecycleCalls[1][3] == "install", "activation installs the managed VLC integration")
assert(files["/home/test/.config/noctalia-media-watcher/media-watcher.conf"] == "CONFIG", "service writes the shared folder configuration")
assert(#persistedConfig.folders == 2, "native folder settings and legacy entries are deduplicated")
assert(persistedConfig.folders[1] == "/home/test/Series/Drama", "folder settings are normalized before export")
assert(files["/home/test/.config/noctalia-media-watcher/media-watcher-state.json"] == "STATE", "folder settings do not modify playback history")
assert(type(subscriber) == "function", "Hyprland event callback is registered")

onExit(0, "disable")
assert(#lifecycleCalls == 1, "disabling the plugin does not uninstall its integration")
config.remove_data_on_uninstall = true
onExit(0, "uninstall")
assert(#lifecycleCalls == 2, "uninstall launches the persistent cleanup helper")
assert(lifecycleCalls[2][1] == "bash", "uninstall helper is launched without shell interpolation")
assert(lifecycleCalls[2][2] == "/home/test/.local/share/noctalia-media-watcher/plugin-integration/plugin_lifecycle.sh", "uninstall uses the helper stored outside the source")
assert(lifecycleCalls[2][3] == "uninstall", "uninstall invokes cleanup mode")
assert(lifecycleCalls[2][4] == "--remove-data", "the opt-in setting is forwarded to cleanup")

subscriber("openwindow", "0x1,1,Luciole,Drama - Luciole")
assert(#notifications == 1, "opening a configured Luciole folder notifies when history exists")
assert(notifications[1].title == "Last watched episode", "English notification title uses the translation key")
assert(notifications[1].body == "S01E01.mkv", "notification body is the recorded filename")

subscriber("openwindow", "0x2,1,Luciole,Comedy - Luciole")
assert(#notifications == 1, "a configured folder without history stays silent")

subscriber("openwindow", "0x3,1,Firefox,Drama - Luciole")
assert(#notifications == 1, "non-Luciole windows stay silent")

subscriber("windowtitlev2", "0x1,Drama - Luciole")
assert(#notifications == 2, "a Luciole title change triggers another notification")

clients = { { address = "0x4", class = "Luciole" } }
subscriber("windowtitlev2", "0x4,Drama - Luciole")
assert(#notifications == 3, "unknown title-event windows are classified through Hyprland clients")

history["/home/test/Series/Comedy"] = { last_chapter = "S02E01.mkv" }
locale = "es"
config.folders = {}
config.folder_1 = "/home/test/Series/Comedy"
config.folder_2 = ""
onConfigChanged()
assert(#persistedConfig.folders == 1, "native folder settings replace cleared legacy folders")
assert(persistedConfig.folders[1] == "/home/test/Series/Comedy", "updated native folder setting is exported")
subscriber("openwindow", "0x5,1,Luciole,Comedy - Luciole")
assert(#notifications == 4, "the service reloads folders saved by the manager panel")
assert(notifications[4].title == "Último episodio visto", "Spanish notification title uses the active translation")
assert(notifications[4].body == "S02E01.mkv", "updated folder settings use the shared history")

subscriber("activewindow", "vlc,S01E01.mkv")
subscriber("activewindow", "Luciole,Comedy - Luciole")
assert(#notifications == 5, "focusing Luciole after another application notifies the last watched episode")
assert(notifications[5].body == "S02E01.mkv", "focus notification uses the configured folder history")
subscriber("activewindow", "Luciole,Comedy - Luciole")
assert(#notifications == 5, "repeated activewindow events for Luciole do not duplicate the notification")
subscriber("activewindow", "vlc,S01E01.mkv")
subscriber("activewindow", "Luciole,Comedy - Luciole")
assert(#notifications == 6, "returning to Luciole after VLC closes notifies again")

local savedConfigContents = files["/home/test/.config/noctalia-media-watcher/media-watcher.conf"]
config.folder_1 = "/mnt/archive/Drama"
config.folder_2 = "/mnt/other/Drama"
onConfigChanged()
assert(files["/home/test/.config/noctalia-media-watcher/media-watcher.conf"] == savedConfigContents, "duplicate final names do not replace saved config")
assert(logs[#logs]:find("unique final names", 1, true) ~= nil, "duplicate final names are logged")

config.folder_1 = "/home/test/Series/Comedy"
config.folder_2 = ""
writeFails = true
onConfigChanged()
assert(files["/home/test/.config/noctalia-media-watcher/media-watcher.conf"] == savedConfigContents, "write failures preserve saved folder config")
assert(files["/home/test/.config/noctalia-media-watcher/media-watcher-state.json"] == "STATE", "write failures preserve playback history")
writeFails = false

renameFails = true
onConfigChanged()
assert(files["/home/test/.config/noctalia-media-watcher/media-watcher.conf"] == savedConfigContents, "rename failures preserve saved folder config")
assert(files["/home/test/.config/noctalia-media-watcher/media-watcher.conf.tmp"] == nil, "rename failures clean up the temporary config")
renameFails = false

config.folder_1 = ""
config.folder_2 = ""
onConfigChanged()
assert(#persistedConfig.folders == 0, "clearing all native fields clears the saved folder config")
assert(files["/home/test/.config/noctalia-media-watcher/media-watcher-state.json"] == "STATE", "clearing folders preserves playback history")

print("Noctalia service test passed")
