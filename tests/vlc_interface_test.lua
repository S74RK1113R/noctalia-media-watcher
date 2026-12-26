package.path = "vlc/?.lua;" .. package.path

local configHome = os.getenv("XDG_CONFIG_HOME")
assert(configHome and configHome ~= "", "XDG_CONFIG_HOME must point to test scratch")

local dataDirectory = configHome .. "/noctalia-media-watcher"
local mkdirSucceeded, _, mkdirStatus = os.execute("mkdir -p '" .. dataDirectory:gsub("'", "'\\''") .. "'")
assert(mkdirSucceeded == true or mkdirStatus == 0, "could not create test config directory")

local configFile = assert(io.open(dataDirectory .. "/media-watcher.conf", "wb"))
configFile:write('{"folders":["/home/user/Series"]}')
configFile:close()
local stateFile = assert(io.open(dataDirectory .. "/media-watcher-state.json", "wb"))
stateFile:write("{}")
stateFile:close()

local encodedState = nil
local decodedState = nil
local json = {
    decode = function(contents)
        if contents:find('"folders"', 1, true) then
            return { folders = { "/home/user/Series" } }, #contents + 1
        end
        if contents:match("^%s*{}%s*$") then
            return {}, #contents + 1
        end
        return nil, 1, "unexpected test JSON"
    end,
    encode = function(value)
        encodedState = "state written"
        decodedState = value
        return encodedState
    end,
}
package.preload["dkjson"] = function()
    return json
end

local waits = 0
vlc = {
    errno = { ENOENT = 2 },
    msg = {
        err = function(message)
            error(message)
        end,
        info = function() end,
    },
    playlist = {
        status = function()
            return "playing"
        end,
    },
    player = {
        item = function()
            return {
                uri = function()
                    return "file:///home/user/Series/Episode%2001.mkv"
                end,
            }
        end,
    },
    misc = {
        mdate = function()
            return 1
        end,
        mwait = function()
            waits = waits + 1
            error("test stopped after one playback poll")
        end,
    },
}
config = { homedir = function() return "/home/user" end }

dofile("vlc/media_watcher.lua")
local ok, runError = pcall(main)
assert(not ok and runError:find("test stopped after one playback poll", 1, true), "interface loop reached its test stop")
assert(encodedState == "state written", "playback start writes state")
assert(decodedState["/home/user/Series"].last_chapter == "Episode 01.mkv", "exact filename is saved under the configured path")

local saved = assert(io.open(dataDirectory .. "/media-watcher-state.json", "rb"))
assert(saved:read("*a") == "state written\n", "state replacement completed")
saved:close()

print("VLC interface test passed")
