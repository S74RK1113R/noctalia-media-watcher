package.preload["./media_watcher_logic.luau"] = function()
    return dofile("media-watcher/media_watcher_logic.luau")
end

local config = { folders = {
    "/home/test/Series/Drama/",
    "/home/test/Series/Comedy",
} }
local history = {
    ["/home/test/Series/Drama"] = { last_chapter = "S01E01.mkv" },
}
local files = {
    ["/home/test/.config/noctalia-media-watcher/media-watcher.conf"] = "CONFIG",
    ["/home/test/.config/noctalia-media-watcher/media-watcher-state.json"] = "STATE",
}
local notifications = {}
local logs = {}
local subscriber = nil
local clients = {}

noctalia = {
    getenv = function() return nil end,
    expandPath = function() return "/home/test/.config" end,
    getConfig = function(key)
        return config[key]
    end,
    json = {
        encode = function(value)
            assert(#value.folders == #config.folders, "folder settings are exported")
            return "CONFIG"
        end,
        decode = function(contents)
            if contents == "CONFIG" then
                return { schema_version = 2, folders = config.folders }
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
        files[path] = contents
        return true
    end,
    renameFile = function(from, to)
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
    log = function(message)
        table.insert(logs, message)
    end,
    runAsync = function(_, callback)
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
assert(files["/home/test/.config/noctalia-media-watcher/media-watcher.conf"] == "CONFIG", "service reads without replacing folder-manager configuration")
assert(type(subscriber) == "function", "Hyprland event callback is registered")

subscriber("openwindow", "0x1,1,Luciole,Drama - Luciole")
assert(#notifications == 1, "opening a configured Luciole folder notifies when history exists")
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
config.folders = { "/home/test/Series/Comedy" }
subscriber("openwindow", "0x5,1,Luciole,Comedy - Luciole")
assert(#notifications == 4, "the service reloads folders saved by the manager panel")
assert(notifications[4].body == "S02E01.mkv", "updated folder settings use the shared history")

print("Noctalia service test passed")
