local utils = require("mp.utils")

local configHome = os.getenv("XDG_CONFIG_HOME")
if configHome == nil or configHome == "" then
    local home = os.getenv("HOME")
    if home == nil or home == "" then
        mp.msg.error("Media Watcher: HOME is not set")
        return
    end
    configHome = home .. "/.config"
end

local dataDirectory = configHome .. "/noctalia-media-watcher"
local configPath = dataDirectory .. "/media-watcher.conf"
local statePath = dataDirectory .. "/media-watcher-state.json"
local scriptDirectory = mp.get_script_directory()
if type(scriptDirectory) ~= "string" or scriptDirectory == "" then
    scriptDirectory = configHome .. "/mpv/scripts"
end
if type(scriptDirectory) ~= "string" or scriptDirectory == "" then
    mp.msg.error("Media Watcher: could not locate the playback script directory")
    return
end
package.path = scriptDirectory .. "/?.lua;" .. package.path
local stateLogic = require("media_watcher_state")

local function read_json_file(path, label, allowMissing)
    local file, openError = io.open(path, "rb")
    if not file then
        if allowMissing and openError and openError:find("No such file or directory", 1, true) then
            return {}
        end
        return nil, openError or ("could not open " .. label)
    end

    local contents = file:read("*a")
    file:close()
    if not contents then
        return nil, "could not read " .. label
    end

    local value, decodeError = utils.parse_json(contents)
    if type(value) ~= "table" then
        return nil, decodeError or (label .. " must contain a JSON object")
    end
    return value
end

local function write_state(history)
    local contents, encodeError = utils.format_json(history, true)
    if not contents then
        return false, encodeError or "JSON encoder returned no output"
    end

    local uniqueSuffix = tostring({}):gsub("[^%w]", "")
    local temporaryPath = statePath .. ".tmp." .. uniqueSuffix
    local file, openError = io.open(temporaryPath, "wb")
    if not file then
        return false, openError or "could not create a temporary state file"
    end

    local wrote, writeError = file:write(contents, "\n")
    if not wrote then
        file:close()
        os.remove(temporaryPath)
        return false, writeError or "could not write the state file"
    end

    local flushed, flushError = file:flush()
    file:close()
    if not flushed then
        os.remove(temporaryPath)
        return false, flushError or "could not flush the state file"
    end
    local renamed, renameError = os.rename(temporaryPath, statePath)
    if not renamed then
        os.remove(temporaryPath)
        return false, renameError or "could not replace the state file"
    end
    return true
end

local function record_playing_file()
    local settings, settingsError = read_json_file(configPath, "folder configuration", false)
    if not settings then
        mp.msg.error("Media Watcher: " .. tostring(settingsError))
        return
    end

    local history, historyError = read_json_file(statePath, "episode state", true)
    if not history then
        mp.msg.error("Media Watcher: " .. tostring(historyError))
        return
    end

    local updated, folderOrError, chapter = stateLogic.record_path(
        history,
        mp.get_property("path"),
        settings.folders
    )
    if not updated then
        if folderOrError ~= "media path must be absolute" and
            folderOrError ~= "media file is outside configured series folders" then
            mp.msg.error("Media Watcher: " .. tostring(folderOrError))
        end
        return
    end

    local saved, saveError = write_state(updated)
    if not saved then
        mp.msg.error("Media Watcher: " .. tostring(saveError))
        return
    end
    mp.msg.info("Media Watcher: recorded " .. chapter .. " for " .. folderOrError)
end

mp.register_event("file-loaded", record_playing_file)
