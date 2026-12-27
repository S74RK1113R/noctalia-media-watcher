local state = dofile("vlc/media_watcher_state.lua")

local function equal(actual, expected, label)
    if actual ~= expected then
        error(label .. ": expected " .. tostring(expected) .. ", got " .. tostring(actual))
    end
end

local function truthy(value, label)
    if not value then
        error(label .. ": expected a truthy value")
    end
end

local function falsy(value, label)
    if value then
        error(label .. ": expected a falsy value")
    end
end

local normalizedFolders = state.normalize_folders({
    "/home/user/Series/",
    "/home/user/Movies",
})
truthy(normalizedFolders, "valid folders are normalized")
equal(normalizedFolders[1], "/home/user/Series", "configured folder trailing slash is removed")
local duplicateFolders, duplicateError = state.normalize_folders({
    "/home/user/Series/Drama",
    "/mnt/archive/Drama",
})
falsy(duplicateFolders, "duplicate final folder names are rejected")
truthy(duplicateError, "duplicate folder failure is explained")
local relativeFolders, relativeError = state.normalize_folders({ "relative/Series" })
falsy(relativeFolders, "relative folder paths are rejected")
truthy(relativeError, "relative path failure is explained")

local path = state.uri_to_path("file:///home/user/Series%20A/Episode%20%2301.mkv")
equal(path, "/home/user/Series A/Episode #01.mkv", "file URI is decoded")
equal(state.uri_to_path("file://localhost/home/user/episode.mkv"), "/home/user/episode.mkv", "localhost file URI is accepted")
falsy(state.uri_to_path("https://example.test/episode.mkv"), "remote URI is ignored")
falsy(state.uri_to_path("file://other-host/home/user/episode.mkv"), "remote file host is ignored")

truthy(state.is_within_folder("/home/user/Series/Episode.mkv", "/home/user/Series"), "direct child is inside the series folder")
truthy(state.is_within_folder("/home/user/Series/Season 1/Episode.mkv", "/home/user/Series/"), "nested media is inside the series folder")
falsy(state.is_within_folder("/home/user/Series 2/Episode.mkv", "/home/user/Series"), "sibling prefix is outside the series folder")
falsy(state.is_within_folder("/home/user/Series", "/home/user/Series"), "folder itself is not a media file")

local history, folder, chapter = state.record_uri({}, "file:///home/user/Series%20A/Episode%20%2301.mkv", {
    "/home/user/Series A",
    "/home/user/Another Series",
})
truthy(history, "configured media creates history")
equal(folder, "/home/user/Series A", "history is keyed by the configured full path")
equal(chapter, "Episode #01.mkv", "chapter is the exact decoded filename")
equal(history[folder].last_chapter, chapter, "chapter is stored in state")

local mpvHistory, mpvFolder, mpvChapter = state.record_path({}, "/home/user/Series A/Episode #02.mkv", {
    "/home/user/Series A",
    "/home/user/Another Series",
})
truthy(mpvHistory, "configured MPV media creates history")
equal(mpvFolder, "/home/user/Series A", "MPV history is keyed by the configured full path")
equal(mpvChapter, "Episode #02.mkv", "MPV chapter is the exact local filename")
equal(mpvHistory[mpvFolder].last_chapter, mpvChapter, "MPV chapter is stored in shared state")

local remoteMpvHistory, remoteMpvError = state.record_path({}, "https://example.test/Episode.mkv", {
    "/home/user/Series A",
})
falsy(remoteMpvHistory, "remote MPV media does not create history")
truthy(remoteMpvError, "remote MPV media rejection is explained")

local outsideMpvHistory, outsideMpvError = state.record_path({}, "/home/user/Series AB/Episode.mkv", {
    "/home/user/Series A",
})
falsy(outsideMpvHistory, "outside MPV media does not update a configured series")
truthy(outsideMpvError, "outside MPV media rejection is explained")

local nestedHistory, nestedFolder = state.record_uri({}, "file:///home/user/Series/Subseries/Episode.mkv", {
    "/home/user/Series",
    "/home/user/Series/Subseries",
})
equal(nestedFolder, "/home/user/Series/Subseries", "the most specific configured folder owns nested media")
equal(nestedHistory[nestedFolder].last_chapter, "Episode.mkv", "nested series history is recorded")

local unchanged, outside_error = state.record_uri({}, "file:///home/user/Series%20AB/Episode.mkv", {
    "/home/user/Series A",
})
falsy(unchanged, "a sibling prefix does not update the configured series")
truthy(outside_error, "out-of-folder media is rejected")

print("VLC state tests passed")
