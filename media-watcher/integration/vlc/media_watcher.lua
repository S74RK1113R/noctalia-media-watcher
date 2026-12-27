local stateLogic = require("media_watcher_state")
local json = require("dkjson")

local configHome = os.getenv("XDG_CONFIG_HOME")
if configHome == nil or configHome == "" then
    configHome = config.homedir() .. "/.config"
end

local dataDirectory = configHome .. "/noctalia-media-watcher"
local configPath = dataDirectory .. "/media-watcher.conf"
local statePath = dataDirectory .. "/media-watcher-state.json"

local function log_error(message)
    vlc.msg.err("Media Watcher: " .. tostring(message))
end

local function decode_object(contents, label)
    local decodedSuccessfully, value, _, decodeError = pcall(json.decode, contents)
    if not decodedSuccessfully then
        return nil, value
    end
    if decodeError ~= nil then
        return nil, decodeError
    end
    if type(value) ~= "table" then
        return nil, label .. " must contain a JSON object"
    end
    return value
end

local function read_json_file(path, label, allowMissing)
    local file, openError, errorCode = io.open(path, "rb")
    if not file then
        if allowMissing and
            (errorCode == vlc.errno.ENOENT or (openError and openError:find("No such file or directory", 1, true))) then
            return {}
        end
        return nil, openError or ("could not open " .. label)
    end

    local contents = file:read("*a")
    file:close()
    if not contents then
        return nil, "could not read " .. label
    end
    return decode_object(contents, label)
end

local function write_state(history)
    local encodedSuccessfully, contents, encodeError = pcall(json.encode, history, { indent = true })
    if not encodedSuccessfully then
        return false, contents
    end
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

local function record_playing_uri(uri)
    local settings, settingsError = read_json_file(configPath, "folder configuration", false)
    if not settings then
        log_error(settingsError)
        return
    end

    local folders, foldersError = stateLogic.normalize_folders(settings.folders)
    if not folders then
        log_error(foldersError)
        return
    end

    local history, historyError = read_json_file(statePath, "episode state", true)
    if not history then
        log_error(historyError)
        return
    end

    local updated, folderOrError, chapter = stateLogic.record_uri(history, uri, folders)
    if not updated then
        if folderOrError ~= "media file is outside configured series folders" and
            folderOrError ~= "only local file URIs are supported" and
            folderOrError ~= "remote file URIs are not supported" then
            log_error(folderOrError)
        end
        return
    end

    local saved, saveError = write_state(updated)
    if not saved then
        log_error(saveError)
        return
    end
    vlc.msg.info("Media Watcher: recorded " .. chapter .. " for " .. folderOrError)
end

function main()
    local lastUri = nil
    while true do
        local status = vlc.playlist.status()
        if status == "playing" then
            local item = vlc.input.item()
            local uri = item and item:uri() or nil
            if uri ~= nil and uri ~= lastUri then
                lastUri = uri
                record_playing_uri(uri)
            end
        elseif status == "stopped" then
            lastUri = nil
        end

        local waitSucceeded, waitError = pcall(vlc.misc.mwait, vlc.misc.mdate() + 500000)
        if not waitSucceeded then
            if not tostring(waitError):find("Interrupted", 1, true) then
                log_error("playback polling stopped: " .. tostring(waitError))
            end
            return
        end
    end
end

main()
