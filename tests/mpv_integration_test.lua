local testRoot = assert(os.getenv("MEDIA_WATCHER_TEST_ROOT"), "set MEDIA_WATCHER_TEST_ROOT to an isolated scratch directory")
local scriptDirectory = assert(os.getenv("MPV_SCRIPT_TEST_DIRECTORY"), "set MPV_SCRIPT_TEST_DIRECTORY to a script directory fixture")
local repositoryRoot = assert(os.getenv("MEDIA_WATCHER_REPO_ROOT"), "set MEDIA_WATCHER_REPO_ROOT to the repository root")

local configPath = testRoot .. "/config/noctalia-media-watcher/media-watcher.conf"
local statePath = testRoot .. "/config/noctalia-media-watcher/media-watcher-state.json"
local config = { folders = { "/home/user/Series A", "/home/user/Series B" } }
local state = {
    ["/home/user/Series B"] = { last_chapter = "Episode 03.mkv" },
}
local jsonFixtures = {
    CONFIG = config,
    STATE = state,
}
local jsonCounter = 0
package.preload["mp.utils"] = function()
    return {
        parse_json = function(contents)
            local value = jsonFixtures[contents]
            if value == nil then
                return nil, "unexpected JSON fixture"
            end
            return value
        end,
        format_json = function(value)
            jsonCounter = jsonCounter + 1
            local encoded = "JSON" .. jsonCounter
            jsonFixtures[encoded] = value
            return encoded
        end,
    }
end

local currentPath = "/home/user/Series A/Episode #04.mkv"
local registeredEvent
local registeredCallback
local errors = {}
local messages = {}
local failStateRead = false
local originalIoOpen = io.open
io.open = function(path, mode)
    if failStateRead and path == statePath and mode == "rb" then
        return nil, "permission denied"
    end
    return originalIoOpen(path, mode)
end
mp = {
    get_script_directory = function()
        return scriptDirectory
    end,
    get_property = function(name)
        assert(name == "path", "the integration reads the current media path")
        return currentPath
    end,
    register_event = function(event, callback)
        registeredEvent = event
        registeredCallback = callback
    end,
    msg = {
        error = function(message)
            errors[#errors + 1] = message
        end,
        info = function(message)
            messages[#messages + 1] = message
        end,
    },
}

local scriptPath = repositoryRoot .. "/mpv/media_watcher.lua"
dofile(scriptPath)
assert(registeredEvent == "file-loaded", "playback recorder waits for successfully loaded media")
assert(type(registeredCallback) == "function", "playback recorder registers its callback")
registeredCallback()

local stateFile = assert(io.open(statePath, "rb"), "playback recorder creates shared episode state")
local encodedState = stateFile:read("*a")
stateFile:close()
local updatedState = assert(jsonFixtures[encodedState:match("^(.-)\n")], "playback recorder writes valid shared JSON")
assert(updatedState["/home/user/Series A"].last_chapter == "Episode #04.mkv", "loaded local episode is recorded for its configured folder")
assert(updatedState["/home/user/Series B"].last_chapter == "Episode 03.mkv", "other series history is preserved")
assert(#errors == 0, "valid local playback does not log errors")
assert(#messages == 1, "valid local playback is reported")

local previousEncodedState = encodedState
failStateRead = true
currentPath = "/home/user/Series A/Episode #05.mkv"
registeredCallback()
failStateRead = false
stateFile = assert(io.open(statePath, "rb"))
encodedState = stateFile:read("*a")
stateFile:close()
assert(encodedState == previousEncodedState, "state read failures do not overwrite shared episode history")
assert(#errors == 1, "state read failures are reported")

currentPath = "https://example.test/Episode 05.mkv"
registeredCallback()
stateFile = assert(io.open(statePath, "rb"))
encodedState = stateFile:read("*a")
stateFile:close()
assert(encodedState == previousEncodedState, "remote playback does not alter shared episode state")

currentPath = "/home/user/Series AB/Episode 06.mkv"
registeredCallback()
stateFile = assert(io.open(statePath, "rb"))
encodedState = stateFile:read("*a")
stateFile:close()
assert(encodedState == previousEncodedState, "media outside configured series folders does not alter shared state")

print("MPV integration tests passed")
